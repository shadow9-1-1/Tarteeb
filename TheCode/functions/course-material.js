import { createHash, randomUUID } from 'node:crypto';
import { FieldValue } from 'firebase-admin/firestore';

const limit = 5 * 1024 * 1024;
const png = Buffer.from('89504e470d0a1a0a', 'hex');
const endPng = Buffer.from('0000000049454e44ae426082', 'hex');

class Rejected extends Error {
  constructor(status) { super(); this.status = status; }
}

function header(req, key) {
  try { return decodeURIComponent(req.get(key) || ''); }
  catch { throw new Rejected(400); }
}

function validId(id) {
  return id && id.trim() === id && [...id].length <= 128 &&
    !/[/\x00-\x1f]|^\.{1,2}$|^__.*__$/.test(id);
}

export function validateFile(name, type, bytes) {
  if (!bytes?.length || bytes.length > limit) throw new Rejected(413);
  if (name.length > 120 || name.trim() !== name || name.lastIndexOf('.') <= 0 ||
      /[/\\:\x00-\x1f\x7f\u202a-\u202e\u2066-\u2069]/.test(name)) throw new Rejected(400);
  const ext = name.split('.').pop().toLowerCase();
  const pdf = ext === 'pdf' && type === 'application/pdf' &&
    bytes.subarray(0, 5).toString('latin1') === '%PDF-' &&
    bytes.subarray(-1024).toString('latin1').trimEnd().endsWith('%%EOF');
  const image = ext === 'png' && type === 'image/png' && bytes.length >= 45 &&
    bytes.subarray(0, 8).equals(png) && bytes.subarray(-12).equals(endPng);
  const jpeg = ['jpg', 'jpeg'].includes(ext) && type === 'image/jpeg' &&
    bytes.length > 5 && bytes[0] === 255 && bytes[1] === 216 && bytes[2] === 255 &&
    bytes.at(-2) === 255 && bytes.at(-1) === 217;
  if (!pdf && !image && !jpeg) throw new Rejected(415);
}

function digest(bytes) {
  return createHash('sha256').update(bytes).digest('hex');
}

export async function handleMaterial(req, res, auth, db, bucket) {
  res.set('Cache-Control', 'private, no-store');
  res.set('X-Content-Type-Options', 'nosniff');
  try {
    const token = /^Bearer (\S+)$/.exec(req.get('Authorization') || '');
    if (!token) throw new Rejected(401);
    let uid;
    try { ({ uid } = await auth.verifyIdToken(token[1], true)); }
    catch { throw new Rejected(401); }
    const courseId = header(req, 'X-Course-Id');
    const id = header(req, 'X-Material-Id');
    if (!validId(uid) || !validId(courseId) || !/^[a-zA-Z0-9]{20}$/.test(id)) {
      throw new Rejected(400);
    }
    const course = db.collection('users').doc(uid).collection('courses').doc(courseId);
    const lock = db.collection('accountDeletions').doc(uid);
    const ref = course.collection('materials').doc(id);
    const object = key => bucket.file('courseFiles/' + uid + '/' + key);

    async function check(reader) {
      const [pending, parent, file] = await reader.getAll(lock, course, ref);
      if (pending.exists || parent.get('ownerId') !== uid ||
          parent.get('mode') !== 'campus' || parent.get('archived') !== false) {
        throw new Rejected(403);
      }
      return file;
    }

    const current = await check(db);
    if (req.method === 'POST') {
      const name = header(req, 'X-File-Name');
      const type = req.get('Content-Type');
      const bytes = req.rawBody;
      validateFile(name, type, bytes);
      const sha256 = digest(bytes);
      function same(snapshot) {
        if (snapshot.get('sha256') !== sha256 || snapshot.get('name') !== name) {
          throw new Rejected(409);
        }
      }
      if (current.exists) {
        same(current);
        return res.status(204).end();
      }
      // Concurrent retries never overwrite one another. Publish just one
      // object and recheck course access inside the metadata transaction.
      const key = randomUUID();
      const blob = object(key);
      try {
        await blob.save(bytes, {
          resumable: false, contentType: type,
          metadata: { cacheControl: 'private, no-store' },
        });
        await db.runTransaction(async tx => {
          const latest = await check(tx);
          if (latest.exists) {
            same(latest);
            return;
          }
          tx.create(ref, {
            ownerId: uid, courseId, mode: 'campus', name, type, size: bytes.length,
            key, sha256, createdAt: FieldValue.serverTimestamp(),
          });
        });
      } finally {
        // A lost acknowledgement may still mean the commit succeeded.
        // Never delete an object referenced by a committed document.
        if ((await ref.get()).get('key') !== key) await blob.delete({ ignoreNotFound: true });
      }
      return res.status(204).end();
    }

    if (!current.exists) throw new Rejected(404);
    const data = current.data();
    if (data.ownerId !== uid || data.courseId !== courseId || data.mode !== 'campus' ||
        !/^[0-9a-f-]{36}$/.test(data.key)) throw new Rejected(403);
    const blob = object(data.key);
    if (req.method === 'DELETE') {
      await blob.delete({ ignoreNotFound: true });
      await ref.delete({ lastUpdateTime: current.updateTime });
      return res.status(204).end();
    }
    if (req.method !== 'GET') throw new Rejected(405);
    const [bytes] = await blob.download();
    if (bytes.length !== data.size || digest(bytes) !== data.sha256) throw new Rejected(409);
    if ((await check(db)).get('key') !== data.key) throw new Rejected(404);
    res.set('Content-Disposition', 'attachment');
    res.set('Content-Type', data.type);
    return res.send(bytes);
  } catch (error) {
    // Never reflect SDK errors, credentials, user filenames or paths.
    const status = error instanceof Rejected ? error.status : error.code === 404 ? 404 : 503;
    return res.status(status).end();
  }
}
