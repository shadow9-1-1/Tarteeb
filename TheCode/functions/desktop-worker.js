// One pass per scheduled run. This entry point is separate from Cloud Functions.
import { createRequire } from 'node:module';
import { pathToFileURL } from 'node:url';
import { initializeApp, deleteApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { Firestore } from 'firebase-admin/firestore';
import { GoogleAuth, OAuth2Client } from 'google-auth-library';
import { processWithoutBuckets } from './process-deletions.js';

const projectId = 'tarteeb-402-prod';

export function isEmptyInventory(response) {
  return response.status === 200 && response.body?.kind === 'storage#buckets' &&
    !('nextPageToken' in response.body) &&
    (!('items' in response.body) || (Array.isArray(response.body.items) && response.body.items.length === 0));
}

export function checkEnvironment(args, env) {
  if (args.length !== 1 || !['--check', '--process'].includes(args[0])) {
    throw new Error('Specify --check or --process.');
  }
  if (Object.keys(env).some(key => key.endsWith('_EMULATOR_HOST') && env[key]) ||
      env.FIREBASE_TOKEN || env.FIREBASE_CONFIG || env.FUNCTIONS_EMULATOR ||
      [env.GCLOUD_PROJECT, env.GOOGLE_CLOUD_PROJECT].some(id => id && id !== projectId)) {
    throw new Error('Conflicting Firebase environment.');
  }
}

async function main(args) {
  checkEnvironment(args, process.env);
  // Use the pinned Firebase CLI's active login in memory. No exported key,
  // password, access token or service-account file in the scheduled task.
  const cli = createRequire(new URL('../test/firestore_rules/package.json', import.meta.url));
  const auth = cli('firebase-tools/lib/auth');
  const api = cli('firebase-tools/lib/apiv2');
  const account = auth.getGlobalDefaultAccount();
  if (!account) throw new Error('No CLI login.');
  auth.setActiveAccount({}, account);
  const token = await api.getAccessToken();
  const oauth = new OAuth2Client();
  oauth.setCredentials({ access_token: token });
  const db = new Firestore({ projectId, auth: new GoogleAuth({ projectId, authClient: oauth }) });
  const app = initializeApp({ projectId, credential: {
    getAccessToken: async () => ({ access_token: token, expires_in: 300 }),
  } });
  const storage = new api.Client({ urlPrefix: 'https://storage.googleapis.com' });
  const verifyEmpty = async () => isEmptyInventory(await storage.get('/storage/v1/b', {
    queryParams: { project: projectId, maxResults: 1, fields: 'kind,items(name),nextPageToken' },
    skipLog: { resBody: true },
  }));
  try {
    if (args[0] === '--check') {
      const pending = await db.collection('accountDeletions').where('status', '==', 'queued').count().get();
      console.log('Queued requests:', pending.data().count);
      if (!await verifyEmpty()) throw new Error('Storage not empty.');
      console.log('Storage inventory verified empty. No changes made.');
    } else {
      // A workstation clock change must not expire a server-side token lock.
      const { readTime } = await db.collection('accountDeletions').select().limit(1).get();
      await processWithoutBuckets(db, getAuth(app), verifyEmpty, readTime);
      console.log('Deletion queue pass complete.');
    }
  } finally {
    await Promise.all([db.terminate(), deleteApp(app)]);
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  main(process.argv.slice(2)).catch(() => {
    console.error('Deletion worker failed. Check CLI sign-in, project access, service availability and storage inventory.');
    process.exitCode = 1;
  });
}
