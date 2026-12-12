// A signed-in student for the Worker's file, UHPAB and fee paths.
//
// The student signs in with Google or email, so the caller is known by token.
// The student number comes from the link the Worker wrote when the student
// claimed it (student_links/{uid}), never from the request. Access also needs
// a live PIN session: the `pinUntil` claim the Worker sets after a correct PIN
// and clears on sign-out.
//
// Everything here is read with the service account. The rules keep
// student_links closed to apps, so a read made with the student's own token
// would be refused.

import { HttpError } from './common.js';
import { read } from './service_account.js';
import { verifyIdTokenClaims } from './token.js';

// Studying now: active, retake or pushed back.
export const STUDYING = ['active', 'retake', 'pushedBack'];

const PIN_NEEDED = 'Enter your PIN to continue.';

// The link of a student account, or null when this account has none. A linked
// account is a student account only: callers never send it into the staff or
// tutor checks.
export async function studentLink(env, uid, readDoc = read) {
  return readDoc(env, `student_links/${uid}`);
}

// Throws unless the account has a live PIN session. Returns the student the
// link points to: { uid, studentNumber, studentKey, student }.
export async function studentSession(env, claims, link, readDoc = read) {
  if (claims.email_verified === false) throw new HttpError(403, 'Verify your email first.');
  const until = Number(claims.pinUntil);
  if (!Number.isFinite(until) || until <= Math.floor(Date.now() / 1000)) {
    throw new HttpError(403, PIN_NEEDED);
  }
  const student = typeof link?.studentId === 'string' && link.studentId
    ? await readDoc(env, `students/${link.studentId}`)
    : null;
  if (!student || typeof link.studentNumber !== 'string' || typeof link.studentKey !== 'string') {
    throw new HttpError(403, 'You do not have access.');
  }
  return {
    uid: claims.sub,
    studentNumber: link.studentNumber,
    studentKey: link.studentKey,
    student,
  };
}

// The student behind a Bearer token, for the paths that take only a student's
// own account (UHPAB results and fees). No link means no access, and the
// PIN session must be live. Throws `denied` text as a 403.
export async function accountStudent(env, token, denied) {
  const claims = await verifyIdTokenClaims(token, env.FIREBASE_PROJECT_ID);
  const link = await studentLink(env, claims.sub);
  if (!link) throw new HttpError(403, denied);
  return studentSession(env, claims, link);
}
