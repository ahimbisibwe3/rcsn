// A linked student account after the claim: a forgotten PIN, re-entry under a
// new number, and the Registrar's corrections.
//
//   POST /student/pin/reset  {studentNumber, fullNames, dateOfBirth,
//                             setNumber, guardian}
//   POST /student/relink     {studentNumber, newStudentNumber}  Registrar,
//                             Principal, Deputy

import { HttpError } from './common.js';
import { jsonBody } from './device_common.js';
import {
  cleanNumber,
  countAttempt,
  counterPath,
  findStudent,
  linkedAccount,
  requireLinkAdmin,
  signedIn,
  studentKey,
  words,
} from './student_account.js';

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
async function moveSome(env, tools, sources, to) {
  for (let i = 0; i < sources.length; i++) {
    if (!(await moveQuestions(env, tools, sources[i], to))) return sources.slice(i);
  }
  return [];
}

// The link, with `questionsFrom` listing old keys whose questions are still
// being moved (finished on the student's next status check or PIN entry).
function saveLink(env, tools, uid, link, questionsFrom) {
  return tools.writeDocument(env, `student_links/${uid}`, {
    studentId: link.studentId,
    studentNumber: link.studentNumber,
    studentKey: link.studentKey,
    linkedAt: link.linkedAt ? new Date(link.linkedAt) : new Date(),
    ...(questionsFrom.length ? { questionsFrom } : {}),
  });
}

// Moves a link to another student record. False when that number already
// belongs to a different account.
async function moveLink(env, tools, uid, studentId, student) {
  const key = studentKey(student.studentNumber);
  const created = await tools.createDocument(env, 'student_link_owners', key, {
    uid, linkedAt: new Date(),
  });
  if (!created && (await tools.read(env, `student_link_owners/${key}`))?.uid !== uid) {
    return false;
  }
  const existing = await tools.read(env, `student_links/${uid}`);
  const old = existing?.studentKey;
  const profile = old && old !== key
    ? await tools.read(env, `student_profiles/${old}`) : null;
  if (profile?.photo) {
    await tools.writeDocument(env, `student_profiles/${key}`, {
      photo: profile.photo, updatedAt: new Date(),
    });
    await tools.deleteDocument(env, `student_profiles/${old}`);
  }
  // Keys still waiting from an earlier move come first, then the one just left.
  const sources = [...new Set([
    ...(existing?.questionsFrom ?? []),
    ...(old && old !== key ? [old] : []),
  ])].filter((from) => from !== key);
  const left = await moveSome(env, tools, sources, key);
  await saveLink(env, tools, uid, {
    studentId, studentNumber: student.studentNumber, studentKey: key,
  }, left);
  return true;
}

// A re-entered student has a new record; the old one points at it
// (`movedToId`). The link and the PIN follow. The old number keeps its owner,
// so nobody else can claim it.
export async function followReentry(env, tools, uid, link) {
  let current = link;
  let moved = false; // a batch of questions already went this call
  for (let hops = 0; current && hops < 5; hops++) {
    const record = await tools.read(env, `students/${current.studentId}`);
    if (!record?.movedToId) break;
    const next = await tools.read(env, `students/${record.movedToId}`);
    if (!next || !(await moveLink(env, tools, uid, record.movedToId, next))) break;
    moved = true;
    current = await tools.read(env, `student_links/${uid}`);
  }
  // Questions that did not all fit in one batch follow on later checks, one
  // batch per call.
  if (!moved && current?.questionsFrom?.length) {
    const left = await moveSome(env, tools, current.questionsFrom, current.studentKey);
    await saveLink(env, tools, uid, current, left);
    current = await tools.read(env, `student_links/${uid}`);
  }
  return current;
}

export async function relink(request, env, tools) {
  const sub = await requireLinkAdmin(request, env, tools);
  const body = await jsonBody(request);
  const from = cleanNumber(body.studentNumber);
  const to = cleanNumber(body.newStudentNumber);
  if (!from || !to || from === to) throw new HttpError(400, 'Enter both student numbers.');
  const fromKey = studentKey(from);
  const owner = await tools.read(env, `student_link_owners/${fromKey}`);
  const link = owner?.uid ? await tools.read(env, `student_links/${owner.uid}`) : null;
  if (!link) throw new HttpError(404, 'That student number is not linked.');
  const student = await findStudent(env, tools, to);
  if (!student || student.movedToId) throw new HttpError(404, 'No current student has the new number.');
  if (!(await moveLink(env, tools, owner.uid, student.id, student))) {
    throw new HttpError(409, 'The new number is already linked to another account.');
  }
  await tools.deleteDocument(env, `student_link_owners/${fromKey}`);
  await tools.setPinClaim(env, owner.uid, 0);
  console.log(`student relinked ${fromKey} to ${studentKey(to)} by ${sub}`);
  return Response.json({ relinked: true });
}
