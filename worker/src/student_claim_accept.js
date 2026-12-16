import { HttpError } from './common.js';
import { jsonBody } from './device_common.js';
import { NO_MATCH, json, signedIn } from './student_account.js';
import { readTicket, refuseStaff } from './student_ticket.js';
import { requireLinkAdmin } from './student_pin.js';

export async function claimAccept(request, env, tools) {
  const { sub } = await signedIn(request, env, tools);
  const body = await jsonBody(request);
  const ticket = await readTicket(env, sub, body.ticket);
  if (!ticket) throw new HttpError(403, 'This confirmation expired. Enter your details again.');
  const { studentId, studentKey: key } = ticket;
  await refuseStaff(env, tools, sub);

  const existing = await tools.read(env, `student_links/${sub}`);
  if (existing && existing.studentKey !== key) {
    throw new HttpError(409, 'This account is already linked to a student number.');
  }
  if (existing) return json({ linked: true });
  const student = await tools.read(env, `students/${studentId}`);
  if (!student) throw new HttpError(403, NO_MATCH);

  // createDocument returns false when the number already has an owner.
  const created = await tools.createDocument(env, 'student_link_owners', key, {
    uid: sub, linkedAt: new Date(),
  });
  // An owner that is already this account is a retry after a failed save.
  if (!created && (await tools.read(env, `student_link_owners/${key}`))?.uid !== sub) {
    throw new HttpError(409, 'This student number is already linked to another account. Contact the Registrar.');
  }
  await tools.writeDocument(env, `student_links/${sub}`, {
    studentId,
    studentNumber: student.studentNumber,
    studentKey: key,
    linkedAt: new Date(),
  });
  // A request left waiting by the earlier approval step is settled by this.
  const waiting = await tools.read(env, `student_claims/${sub}`);
  if (waiting?.status === 'pending') {
    await tools.writeDocument(env, `student_claims/${sub}`, {
      ...waiting, status: 'approved', decidedAt: new Date(),
    });
  }
  return json({ linked: true });
}

export async function pendingClaims(request, env, tools) {
  await requireLinkAdmin(request, env, tools);
  const rows = await tools.query(env, '', {
    from: [{ collectionId: 'student_claims' }],
    where: {
      fieldFilter: {
        field: { fieldPath: 'status' }, op: 'EQUAL', value: { stringValue: 'pending' },
      },
    },
  });
  return json({
    claims: rows.map((c) => ({ uid: c.id, name: c.name, studentNumber: c.studentNumber })),
  });
}
