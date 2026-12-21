import { initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore } from 'firebase-admin/firestore';
import { onSchedule } from 'firebase-functions/v2/scheduler';
import { processDeletions } from './process-deletions.js';

initializeApp();

export const removeQueuedAccounts = onSchedule({
  schedule: 'every 5 minutes',
  maxInstances: 1,
  timeoutSeconds: 540,
}, async () => processDeletions(getFirestore(), getAuth()));
