// A student whose details did not match asks the Registrar to check. Nothing
// here links an account by itself: the Registrar decides, after confirming the
// person's identity outside the app.
//
//   POST /student/claim/request          {studentNumber, fullNames, dateOfBirth}
//   GET  /student/claim/request          -> {status, reason}   (own request)
//   GET  /student/claim/requests         waiting requests      Registrar, Principal, Deputy
//   POST /student/claim/requests/decide  {uid, decision, reason}  same roles
//
// Collection `student_claim_requests/{uid}` is read and written by this Worker
// only (default-deny blocks apps). One request per account: a new one replaces
// the old. The Worker never says whether a student number exists.

import { HttpError } from './common.js';
import { jsonBody } from './device_common.js';
import { cleanNumber, countAttempt, refuseStaff, signedIn, studentKey } from './student_account.js';
import { activeWith, tell } from './approval_events.js';

const REQUEST_LIMIT = 3; // requests per account per 15 minutes

const NAMES_MAX = 200;

export const UID_PATTERN = /^[A-Za-z0-9_-]{1,128}$/;

export const json = (data, status = 200) => new Response(JSON.stringify(data), {
  status,
  headers: { 'Content-Type': 'application/json' },
});

export async function requestVerification(request, env, tools) {
  const { sub, email } = await signedIn(request, env, tools);
  const body = await jsonBody(request);
  const number = cleanNumber(body.studentNumber);
  const names = typeof body.fullNames === 'string' ? body.fullNames.trim() : '';
  const dob = body.dateOfBirth;
  if (!number || number.length > 80) throw new HttpError(400, 'Enter your student number.');
  if (names.split(/\s+/).filter(Boolean).length < 2 || names.length > NAMES_MAX) {
    throw new HttpError(400, 'Enter your full names.');
  }
  if (typeof dob !== 'string' || !/^[0-9]{4}-[0-9]{2}-[0-9]{2}$/.test(dob)) {
    throw new HttpError(400, 'Choose your date of birth.');
  }
  await refuseStaff(env, tools, sub);
  if (await tools.read(env, `student_links/${sub}`)) {
    throw new HttpError(409, 'This account is already linked to a student number.');
  }
  await countAttempt(env, tools, `req_${sub}`, REQUEST_LIMIT);

  const now = new Date();
  await tools.writeDocument(env, `student_claim_requests/${sub}`, {
    status: 'pending',
    studentNumber: number,
    studentKey: studentKey(number),
    fullNames: names,
    dateOfBirth: dob,
    email: typeof email === 'string' ? email : '',
    createdAt: now,
  });

  const stampId = now.toISOString().replace(/[^0-9]/g, '');
  const registrars = await activeWith(env, tools, ['registrar']);
  await tell(env, tools, registrars, (person) => ({
    id: `scr_${sub}_${stampId}_${person.id}`,
    kind: 'student_claim_request',
    title: 'Student verification request',
    body: `${names} asked you to verify student number ${number}. ` +
      'Open Account requests to review it.',
    fromUid: sub,
    fromName: names,
    ref: { type: 'student_claim_request', id: sub },
  }));
  return json({ status: 'pending' });
}

export async function ownRequest(request, env, tools) {
  const { sub } = await signedIn(request, env, tools);
  const record = await tools.read(env, `student_claim_requests/${sub}`);
  // An approved request shows as linked in /student/status, not here.
  if (!record || record.status === 'approved') return json({ status: 'none', reason: '' });
  return json({ status: record.status, reason: record.reason ?? '' });
}

export { decideRequest, waitingRequests } from './student_claim_waiting.js';
