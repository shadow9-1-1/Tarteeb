import test from 'node:test';
import assert from 'node:assert/strict';
import { initializeApp, deleteApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore, Timestamp } from 'firebase-admin/firestore';
import { processDeletions } from '../process-deletions.js';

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
    '/calendarEvents/e1', '/focusSessions/f1', '/habits/h1',
    '/habits/h1/completions/2026-01-02', '/habits/missing/completions/2025-11-30'];
  for (const uid of ['alice', 'bob']) {
    await auth.createUser({ uid });
    for (const path of paths) {
      await db.doc('users/' + uid + path).set({ ownerId: uid, archived: path.endsWith('t2') });
    }
  }
  const request = db.doc('accountDeletions/alice');
  await request.set({ status: 'queued', confirmed: true, requestedAt: Timestamp.now(), attemptAfter: Timestamp.now() });
  // Simulate a crash after Auth removal but before Firestore finishes.
  await assert.rejects(processDeletions(db, {
    async deleteUser(uid) {
      await auth.deleteUser(uid);
      throw new Error('interrupted');
    },
  }), /still queued/);
  assert.equal((await request.get()).get('status'), 'queued');
  await assert.rejects(auth.getUser('alice'), { code: 'auth/user-not-found' });
  const later = (minutes) => Timestamp.fromMillis(Date.now() + minutes * 60_000);
  await processDeletions(db, auth, later(16));
  assert.equal((await request.get()).get('status'), 'removed');
  assert.equal((await auth.getUser('bob')).uid, 'bob');
  for (const path of paths) {
    assert.equal((await db.doc('users/alice' + path).get()).exists, false, path);
    assert.equal((await db.doc('users/bob' + path).get()).exists, true, path);
  }
  await processDeletions(db, auth, later(125));
  assert.equal((await request.get()).exists, false);
});
