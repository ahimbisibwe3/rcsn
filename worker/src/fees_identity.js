// Who is asking, shared by the fee lookup and the circular: a student's Bearer
// token, or a parent's guardian name with two answers. Counts the lookup against
// the daily quota and returns the payment code with that code's fee records.

import { HttpError } from './common.js';
import { query } from './service_account.js';
import { accountStudent } from './student_session.js';
import { ANSWER_FIELDS, bioKey } from './fees_common.js';
import { spend } from './fees_quota.js';
import { verify } from './fees_verify.js';

export async function identify(request, env, denied = 'You do not have access to these fees.') {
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
      await accountStudent(env, auth.slice(7), denied);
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
  return { code, records };
}
