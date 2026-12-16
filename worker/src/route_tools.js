// The service functions handed to the route handlers.

import { verifyIdToken, verifyIdTokenClaims } from './token.js';
import { sendPush } from './fcm.js';
import {
  createDocument,
  deleteDocument,
  incrementCounter,
  query,
  read,
  setPinClaim,
  writeDocument,
} from './service_account.js';

export const studentTools = {
  verifyIdTokenClaims,
  read,
  query,
  createDocument,
  writeDocument,
  deleteDocument,
  increment: incrementCounter,
  setPinClaim,
};

export const notificationTools = {
  verifyIdToken,
  read,
  query,
  createDocument,
  writeDocument,
  deleteDocument,
  sendPush,
};
