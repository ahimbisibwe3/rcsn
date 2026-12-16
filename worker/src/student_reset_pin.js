import { HttpError } from './common.js';
import { jsonBody } from './device_common.js';
import { cleanNumber, countAttempt, counterPath, linkedAccount, signedIn, words } from './student_account.js';

const RESET_LIMIT = 5; // per account and per number, per 15 minutes

const NO_MATCH = 'These details do not match. Check them or contact the Registrar.';

const NO_GUARDIAN = 'No parent or guardian is on record for you. See the Bursar.';

// The parent or guardian names the Bursar keeps for the student's payment codes.
async function guardiansOf(env, tools, number) {
  const fees = await tools.query(env, '', {
    from: [{ collectionId: 'student_fees' }],
    where: {
      fieldFilter: {
        field: { fieldPath: 'studentNumber' }, op: 'EQUAL', value: { stringValue: number },
      },
    },
    limit: 20,
  });
  const names = [];
  for (const code of new Set(fees.map((f) => f.paymentNumber).filter(Boolean))) {
    names.push(...((await tools.read(env, `fee_guardians/${code}`))?.names ?? []));
  }
  return names.map(words).filter(Boolean);
}

export async function resetPin(request, env, tools) {
  const { sub } = await signedIn(request, env, tools);
  const body = await jsonBody(request);
  const link = await linkedAccount(env, tools, sub);
  await countAttempt(env, tools, `reset_uid_${sub}`, RESET_LIMIT);
  await countAttempt(env, tools, `reset_num_${link.studentKey}`, RESET_LIMIT);

  const guardians = await guardiansOf(env, tools, link.studentNumber);
  if (!guardians.length) throw new HttpError(409, NO_GUARDIAN);
  const student = await tools.read(env, `students/${link.studentId}`);
  const bio = await tools.read(env, `student_bio/${link.studentKey}`);
  // Evaluate everything before deciding.
  const checks = [
    cleanNumber(body.studentNumber) === link.studentNumber,
    !!student && words(body.fullNames) === words(student.name),
    !!bio?.dateOfBirth && body.dateOfBirth === bio.dateOfBirth,
    student?.setNumber != null && Number(body.setNumber) === Number(student.setNumber),
    guardians.includes(words(body.guardian)),
  ];
  if (!checks.every(Boolean)) throw new HttpError(403, NO_MATCH);

  await tools.deleteDocument(env, `student_pins/${sub}`);
  await tools.deleteDocument(env, counterPath(`pin_${sub}`));
  await tools.setPinClaim(env, sub, 0);
  return Response.json({ reset: true });
}

// Their questions stay theirs under the new number. One batch is moved per
// call, to stay within the Worker's request budget; true when none are left
// under `from`.
const QUESTION_BATCH = 40;

async function moveQuestions(env, tools, from, to) {
  const rows = await tools.query(env, '', {
    from: [{ collectionId: 'student_questions' }],
    where: {
      fieldFilter: {
        field: { fieldPath: 'studentKey' }, op: 'EQUAL', value: { stringValue: from },
      },
    },
    limit: QUESTION_BATCH,
  });
  for (const { id, ...question } of rows) {
    await tools.writeDocument(env, `student_questions/${id}`, {
      ...question,
      studentKey: to,
      // The query returns times as text.
      ...Object.fromEntries(['createdAt', 'answeredAt', 'removedAt']
        .filter((f) => question[f])
        .map((f) => [f, new Date(question[f])])),
    });
  }
  return rows.length < QUESTION_BATCH;
}

// Moves one batch of questions from the first key that still has any. Returns
// the keys that still hold questions, in order (empty when all are moved).
export async function moveSome(env, tools, sources, to) {
  for (let i = 0; i < sources.length; i++) {
    if (!(await moveQuestions(env, tools, sources[i], to))) return sources.slice(i);
  }
  return [];
}
