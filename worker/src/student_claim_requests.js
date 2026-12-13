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
import {
  cleanNumber,
  countAttempt,
  findStudent,
  refuseStaff,
  requireLinkAdmin,
  signedIn,
  studentKey,
  words,
} from './student_account.js';
import { activeWith, tell } from './approval_events.js';

const REQUEST_LIMIT = 3; // requests per account per 15 minutes
const NAMES_MAX = 200;
const UID_PATTERN = /^[A-Za-z0-9_-]{1,128}$/;

const json = (data, status = 200) => new Response(JSON.stringify(data), {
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

export async function waitingRequests(request, env, tools) {
  await requireLinkAdmin(request, env, tools);
  const rows = await tools.query(env, '', {
    from: [{ collectionId: 'student_claim_requests' }],
    where: {
      fieldFilter: {
        field: { fieldPath: 'status' }, op: 'EQUAL', value: { stringValue: 'pending' },
      },
    },
    limit: 50,
  });
  const requests = [];
  for (const row of rows) {
    const student = await findStudent(env, tools, row.studentNumber);
    const bio = student ? await tools.read(env, `student_bio/${row.studentKey}`) : null;
    const owner = await tools.read(env, `student_link_owners/${row.studentKey}`);
    requests.push({
      id: row.id,
      email: row.email ?? '',
      studentNumber: row.studentNumber,
      fullNames: row.fullNames,
      dateOfBirth: row.dateOfBirth,
      createdAt: row.createdAt ?? null,
      found: !!student && !student.movedToId,
      recordName: student?.name ?? '',
      nameMatches: !!student && words(row.fullNames) === words(student.name),
      dobMatches: !!bio && bio.dateOfBirth === row.dateOfBirth,
      alreadyLinked: !!owner,
    });
  }
  return json({ requests });
}

export async function decideRequest(request, env, tools) {
  const staffUid = await requireLinkAdmin(request, env, tools);
  const body = await jsonBody(request);
  const uid = body.uid;
  if (typeof uid !== 'string' || !UID_PATTERN.test(uid) ||
      !['approve', 'reject'].includes(body.decision)) {
    throw new HttpError(400, 'Choose a request and a decision.');
  }
  const record = await tools.read(env, `student_claim_requests/${uid}`);
  if (!record || record.status !== 'pending') {
    throw new HttpError(409, 'This request is no longer waiting.');
  }
  const decided = { ...record, decidedBy: staffUid, decidedAt: new Date() };

  if (body.decision === 'reject') {
    const reason = typeof body.reason === 'string' ? body.reason.trim() : '';
    if (reason.length < 2 || reason.length > 200) {
      throw new HttpError(400, 'Give a short reason (2 to 200 characters).');
    }
    await tools.writeDocument(env, `student_claim_requests/${uid}`,
      { ...decided, status: 'rejected', reason });
    console.log(`student claim request rejected ${record.studentKey} by ${staffUid}`);
    return json({ status: 'rejected' });
  }

  const student = await findStudent(env, tools, record.studentNumber);
  if (!student || student.movedToId) {
    throw new HttpError(409, 'There is no active student with that number.');
  }
  if (await tools.read(env, `student_links/${uid}`)) {
    throw new HttpError(409, 'This account is already linked to a student number.');
  }
  const created = await tools.createDocument(env, 'student_link_owners', record.studentKey, {
    uid, linkedAt: new Date(),
  });
  if (!created) {
    throw new HttpError(409,
      'That student number is linked to another account. Unlink it first.');
  }
  await tools.writeDocument(env, `student_links/${uid}`, {
    studentId: student.id,
    studentNumber: student.studentNumber,
    studentKey: record.studentKey,
    linkedAt: new Date(),
  });
  await tools.writeDocument(env, `student_claim_requests/${uid}`,
    { ...decided, status: 'approved' });
  console.log(`student claim request approved ${record.studentKey} by ${staffUid}`);
  return json({ status: 'approved' });
}
