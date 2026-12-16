// Fees via service account, only after the check. POST /fees {code} with a
// student's Bearer token, or {code, guardian, answers} for parents (two of
// ANSWER_FIELDS).

import { HttpError } from './common.js';
import { read, query } from './service_account.js';
import { accountStudent } from './student_session.js';
import { ANSWER_FIELDS, bioKey } from './fees_common.js';
import { spend } from './fees_quota.js';
import { verify } from './fees_verify.js';

export async function fees(request, env) {
  let body;
  try {
    const text = await request.text();
    if (text.length > 4000) throw new Error('too long');
    body = JSON.parse(text);
  } catch {
    throw new HttpError(400, 'Invalid request.');
  }
  // A signed-in student: the number comes from the account's link, so a typed
  // number is ignored. Parents with no account send no token and keep the
  // guardian check below.
  const auth = request.headers.get('Authorization') || '';
  let key = null; // whose quota this lookup uses
  if (auth.startsWith('Bearer ')) {
    const { studentNumber, studentKey } =
      await accountStudent(env, auth.slice(7), 'You do not have access to these fees.');
    body = { ...body, studentNumber };
    key = studentKey;
  } else if (body && typeof body === 'object') {
    // No account: a typed student number is never trusted. Parents use the
    // guardian check below.
    body = { ...body };
    delete body.studentNumber;
  }
  const code = String(body?.code ?? '').replace(/\s/g, '').toUpperCase();
  if (!/^[A-Z0-9]{4,10}$/.test(code)) throw new HttpError(400, 'Enter a valid payment code.');
  if (typeof body.studentNumber !== 'string') {
    const keys = Object.keys(body.answers || {});
    if (typeof body.guardian !== 'string' || keys.length !== 2 ||
        !keys.every((k) => ANSWER_FIELDS.includes(k))) {
      throw new HttpError(400, 'Enter the parent or guardian names and answer two questions.');
    }
  }

  // A student's lookup is counted before anything is read.
  if (key) await spend(env, key);
  const records = await query(env, '', {
    from: [{ collectionId: 'student_fees' }],
    where: { fieldFilter: {
      field: { fieldPath: 'paymentNumber' }, op: 'EQUAL', value: { stringValue: code },
    } },
  });
  // A parent's lookup is counted against the student the code belongs to; a
  // code that names no student is counted against the code itself.
  if (!key) {
    const number = records.find((r) => r.studentNumber)?.studentNumber;
    await spend(env, number ? bioKey(number) : `code_${code}`);
  }
  if (!(await verify(env, body, records, code))) {
    // Never say which part was wrong.
    throw new HttpError(403, 'Those details do not match our records.');
  }

  records.sort((a, b) => b.year - a.year || b.semester - a.semester);
  const out = [];
  for (const r of records) {
    const payments = await query(env, `/student_fees/${r.id}`, {
      from: [{ collectionId: 'payments' }],
      orderBy: [{ field: { fieldPath: 'createdAt' }, direction: 'DESCENDING' }],
    });
    out.push({
      paymentNumber: code, studentNumber: r.studentNumber, name: r.name, programType: r.programType,
      year: r.year, semester: r.semester, tuition: r.tuition, paid: r.paid,
      payments: payments.map((p) => ({
        amount: p.amount, method: p.method, reference: p.reference, createdAt: p.createdAt,
      })),
    });
  }
  return Response.json({ records: out }, { headers: { 'Cache-Control': 'no-store' } });
}

export { read, query };
export { DAILY_LOOKUPS, ANSWER_FIELDS, kampalaDay } from './fees_common.js';
