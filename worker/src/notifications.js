import { HttpError } from './common.js';

const MAX_BODY_BYTES = 5000;
const ALLOWED_STAFF_ROLES = new Set([
  'principal',
  'deputyPrincipal',
  'registrar',
  'bursar',
]);
const TOKEN_PATTERN = /^[\x21-\x7e]{20,4096}$/;
const REQUEST_ID_PATTERN = /^[A-Za-z0-9_-]{16,80}$/;

async function jsonBody(request) {
  const text = await request.text();
  if (text.length > MAX_BODY_BYTES) throw new HttpError(413, 'Request is too large.');
  try {
    return JSON.parse(text);
  } catch {
    throw new HttpError(400, 'Invalid request.');
  }
}

function bearerToken(request) {
  const header = request.headers.get('Authorization') || '';
  if (!header.startsWith('Bearer ')) {
    throw new HttpError(401, 'Sign in to use notifications.');
  }
  return header.slice(7);
}

async function activeAccount(env, uid, tools) {
  const staff = await tools.read(env, `staff/${uid}`);
  if (staff?.status === 'active') {
    return {
      uid,
      name: staff.name || 'Staff member',
      role: staff.role,
      type: 'staff',
      allowedToSend: ALLOWED_STAFF_ROLES.has(staff.role),
    };
  }
  const tutor = await tools.read(env, `tutors/${uid}`);
  if (tutor?.status === 'active') {
    return {
      uid,
      name: tutor.name || 'Tutor',
      role: 'tutor',
      type: 'tutor',
      allowedToSend: true,
    };
  }
  return null;
}

async function senderFor(request, env, tools) {
  const uid = await tools.verifyIdToken(bearerToken(request), env.FIREBASE_PROJECT_ID);
  const sender = await activeAccount(env, uid, tools);
  if (!sender || !sender.allowedToSend) {
    throw new HttpError(403, 'Your account cannot send notifications.');
  }
  return sender;
}

async function recipients(env, tools) {
  const [staff, tutors] = await Promise.all([
    tools.query(env, '', { from: [{ collectionId: 'staff' }] }),
    tools.query(env, '', { from: [{ collectionId: 'tutors' }] }),
  ]);
  return [
    ...staff
      .filter((account) => account.status === 'active')
      .map((account) => ({
        uid: account.id,
        name: account.name || 'Staff member',
        role: account.position || account.role || 'staff',
      })),
    ...tutors
      .filter((account) => account.status === 'active')
      .map((account) => ({ uid: account.id, name: account.name || 'Tutor', role: 'tutor' })),
  ];
}

export async function notificationRecipients(request, env, tools) {
  await senderFor(request, env, tools);
  return Response.json({ recipients: await recipients(env, tools) });
}

export async function registerNotificationDevice(request, env, tools) {
  const uid = await tools.verifyIdToken(bearerToken(request), env.FIREBASE_PROJECT_ID);
  const sender = await activeAccount(env, uid, tools);
  if (!sender) throw new HttpError(403, 'Only active staff or tutors can register a device.');
  const body = await jsonBody(request);
  const token = body?.token;
  const platform = body?.platform;
  if (typeof token !== 'string' || !TOKEN_PATTERN.test(token) ||
      !['android', 'ios', 'macos'].includes(platform)) {
    throw new HttpError(400, 'Invalid device registration.');
  }

  const digest = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(token));
  const tokenId = [...new Uint8Array(digest)]
    .map((byte) => byte.toString(16).padStart(2, '0')).join('');
  await tools.writeDocument(
    env,
    `notification_devices/${sender.uid}/tokens/${tokenId}`,
    { token, platform, updatedAt: new Date() },
  );
  return Response.json({ registered: true });
}

export async function unregisterNotificationDevice(request, env, tools) {
  const uid = await tools.verifyIdToken(bearerToken(request), env.FIREBASE_PROJECT_ID);
  const sender = await activeAccount(env, uid, tools);
  if (!sender) throw new HttpError(403, 'Only active staff or tutors can unregister a device.');
  const body = await jsonBody(request);
  const token = body?.token;
  if (typeof token !== 'string' || !TOKEN_PATTERN.test(token)) {
    throw new HttpError(400, 'Invalid device registration.');
  }
  const digest = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(token));
  const tokenId = [...new Uint8Array(digest)]
    .map((byte) => byte.toString(16).padStart(2, '0')).join('');
  await tools.deleteDocument(
    env,
    `notification_devices/${sender.uid}/tokens/${tokenId}`,
  );
  return Response.json({ registered: false });
}

export async function sendNotification(request, env, tools) {
  const sender = await senderFor(request, env, tools);
  const body = await jsonBody(request);
  const toUid = body?.toUid;
  const title = typeof body?.title === 'string' ? body.title.trim() : '';
  const message = typeof body?.body === 'string' ? body.body.trim() : '';
  const sensitive = body?.sensitive;
  const requestId = body?.requestId;

  if (typeof toUid !== 'string' || !/^[A-Za-z0-9_-]{1,128}$/.test(toUid) ||
      toUid === sender.uid || title.length < 1 || title.length > 100 ||
      message.length < 1 || message.length > 1000 || typeof sensitive !== 'boolean' ||
      typeof requestId !== 'string' || !REQUEST_ID_PATTERN.test(requestId)) {
    throw new HttpError(400, 'Enter a recipient, message, sensitivity, and request id.');
  }

  const recipient = await activeAccount(env, toUid, tools);
  if (!recipient) throw new HttpError(404, 'Recipient is not an active staff member or tutor.');

  const notice = {
    toUid,
    kind: 'direct_message',
    title,
    body: message,
    sensitive,
    fromUid: sender.uid,
    fromName: sender.name,
    createdAt: new Date(),
    readAt: null,
  };
  const created = await tools.createDocument(env, 'notices', requestId, notice);
  if (!created) throw new HttpError(409, 'This notification request was already submitted.');

  let tokens = [];
  try {
    tokens = await tools.query(env, `/notification_devices/${toUid}`, {
      from: [{ collectionId: 'tokens' }],
    });
  } catch (error) {
    // The in-app notice is durable even if token lookup is temporarily down.
    console.error('Notification device lookup failed', error.message);
    return Response.json({ id: requestId, inAppSaved: true, pushSent: 0 });
  }
  let sent = 0;
  for (const device of tokens) {
    if (typeof device.token !== 'string') continue;
    try {
      const result = await tools.sendPush(env, device.token, {
        id: requestId,
        title,
        body: message,
        sensitive,
        fromName: sender.name,
      });
      if (result.sent) sent++;
      if (result.invalid) {
        await tools.deleteDocument(
          env,
          `notification_devices/${toUid}/tokens/${device.id}`,
        );
      }
    } catch (error) {
      if (error instanceof HttpError && error.status < 500) throw error;
      // The in-app notice is already saved; an FCM outage must not lose it.
      console.error('Notification push delivery failed', error.message);
    }
  }

  return Response.json({ id: requestId, inAppSaved: true, pushSent: sent });
}
