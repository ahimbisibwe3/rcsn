import { HttpError } from './common.js';
import { jsonBody } from './device_common.js';
import { PIN_SESSION_SECONDS, REAUTH_SECONDS, hmac, json, signedIn } from './student_account.js';
import { requireLinkAdmin } from './student_pin.js';

export async function decideClaim(request, env, tools) {
  const admin = await requireLinkAdmin(request, env, tools);
  const { uid, approve, reason } = await jsonBody(request);
  if (typeof uid !== 'string' || !/^[A-Za-z0-9_-]{1,128}$/.test(uid) ||
      typeof approve !== 'boolean') {
    throw new HttpError(400, 'Invalid request.');
  }
  const claim = await tools.read(env, `student_claims/${uid}`);
  if (claim?.status !== 'pending') throw new HttpError(404, 'That request is no longer waiting.');
  const owner = await tools.read(env, `student_link_owners/${claim.studentKey}`);
  if (approve) {
    if (owner?.uid !== uid) throw new HttpError(409, 'That student number is no longer held.');
    await tools.writeDocument(env, `student_links/${uid}`, {
      studentId: claim.studentId,
      studentNumber: claim.studentNumber,
      studentKey: claim.studentKey,
      linkedAt: new Date(),
      verifiedBy: admin,
    });
    await tools.deleteDocument(env, `student_claims/${uid}`);
  } else {
    const why = typeof reason === 'string' ? reason.trim().slice(0, 200) : '';
    if (why.length < 2) throw new HttpError(400, 'Give a short reason.');
    if (owner?.uid === uid) {
      await tools.deleteDocument(env, `student_link_owners/${claim.studentKey}`);
    }
    await tools.writeDocument(env, `student_claims/${uid}`, {
      ...claim, status: 'rejected', reason: why, decidedBy: admin,
    });
  }
  try {
    await tools.sendPush?.(env, { topic: `rcsn_user_${uid}` }, {
      id: `claim_${uid}`, title: 'Student account',
      body: 'Your account has been reviewed. Open RCSN.', sensitive: false,
    });
  } catch (error) {
    console.error('Claim decision push failed', error.message);
  }
  return json({ ok: true });
}

// ---------------------------------------------------------------- PIN

export async function linkedAccount(env, tools, sub) {
  const link = await tools.read(env, `student_links/${sub}`);
  if (!link) throw new HttpError(403, 'Link your student number first.');
  return link;
}

export async function setPin(request, env, tools) {
  const claims = await signedIn(request, env, tools);
  const sub = claims.sub;
  const body = await jsonBody(request);
  await linkedAccount(env, tools, sub);
  if (typeof body.pin !== 'string' || !/^[0-9]{6}$/.test(body.pin)) {
    throw new HttpError(400, 'The PIN must be 6 digits.');
  }
  const existing = await tools.read(env, `student_pins/${sub}`);
  if (existing) {
    const age = Math.floor(Date.now() / 1000) - Number(claims.auth_time || 0);
    if (!(age >= 0 && age <= REAUTH_SECONDS)) {
      throw new HttpError(403, 'Sign in again to change your PIN.');
    }
  }
  await tools.writeDocument(env, `student_pins/${sub}`, {
    hash: await hmac(env, `student-pin:${sub}`, body.pin),
    setAt: new Date(),
  });
  return verified(env, tools, sub);
}

export async function verified(env, tools, sub) {
  const pinUntil = Math.floor(Date.now() / 1000) + PIN_SESSION_SECONDS;
  await tools.setPinClaim(env, sub, pinUntil);
  return json({ ok: true, pinUntil });
}
