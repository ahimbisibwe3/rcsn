import { HttpError } from './common.js';
import { jsonBody } from './device_common.js';
import { findStudent, requireLinkAdmin, words } from './student_account.js';
import { UID_PATTERN, json } from './student_claim_requests.js';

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
