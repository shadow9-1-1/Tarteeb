import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import vm from 'node:vm';

const code = readFileSync(new URL('../../apps-script/Code.gs', import.meta.url), 'utf8');
const db = 'projects/tarteeb-402-prod/databases/(default)/documents';
const tree = db + '/users/testUser';
const name = db + '/accountDeletions/testUser';
const readTime = '2026-01-01T00:00:00.000Z';
const lease = '2026-01-01T00:00:01.000Z';
const queued = {
  status: {stringValue: 'queued'}, confirmed: {booleanValue: true},
  requestedAt: {timestampValue: readTime}, attemptAfter: {timestampValue: readTime},
};

// Execute the exact standalone source without providing network access.
function harness(options = {}) {
  const calls = [], commits = [], messages = [];
  let collections = 0;
  const respond = (url, body) => {
    calls.push(url);
    if (url.includes('storage.googleapis.com')) {
      return options.inventory ?? {kind: 'storage#buckets'};
    }
    if (url.endsWith(':runQuery')) {
      const expired = body.structuredQuery.where.fieldFilter.field.fieldPath === 'retireAfter';
      if (expired !== !!options.expired) return [{readTime}];
      const fields = options.fields ?? queued;
      return [{readTime, document: {name, fields, updateTime: readTime}}];
    }
    if (url.endsWith(':commit')) {
      commits.push(body.writes);
      if (options.conflict) throw Error('private path');
      return {commitTime: lease, writeResults: body.writes.map(() => ({updateTime: lease}))};
    }
    if (url.endsWith('accounts:delete')) return options.auth ?? {};
    if (url.endsWith(':listCollectionIds')) {
      return collections++ === 0 || options.leftover ? {collectionIds: ['habits']} : {};
    }
    if (url.includes('/habits?recursive=true')) {
      const result = url.includes('pageToken=') ? {documents: [
        {name: tree + '/habits/orphan/completions/day', updateTime: readTime},
      ]} : {documents: [
        {name: options.path ?? tree + '/habits/one', updateTime: readTime},
      ], nextPageToken: 'next'};
      return result;
    }
    throw Error('Unexpected operation');
  };
  const context = vm.createContext({
    ScriptApp: {getOAuthToken: () => 'fixture'},
    UrlFetchApp: {fetch(url, options) {
      const data = respond(url, options.payload && JSON.parse(options.payload));
      return {getContentText: () => JSON.stringify(data), getResponseCode: () => data.error ? 400 : 200};
    }},
    console: {log: m => messages.push(m), warn: m => messages.push(m)},
  });
  vm.runInContext(code, context);
  return {run: () => context.runQueue_(), context, calls, commits, messages};
}

test('preflight cannot start deletion and the installer refuses duplicate timers', () => {
  const {context, commits, calls} = harness();
  context.api_ = (stage) => {
    if (stage === 'Storage inventory') return {kind: 'storage#buckets'};
    if (stage === 'Queue read') return [{readTime}];
    if (stage === 'Auth lookup' || stage === 'Collection list') return {};
    assert.fail(stage);
  };
  const triggers = [];
  context.ScriptApp.getProjectTriggers = () => triggers;
  context.ScriptApp.newTrigger = fn => ({
    timeBased: () => ({everyMinutes: interval => ({
      create: () => triggers.push({fn, interval}),
    })}),
  });
  assert.equal(context.preflight(), 0);
  assert.equal(triggers.length, 0);
  context.installSchedule();
  assert.throws(() => context.installSchedule(), /already installed/);
  assert.deepEqual(triggers, [{fn: 'processQueue', interval: 5}]);
  assert.equal(commits.length + calls.length, 0);
});

test('overlapping timers skip work and a failed pass releases the script lock', () => {
  const {context, calls} = harness({conflict: true});
  let acquired = false, released = false;
  context.LockService = {getScriptLock: () => ({
    tryLock: () => acquired,
    releaseLock: () => { released = true; },
  })};
  context.processQueue();
  assert.equal(calls.length, 0);
  assert.equal(released, false);
  acquired = true;
  assert.throws(() => context.processQueue(), /Incomplete/);
  assert.equal(released, true);
});

test('cloud worker conditionally claims one user, pages through nested data and holds a two-hour lock', () => {
  const h = harness({auth: {error: {message: 'USER_NOT_FOUND'}}});
  h.run();
  const [claim, first, second, finish] = h.commits;
  assert.equal(claim[0].currentDocument.updateTime, readTime);
  assert.equal(claim[0].update.fields.attemptAfter.timestampValue, '2026-01-01T00:15:00.000Z');
  assert.equal(first[0].delete, tree + '/habits/one');
  assert.equal(second[0].delete, tree + '/habits/orphan/completions/day');
  assert.equal(finish[0].delete, tree);
  assert.equal(finish[1].currentDocument.updateTime, lease);
  assert.equal(finish[1].update.fields.status.stringValue, 'removed');
  assert.equal(finish[1].update.fields.retireAfter.timestampValue, '2026-01-01T02:00:01.000Z');
});

test('unconfirmed, unverified storage and lost lease never reach Auth deletion', () => {
  for (const options of [
    {fields: {...queued, confirmed: {booleanValue: false}}},
    {inventory: {kind: 'storage#buckets', nextPageToken: 'more'}},
    {inventory: {kind: 'storage#buckets', items: [{}]}},
    {conflict: true},
  ]) {
    const h = harness(options);
    assert.throws(h.run, /Incomplete/);
    assert.ok(!h.calls.some(url => url.endsWith('accounts:delete')));
    assert.doesNotMatch(h.messages.join(), /private path|testUser/);
  }
});

test('Auth errors, unexpected owners and leftover descendants keep the request queued', () => {
  for (const options of [
    {auth: {error: {message: 'private path'}}},
    {path: db + '/users/other/habits/one'},
    {leftover: true},
  ]) {
    const h = harness(options);
    assert.throws(h.run, /Incomplete/);
    assert.ok(h.commits.flat().every(w => !w.delete || w.delete.startsWith(tree + '/')));
    assert.doesNotMatch(h.messages.join(), /private path|testUser/);
  }
});

test('cloud worker retires only expired removed locks', () => {
  for (const [status, time, count] of [
    ['queued', readTime, 0], ['removed', lease, 0], ['removed', readTime, 1],
  ]) {
    const h = harness({expired: true, fields: {status: {stringValue: status}, retireAfter: {timestampValue: time}}});
    h.run();
    assert.equal(h.commits.length, count);
    if (count) assert.equal(h.commits[0][0].delete, name);
  }
});
