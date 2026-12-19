// POST /student/activate  {studentNumber, fullNames, code, password}
// No sign-in needed: the code is the proof. If number, names and code all
// match, a sign-in is created for the student, tied to the number, and the
// code is used up. The app then signs in with the returned `email`.
//
// Sign-in email: a real one is added later in the profile; until then the
// account uses a hidden address that only this flow knows.

import { HttpError } from './common.js';
import { jsonBody, sameHash } from './device_common.js';
import { NO_MATCH, NUMBER_LIMIT, cleanNumber, countAttempt, findStudent, json, studentKey, words } from './student_account.js';
import { cleanActivationCode, codeHash } from './activation.js';
import { createUser, deleteUser } from './auth_admin.js';

export const MIN_PASSWORD = 8;

export const hiddenEmail = (key) => `${key.toLowerCase()}@students.rcsn.invalid`;

export async function activate(request, env, tools) {
  const body = await jsonBody(request);
  const number = cleanNumber(body.studentNumber);
  if (!number || number.length > 80) throw new HttpError(400, 'Enter your admission number.');
  const password = typeof body.password === 'string' ? body.password : '';
  if (password.length < MIN_PASSWORD || password.length > 100) {
    throw new HttpError(400, `Choose a password of at least ${MIN_PASSWORD} characters.`);
  }
  const key = studentKey(number);
  await countAttempt(env, tools, `act_${key}`, NUMBER_LIMIT);

  const student = await findStudent(env, tools, number);
  const record = await tools.read(env, `activation_codes/${key}`);
  const given = cleanActivationCode(body.code);
  const givenName = words(body.fullNames);
  // Everything is evaluated before deciding, so timing does not say which part failed.
  const checks = [
    !!student && !student.movedToId,
    givenName.split(' ').length >= 2 && givenName === words(student?.name),
    !!record && !record.used && new Date(record.expiresAt).getTime() > Date.now(),
    !!record && sameHash(await codeHash(env, key, given), record.hash),
  ];
  if (!checks.every(Boolean)) throw new HttpError(403, NO_MATCH);

  const create = tools.createUser ?? createUser;
  const remove = tools.deleteUser ?? deleteUser;
  const email = hiddenEmail(key);
  const uid = await create(env, { email, password, displayName: student.name });
  const reserved = await tools.createDocument(env, 'student_link_owners', key, {
    uid, linkedAt: new Date(),
  });
  if (!reserved) {
    await remove(env, uid);
    throw new HttpError(409, 'This student already has an account. Contact the Registrar.');
  }
  await tools.writeDocument(env, `student_links/${uid}`, {
    studentId: student.id, studentNumber: student.studentNumber, studentKey: key,
    loginEmail: email, linkedAt: new Date(),
  });
  await tools.writeDocument(env, `account_kinds/${uid}`, { kind: 'student' });
  await tools.writeDocument(env, `activation_codes/${key}`, {
    ...record, used: true, usedAt: new Date(),
  });
  await tools.deleteDocument(env, `claim_attempts/act_${key}`);
  return json({ activated: true, email });
}
