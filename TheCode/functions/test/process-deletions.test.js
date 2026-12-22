import test from 'node:test';
import assert from 'node:assert/strict';
import { initializeApp, deleteApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore, Timestamp } from 'firebase-admin/firestore';
import { processDeletions } from '../process-deletions.js';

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
