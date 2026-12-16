import { HttpError } from './common.js';
import { jsonBody, sameHash } from './device_common.js';
import { followReentry } from './student_recovery.js';
import { PIN_LIMIT, UNLINK_ROLES, cleanNumber, countAttempt, counterPath, hmac, json, signedIn, studentKey } from './student_account.js';
import { linkedAccount, verified } from './student_claim_decide.js';

export async function verifyPin(request, env, tools) {
  const { sub } = await signedIn(request, env, tools);
  const body = await jsonBody(request);
  const link = await linkedAccount(env, tools, sub);
  await countAttempt(env, tools, `pin_${sub}`, PIN_LIMIT);
  const record = await tools.read(env, `student_pins/${sub}`);
  const given = typeof body.pin === 'string' && /^[0-9]{6}$/.test(body.pin)
    ? await hmac(env, `student-pin:${sub}`, body.pin) : '';
  if (!record || !sameHash(given, record.hash)) throw new HttpError(401, 'Wrong PIN.');
  await tools.deleteDocument(env, counterPath(`pin_${sub}`));
  await followReentry(env, tools, sub, link);
  return verified(env, tools, sub);
}

// ---------------------------------------------------------------- Sign-out

// The app calls this as the student signs out. Without it the claim would
// stay valid for its 12 hours and a new sign-in would skip the PIN.
export async function endSession(request, env, tools) {
  const { sub } = await signedIn(request, env, tools);
  await tools.setPinClaim(env, sub, 0);
  return json({ ok: true });
}

// ---------------------------------------------------------------- Unlink

export async function requireLinkAdmin(request, env, tools) {
  const { sub } = await signedIn(request, env, tools);
  const staff = await tools.read(env, `staff/${sub}`);
  if (staff?.status !== 'active' || !UNLINK_ROLES.includes(staff.role)) {
    throw new HttpError(403, 'Only the Registrar or the Principal level can do this.');
  }
  return sub;
}

export async function unlink(request, env, tools) {
  const sub = await requireLinkAdmin(request, env, tools);
  const body = await jsonBody(request);
  const number = cleanNumber(body.studentNumber);
  if (!number) throw new HttpError(400, 'Enter the student number.');
  const key = studentKey(number);
  const owner = await tools.read(env, `student_link_owners/${key}`);
  if (!owner?.uid) throw new HttpError(404, 'That student number is not linked.');
  // After a re-entry the link may point at a newer number: free that too.
  const link = await tools.read(env, `student_links/${owner.uid}`);
  if (link?.studentKey && link.studentKey !== key) {
    await tools.deleteDocument(env, `student_link_owners/${link.studentKey}`);
  }
  // A wrong claimant's photo must not stay on the record.
  for (const used of new Set([key, link?.studentKey ?? key])) {
    await tools.deleteDocument(env, `student_profiles/${used}`);
  }
  await tools.deleteDocument(env, `student_links/${owner.uid}`);
  await tools.deleteDocument(env, `student_pins/${owner.uid}`);
  await tools.deleteDocument(env, `student_link_owners/${key}`);
  await tools.setPinClaim(env, owner.uid, 0);
  console.log(`student unlinked ${key} by ${sub}`);
  return json({ unlinked: true });
}
