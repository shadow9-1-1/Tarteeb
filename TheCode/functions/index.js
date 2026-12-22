import { initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore } from 'firebase-admin/firestore';
import { getStorage } from 'firebase-admin/storage';
import { onRequest } from 'firebase-functions/v2/https';
import { handleMaterial } from './course-material.js';
import { onSchedule } from 'firebase-functions/v2/scheduler';
import { processDeletions } from './process-deletions.js';

initializeApp();

export const courseMaterial = onRequest({
  region: 'us-central1', timeoutSeconds: 60, maxInstances: 5, concurrency: 4,
}, (req, res) => handleMaterial(req, res, getAuth(), getFirestore(), getStorage().bucket()));

export const removeQueuedAccounts = onSchedule({
  schedule: 'every 5 minutes',
  maxInstances: 1,
  timeoutSeconds: 540,
}, async () => processDeletions(getFirestore(), getAuth(), undefined, getStorage().bucket()));
