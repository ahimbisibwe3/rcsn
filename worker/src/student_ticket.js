import { HttpError } from './common.js';
import { jsonBody, sameHash } from './device_common.js';
import { accountKind } from './account_kind.js';
import { followReentry } from './student_recovery.js';
import { NO_MATCH, NUMBER_LIMIT, PIN_LIMIT, TICKET_MS, UID_LIMIT, cleanNumber, countAttempt, counterPath, findStudent, hmac, json, signedIn, studentKey, ticketFor, words } from './student_account.js';

export async function readTicket(env, uid, ticket) {
  const [text, mac] = typeof ticket === 'string' ? ticket.split('.') : [];
  if (!text || !mac || !sameHash(mac, await hmac(env, 'claim-ticket', `${uid}|${text}`))) return null;
  try {
    const payload = JSON.parse(atob(text));
    return payload.expires > Date.now() ? payload : null;
  } catch {
    return null;
  }
}

// ---------------------------------------------------------------- Status

export async function studentStatus(request, env, tools) {
  const { sub } = await signedIn(request, env, tools);
  const link = await followReentry(
    env, tools, sub, await tools.read(env, `student_links/${sub}`));
  const pin = link ? await tools.read(env, `student_pins/${sub}`) : null;
  const used = link
    ? Number((await tools.read(env, counterPath(`pin_${sub}`)))?.failures) || 0
    : 0;
  const claim = link ? null : await tools.read(env, `student_claims/${sub}`);
  return json({
    linked: !!link, pinSet: !!pin, locked: used >= PIN_LIMIT,
    pending: claim?.status === 'pending',
    rejectionReason: claim?.status === 'rejected' ? claim.reason : null,
  });
}

// ---------------------------------------------------------------- Claim

// A staff or tutor account never claims a student number.
export async function refuseStaff(env, tools, uid) {
  if (await accountKind(env, tools, uid) === 'staff') {
    throw new HttpError(403, 'A staff account cannot claim a student number.');
  }
}

export async function claimCheck(request, env, tools) {
  const { sub } = await signedIn(request, env, tools);
  const body = await jsonBody(request);
  const number = cleanNumber(body.studentNumber);
  if (!number || number.length > 80) throw new HttpError(400, 'Enter your student number.');
  const key = studentKey(number);
  await refuseStaff(env, tools, sub);

  await countAttempt(env, tools, `uid_${sub}`, UID_LIMIT);
  await countAttempt(env, tools, `num_${key}`, NUMBER_LIMIT);

  const student = await findStudent(env, tools, number);
  const bio = student ? await tools.read(env, `student_bio/${key}`) : null;
  const givenName = words(body.fullNames);
  // Evaluate everything before deciding, so timing does not say which part failed.
  const checks = [
    !!student && !student.movedToId,
    givenName.split(' ').length >= 2 && givenName === words(student?.name),
    typeof body.dateOfBirth === 'string' &&
      /^[0-9]{4}-[0-9]{2}-[0-9]{2}$/.test(body.dateOfBirth) &&
      body.dateOfBirth === bio?.dateOfBirth,
  ];
  if (!checks.every(Boolean)) throw new HttpError(403, NO_MATCH);

  const owner = await tools.read(env, `student_link_owners/${key}`);
  if (owner && owner.uid !== sub) {
    throw new HttpError(409, 'This student number is already linked to another account. Contact the Registrar.');
  }
  return json({
    student: {
      name: student.name,
      studentNumber: student.studentNumber,
      programType: student.programType ?? '',
      status: student.status ?? '',
    },
    ticket: await ticketFor(env, sub, {
      studentId: student.id, studentKey: key, expires: Date.now() + TICKET_MS,
    }),
  });
}
