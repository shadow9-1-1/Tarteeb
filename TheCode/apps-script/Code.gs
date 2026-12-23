// Private standalone Apps Script. No web endpoints, stored keys or user input.
const PROJECT = 'tarteeb-402-prod';
const DB = 'projects/' + PROJECT + '/databases/(default)/documents';
const FS = 'https://firestore.googleapis.com/v1/';
const AUTH = 'https://identitytoolkit.googleapis.com/v1/projects/' + PROJECT + '/accounts:';
const QUEUE = DB + '/accountDeletions/';

function preflight() {
  noBuckets_();
  const queued = query_('attemptAfter', 5);
  query_('retireAfter', 5);
  api_('Auth lookup', AUTH + 'lookup', {localId: ['tarteeb-worker-preflight']});
  collections_(DB + '/users/tarteeb-worker-preflight');
  console.log('Read checks passed. Due requests (up to 5): ' + queued.length);
  return queued.length;
}

function installSchedule() {
  if (preflight()) throw Error('Review due requests before installation.');
  if (ScriptApp.getProjectTriggers().length) throw Error('Trigger already installed.');
  ScriptApp.newTrigger('processQueue').timeBased().everyMinutes(5).create();
  console.log('Five-minute trigger installed.');
}

function processQueue() {
  const lock = LockService.getScriptLock();
  if (!lock.tryLock(1000)) return;
  try {
    runQueue_();
  } finally {
    lock.releaseLock();
  }
}

function api_(stage, url, body, allowMissingUser) {
  let response, data;
  try {
    const options = {
      headers: {
        Authorization: 'Bearer ' + ScriptApp.getOAuthToken(),
        'x-goog-user-project': PROJECT
      },
      muteHttpExceptions: true, followRedirects: false
    };
    if (body !== undefined) {
      options.method = 'post';
      options.contentType = 'application/json';
      options.payload = JSON.stringify(body);
    }
    response = UrlFetchApp.fetch(url, options);
    data = JSON.parse(response.getContentText());
  } catch (_) {
    throw Error(stage + ' request failed.');
  }
  const status = response.getResponseCode();
  if (allowMissingUser && status === 400 && data.error?.message === 'USER_NOT_FOUND') return;
  if (status !== 200 || !data || typeof data !== 'object' || data.error) {
    const reason = data?.error?.details?.[0]?.reason;
    const safe = ['SERVICE_DISABLED', 'ACCESS_TOKEN_SCOPE_INSUFFICIENT',
      'USER_PROJECT_DENIED', 'IAM_PERMISSION_DENIED'].includes(reason) ? ' ' + reason : '';
    throw Error(stage + ' HTTP ' + status + safe);
  }
  return data;
}

function noBuckets_() {
  const result = api_('Storage inventory', 'https://storage.googleapis.com/storage/v1/b?project=' +
    PROJECT + '&maxResults=1&fields=kind,items(name),nextPageToken');
  if (result.kind !== 'storage#buckets' || 'nextPageToken' in result ||
      ('items' in result && (!Array.isArray(result.items) || result.items.length))) {
    throw Error('Cannot verify empty Storage inventory.');
  }
}

function query_(fieldPath, limit) {
  const rows = api_('Queue read', FS + DB + ':runQuery', {structuredQuery: {
    from: [{collectionId: 'accountDeletions'}],
    where: {fieldFilter: {field: {fieldPath}, op: 'LESS_THAN_OR_EQUAL',
      value: {timestampValue: new Date().toISOString()}}},
    limit
  }});
  if (!Array.isArray(rows) || !rows.length || rows.some(r => !r.readTime || r.error)) {
    throw Error('Incomplete queue read.');
  }
  return rows.filter(r => r.document);
}

function commit_(writes) {
  const result = api_('Firestore commit', FS + DB + ':commit', {writes});
  if (!result.commitTime || result.writeResults?.length !== writes.length) {
    throw Error('Unconfirmed write.');
  }
  return result.writeResults[0].updateTime;
}

function collections_(root) {
  const ids = [];
  let pageToken;
  do {
    const page = api_('Collection list', FS + root + ':listCollectionIds', {pageToken, pageSize: 100});
    if (Array.isArray(page) || !Array.isArray(page.collectionIds ?? [])) throw Error('Invalid collection page.');
    ids.push(...(page.collectionIds || []));
    pageToken = page.nextPageToken;
  } while (pageToken);
  return ids;
}

function clearTree_(root, deadline) {
  // Only names and versions are needed. Recursive lists include orphan descendants.
  for (const id of collections_(root)) {
    if (!/^[A-Za-z0-9_-]+$/.test(id)) throw Error('Unexpected collection.');
    const prefix = root + '/' + id;
    let pageToken;
    do {
      if (Date.now() >= deadline) throw Error('Retry remaining documents.');
      const page = api_('Recursive list', FS + prefix +
        '?recursive=true&pageSize=100&mask.fieldPaths=ownerId' +
        (pageToken ? '&pageToken=' + encodeURIComponent(pageToken) : ''));
      if (Array.isArray(page) || !Array.isArray(page.documents ?? [])) throw Error('Invalid document page.');
      const docs = page.documents || [];
      const writes = docs.map(doc => {
        if (!doc.name.startsWith(prefix + '/') || !doc.updateTime) throw Error('Unexpected descendant.');
        return {delete: doc.name, currentDocument: {updateTime: doc.updateTime}};
      });
      if (writes.length) commit_(writes);
      pageToken = page.nextPageToken;
    } while (pageToken);
  }
  if (collections_(root).length) throw Error('Descendants remain.');
}

function validRow_(row, field) {
  const doc = row.document;
  return doc.name.startsWith(QUEUE) && /^[a-zA-Z0-9_-]{1,128}$/.test(doc.name.slice(QUEUE.length)) &&
    doc.updateTime && Date.parse(doc.fields[field]?.timestampValue) <= Date.parse(row.readTime);
}

function remove_(row, deadline) {
  const {name, fields, updateTime} = row.document;
  if (!validRow_(row, 'attemptAfter') || fields.status?.stringValue !== 'queued' ||
      fields.confirmed?.booleanValue !== true ||
      !(Date.parse(fields.requestedAt?.timestampValue) <= Date.parse(row.readTime))) {
    throw Error('Invalid deletion request.');
  }
  const uid = name.slice(QUEUE.length);
  const root = DB + '/users/' + uid;
  noBuckets_();
  // Compare-and-swap against the same request version the desktop worker reads.
  const retry = new Date(Date.parse(row.readTime) + 900000).toISOString();
  const lease = commit_([{update: {name, fields: {attemptAfter: {timestampValue: retry}}},
    updateMask: {fieldPaths: ['attemptAfter']}, currentDocument: {updateTime}}]);
  if (!lease) throw Error('Unconfirmed lease.');
  api_('Auth removal', AUTH + 'delete', {localId: uid}, true);
  noBuckets_();
  clearTree_(root, deadline);
  noBuckets_();
  const retireAfter = new Date(Date.parse(lease) + 7200000).toISOString();
  commit_([{delete: root}, {update: {name, fields: {
    status: {stringValue: 'removed'}, retireAfter: {timestampValue: retireAfter}
  }}, currentDocument: {updateTime: lease}}]);
}

function runQueue_() {
  const deadline = Date.now() + 240000;
  let removed = 0, retired = 0, failed = 0;
  for (const row of query_('retireAfter', 50)) {
    const {name, fields, updateTime} = row.document;
    if (validRow_(row, 'retireAfter') && fields.status?.stringValue === 'removed') {
      commit_([{delete: name, currentDocument: {updateTime}}]);
      retired++;
    }
  }
  for (const row of query_('attemptAfter', 5)) {
    if (Date.now() >= deadline) break;
    try {
      remove_(row, deadline);
      removed++;
    } catch (error) {
      failed++;
      console.warn('Request deferred. ' + (/^(Auth removal|Firestore commit|Recursive list|Collection list|Storage inventory) HTTP [0-9]{3}$/.test(error.message) ? error.message : 'Check preflight and retry.'));
    }
  }
  console.log('Removed ' + removed + ', retired ' + retired + ', deferred ' + failed);
  if (failed) throw Error('Incomplete account removal. Check the next retry.');
}
