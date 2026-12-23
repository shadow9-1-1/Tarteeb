import { Timestamp } from 'firebase-admin/firestore';

const minute = 60_000;

// Only the immutable request path selects a user. Never follow paths in data.
// A crash leaves a queued job. Repeating either removal is safe, including
// after recursiveDelete removed the parent but failed on a descendant.
export async function processDeletions(db, auth, now = Timestamp.now(), bucket) {
  if (!bucket) throw new Error('Account removal requires private file storage.');
  return runQueue(db, auth, now, { bucket });
}

// Only for a project with no Cloud Storage buckets. A missing bucket argument,
// a failed inventory request or an incomplete listing is never proof of absence.
export async function processWithoutBuckets(db, auth, verifyEmpty, now = Timestamp.now()) {
  if (typeof verifyEmpty !== 'function') throw new Error('Storage inventory required.');
  return runQueue(db, auth, now, { verifyEmpty });
}

async function runQueue(db, auth, now, storage) {
  try {
    await processQueue(db, auth, now, storage);
  } catch {
    // Scheduler logs thrown errors. Queue reads and lock retirement can also
    // fail with SDK messages containing a private document path.
    throw new Error('Some account removals are still queued. Check the next scheduled run.');
  }
}

async function processQueue(db, auth, now, { bucket, verifyEmpty }) {
  const requests = db.collection('accountDeletions');
  const expired = await requests.where('retireAfter', '<=', now).limit(100).get();
  for (const entry of expired.docs) {
    if (entry.get('status') === 'removed') {
      await entry.ref.delete({ lastUpdateTime: entry.updateTime });
    }
  }

  const pending = await requests.where('attemptAfter', '<=', now).limit(20).get();
  let failures = 0;
  for (const entry of pending.docs) {
    const requestedAt = entry.get('requestedAt');
    if (entry.get('status') !== 'queued' || entry.get('confirmed') !== true ||
        !(requestedAt instanceof Timestamp) || requestedAt.toMillis() > now.toMillis()) {
      failures++;
      continue;
    }
    try {
      if (verifyEmpty && await verifyEmpty() !== true) throw new Error('Storage not verified.');
      // A lease also moves a repeatedly failing account behind other requests.
      const lease = await entry.ref.update({
        attemptAfter: Timestamp.fromMillis(entry.readTime.toMillis() + 15 * minute),
      }, { lastUpdateTime: entry.updateTime });
      try {
        await auth.deleteUser(entry.id);
      } catch (error) {
        if (error.code !== 'auth/user-not-found') throw error;
      }
      if (bucket) {
        await bucket.deleteFiles({ prefix: 'courseFiles/' + entry.id + '/' });
      } else if (await verifyEmpty() !== true) {
        throw new Error('Storage changed during removal.');
      }
      await db.recursiveDelete(db.collection('users').doc(entry.id));
      // Block old ID tokens from recreating data until after they expire.
      await entry.ref.set({
        status: 'removed',
        retireAfter: Timestamp.fromMillis(lease.writeTime.toMillis() + 120 * minute),
      });
    } catch {
      failures++;
    }
  }
  if (failures) throw new Error('Incomplete account removals.');
}
