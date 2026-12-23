import test from 'node:test';
import assert from 'node:assert/strict';
import { initializeApp, deleteApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { getStorage } from 'firebase-admin/storage';
import { getAuth } from 'firebase-admin/auth';
import { Timestamp } from 'firebase-admin/firestore';
import { processDeletions } from '../process-deletions.js';

test('private course uploads, enforced limits, idempotency, archive and deletion', async t => {
  const projectId = 'demo-tarteeb';
  assert.equal(process.env.GCLOUD_PROJECT, projectId);
  assert.equal(process.env.FIRESTORE_EMULATOR_HOST, '127.0.0.1:8085');
  assert.equal(process.env.FIREBASE_AUTH_EMULATOR_HOST, '127.0.0.1:9099');
  assert.equal(process.env.FIREBASE_STORAGE_EMULATOR_HOST, '127.0.0.1:9199');
  const app = initializeApp({ projectId });
  t.after(() => deleteApp(app));
  const db = getFirestore(app);
  const endpoint = 'http://127.0.0.1:5001/demo-tarteeb/us-central1/courseMaterial';
  async function account() {
    const r = await fetch('http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/accounts:signUp?key=demo', {
      method: 'POST', headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ returnSecureToken: true }),
    });
    assert.equal(r.status, 200);
    return r.json();
  }
  const { localId: uid, idToken } = await account();
  const other = await account();
  const course = db.doc('users/' + uid + '/courses/math');
  await course.set({ ownerId: uid, mode: 'campus', archived: false });
  const file = course.collection('materials').doc();
  const pdf = Buffer.from('%PDF-1.4\n%%EOF');
  function send(method, body, token = idToken, overrides = {}) {
    return fetch(endpoint, {
      method, body,
      headers: {
        Authorization: 'Bearer ' + token, 'X-Course-Id': 'math',
        'X-Material-Id': file.id, 'X-File-Name': encodeURIComponent('درس.pdf'),
        'Content-Type': 'application/pdf', ...overrides,
      },
    });
  }
  async function status(expected, ...args) {
    const response = await send(...args);
    assert.equal(response.status, expected, args[0] + ' expected ' + expected);
  }
  await status(401, 'POST', pdf, 'invalid');
  await status(403, 'POST', pdf, other.idToken);
  await status(400, 'POST', pdf, idToken, { 'X-Course-Id': '..' });
  await status(400, 'POST', pdf, idToken, { 'X-File-Name': 'a/b.pdf' });
  await status(415, 'POST', Buffer.from('hello'));
  await status(415, 'POST', pdf, idToken, { 'Content-Type': 'image/png' });
  await status(413, 'POST', Buffer.alloc(0));
  const max = 5 * 1024 * 1024;
  await status(413, 'POST', Buffer.alloc(max + 1));
  assert.equal((await file.get()).exists, false);
  const bytes = Buffer.alloc(max);
  bytes.write('%PDF-1.4');
  bytes.write('%%EOF', max - 5);
  await status(204, 'POST', bytes);
  await status(204, 'POST', bytes);
  await status(409, 'POST', pdf);
  assert.equal((await file.get()).get('name'), 'درس.pdf');
  assert.equal((await file.get()).get('size'), max);
  const read = await send('GET');
  assert.equal(read.status, 200);
  assert.ok(bytes.equals(Buffer.from(await read.arrayBuffer())));
  await status(403, 'GET', undefined, other.idToken);
  await status(403, 'DELETE', undefined, other.idToken);
  // Identical course and material IDs must still resolve to separate objects.
  await db.doc('users/' + other.localId + '/courses/math').set({
    ownerId: other.localId, mode: 'campus', archived: false,
  });
  await status(204, 'POST', pdf, other.idToken);
  assert.ok(bytes.equals(Buffer.from(await (await send('GET')).arrayBuffer())));
  const docUrl = 'http://127.0.0.1:8085/v1/projects/demo-tarteeb/databases/(default)/documents/' + file.path;
  const owner = { Authorization: 'Bearer ' + idToken };
  assert.equal((await fetch(docUrl, { headers: owner })).status, 200);
  assert.equal((await fetch(docUrl, { headers: { Authorization: 'Bearer ' + other.idToken } })).status, 403);
  assert.equal((await fetch(docUrl, { method: 'DELETE', headers: owner })).status, 403);
  await course.update({ archived: true });
  await status(403, 'GET');
  await status(403, 'POST', pdf);
  assert.equal((await fetch(docUrl, { headers: owner })).status, 403);
  await course.update({ archived: false });
  await status(204, 'DELETE');
  await status(404, 'GET');
  await status(204, 'POST', pdf);
  const prefix = 'courseFiles/' + uid + '/';
  const bucket = getStorage(app).bucket('demo-tarteeb.appspot.com');
  const [objects] = await bucket.getFiles({ prefix });
  assert.equal(objects.length, 1);
  const objectUrl = 'http://127.0.0.1:9199/v0/b/' + bucket.name + '/o/' + encodeURIComponent(objects[0].name);
  assert.equal((await fetch(objectUrl, { headers: { Authorization: 'Firebase ' + idToken } })).status, 403);
  await db.doc('accountDeletions/' + uid).set({
    status: 'queued', confirmed: true, requestedAt: Timestamp.now(), attemptAfter: Timestamp.now(),
  });
  await status(403, 'GET');
  await status(403, 'POST', pdf);
  await status(403, 'DELETE');
  await processDeletions(db, getAuth(app), Timestamp.now(), bucket);
  assert.equal((await bucket.getFiles({ prefix }))[0].length, 0);
  assert.equal((await file.get()).exists, false);
  const retained = await send('GET', undefined, other.idToken);
  assert.equal(retained.status, 200);
  assert.ok(pdf.equals(Buffer.from(await retained.arrayBuffer())));
});
