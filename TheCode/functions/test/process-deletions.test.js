import test from 'node:test';
import assert from 'node:assert/strict';
import { initializeApp, deleteApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore, Timestamp } from 'firebase-admin/firestore';
import { processDeletions, processWithoutBuckets } from '../process-deletions.js';
import { checkEnvironment, isEmptyInventory } from '../desktop-worker.js';

test('desktop runner requires an explicit mode and an unambiguous production environment', () => {
  for (const args of [[], ['apply'], ['--process', '--check'], ['--process', 'some-user']]) {
    assert.throws(() => checkEnvironment(args, {}));
  }
  for (const env of [{ FIRESTORE_EMULATOR_HOST: '127.0.0.1:8085' },
    { FIREBASE_AUTH_EMULATOR_HOST: 'localhost:9099' }, { GCLOUD_PROJECT: 'demo-tarteeb' },
    { FIREBASE_CONFIG: '{}' }, { FIREBASE_TOKEN: 'example' }]) {
    assert.throws(() => checkEnvironment(['--process'], env));
  }
  checkEnvironment(['--check'], {});
  checkEnvironment(['--process'], { GCLOUD_PROJECT: 'tarteeb-402-prod' });
});

test('only a complete, successful and empty bucket inventory permits the desktop worker', () => {
  const empty = { kind: 'storage#buckets' };
  for (const status of [403, 404, 500]) assert.equal(isEmptyInventory({ status, body: empty }), false);
  for (const body of [undefined, {}, { ...empty, items: [{}] }, { ...empty, items: null },
    { ...empty, nextPageToken: 'more' }]) assert.equal(isEmptyInventory({ status: 200, body }), false);
  assert.equal(isEmptyInventory({ status: 200, body: empty }), true);
  assert.equal(isEmptyInventory({ status: 200, body: { ...empty, items: [] } }), true);
});

test('worker requires storage and does not surface raw queue errors', async () => {
  const db = { collection() { throw new Error('sensitive queue path'); } };
  await assert.rejects(processDeletions(db, {}), /requires private file storage/);
  await assert.rejects(processDeletions(db, {}, Timestamp.now(), {}), {
    message: 'Some account removals are still queued. Check the next scheduled run.',
  });
});

test('remove only the queued identity and its entire subtree, retry interruptions and retire the lock', async (t) => {
  const projectId = 'demo-tarteeb-delete';
  assert.equal(process.env.GCLOUD_PROJECT, projectId);
  assert.equal(process.env.FIRESTORE_EMULATOR_HOST, '127.0.0.1:8085');
  assert.equal(process.env.FIREBASE_AUTH_EMULATOR_HOST, '127.0.0.1:9099');
  const app = initializeApp({ projectId });
  t.after(() => deleteApp(app));
  const db = getFirestore(app);
  const auth = getAuth(app);
  const paths = ['', '/tasks/t1', '/tasks/t2', '/courses/c1', '/meetings/m1',
    '/courses/c1/materials/f1', '/courseResources/r1', '/goals/g1', '/projects/p1',
    '/quickNotes/n1', '/routines/r1',
    '/calendarEvents/e1', '/focusSessions/f1', '/habits/h1',
    '/habits/h1/completions/2026-01-02', '/habits/missing/completions/2025-11-30'];
  for (const uid of ['alice', 'bob']) {
    await auth.createUser({ uid });
    for (const path of paths) {
      await db.doc('users/' + uid + path).set({ ownerId: uid, archived: path.endsWith('t2') });
    }
  }
  const request = db.doc('accountDeletions/alice');
  const prefixes = [];
  const bucket = {
    async deleteFiles({ prefix }) {
      prefixes.push(prefix);
      if (prefixes.length === 1) throw new Error('private storage path');
    },
  };
  await request.set({ status: 'queued', confirmed: true, requestedAt: Timestamp.now(), attemptAfter: Timestamp.now() });
  // Simulate a crash after Auth removal but before Firestore finishes.
  await assert.rejects(processDeletions(db, {
    async deleteUser(uid) {
      await auth.deleteUser(uid);
      throw new Error('interrupted');
    },
  }, Timestamp.now(), bucket), /still queued/);
  assert.equal((await request.get()).get('status'), 'queued');
  await assert.rejects(auth.getUser('alice'), { code: 'auth/user-not-found' });
  const later = (minutes) => Timestamp.fromMillis(Date.now() + minutes * 60_000);
  await assert.rejects(processDeletions(db, auth, later(16), bucket), /still queued/);
  assert.equal((await request.get()).get('status'), 'queued');
  assert.equal((await db.doc('users/alice').get()).exists, true);
  await processDeletions(db, auth, later(32), bucket);
  assert.deepEqual(prefixes, ['courseFiles/alice/', 'courseFiles/alice/']);
  assert.equal((await request.get()).get('status'), 'removed');
  assert.equal((await auth.getUser('bob')).uid, 'bob');
  for (const path of paths) {
    assert.equal((await db.doc('users/alice' + path).get()).exists, false, path);
    assert.equal((await db.doc('users/bob' + path).get()).exists, true, path);
  }
  await processDeletions(db, auth, later(125), bucket);
  assert.equal((await request.get()).exists, false);
});

test('desktop worker checks storage, retries interruptions and removes only the confirmed owner', async t => {
  const projectId = 'demo-tarteeb-delete';
  assert.equal(process.env.GCLOUD_PROJECT, projectId);
  assert.equal(process.env.FIRESTORE_EMULATOR_HOST, '127.0.0.1:8085');
  assert.equal(process.env.FIREBASE_AUTH_EMULATOR_HOST, '127.0.0.1:9099');
  const app = initializeApp({ projectId }, 'desktop-test');
  t.after(() => deleteApp(app));
  const db = getFirestore(app);
  const auth = getAuth(app);
  const request = db.doc('accountDeletions/casey');
  const profile = db.doc('users/casey');
  const habit = db.doc('users/casey/habits/h/completions/2026-12-23');
  const other = db.doc('users/drew/tasks/one');
  for (const uid of ['casey', 'drew']) await auth.createUser({ uid });
  for (const ref of [profile, habit, other]) await ref.set({ test: true });
  const queued = { status: 'queued', confirmed: true, attemptAfter: Timestamp.now(),
    requestedAt: Timestamp.now() };
  const run = (check, minutes = 0) => processWithoutBuckets(db, auth, check,
    Timestamp.fromMillis(Date.now() + minutes * 60_000));
  for (const patch of [{ confirmed: false }, { requestedAt: null }]) {
    await request.set({ ...queued, ...patch });
    await assert.rejects(run(async () => true), /still queued/);
  }
  await request.set(queued);
  for (const check of [async () => false, async () => undefined,
    async () => { throw new Error('private details'); }]) {
    await assert.rejects(run(check), /still queued/);
    assert.equal((await auth.getUser('casey')).uid, 'casey');
    assert.equal((await profile.get()).exists, true);
    assert.equal((await request.get()).get('status'), 'queued');
  }
  let calls = 0;
  await assert.rejects(run(async () => ++calls === 1), /still queued/);
  await assert.rejects(auth.getUser('casey'), { code: 'auth/user-not-found' });
  assert.equal((await request.get()).get('status'), 'queued');
  assert.equal((await habit.get()).exists, true);
  await run(async () => true, 16);
  assert.equal((await profile.get()).exists, false);
  assert.equal((await habit.get()).exists, false);
  assert.equal((await request.get()).get('status'), 'removed');
  await run(async () => true, 119);
  assert.equal((await request.get()).exists, true);
  await run(async () => true, 121);
  assert.equal((await request.get()).exists, false);
  assert.equal((await auth.getUser('drew')).uid, 'drew');
  assert.equal((await other.get()).exists, true);
});
