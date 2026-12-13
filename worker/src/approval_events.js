import { HttpError } from './common.js';

const REQUEST_BODY_LIMIT = 1000;
const ID_PATTERN = /^[A-Za-z0-9_-]{1,128}$/;
const SENIORS = new Set(['principal', 'registrar', 'bursar']);

// Who is told when something waits for, or has had, a decision. The Worker
// reads the record itself, so a caller cannot announce something that has not
// happened. Push text is hidden (sensitive); the in-app notice carries it.

async function jsonBody(request) {
  const text = await request.text();
  if (text.length > REQUEST_BODY_LIMIT) throw new HttpError(413, 'Request is too large.');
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

function stamp(value) {
  if (!value) return '';
  const time = new Date(value);
  return Number.isNaN(time.getTime())
    ? ''
    : `_${time.toISOString().replace(/[^0-9]/g, '')}`;
}

async function pushTo(env, tools, uid, notice) {
  let devices = [];
  try {
    devices = await tools.query(env, `/notification_devices/${uid}`, {
      from: [{ collectionId: 'tokens' }],
    });
  } catch (error) {
    // A saved in-app notice is durable even if the token lookup is down.
    console.error('Approval device lookup failed', error.message);
    return 0;
  }
  let sent = 0;
  for (const device of devices) {
    if (typeof device.token !== 'string') continue;
    try {
      const result = await tools.sendPush(env, device.token, notice);
      if (result.sent) sent++;
      if (result.invalid) {
        await tools.deleteDocument(
          env,
          `notification_devices/${uid}/tokens/${device.id}`,
        );
      }
    } catch (error) {
      if (error instanceof HttpError && error.status < 500) throw error;
      console.error('Approval push delivery failed', error.message);
    }
  }
  return sent;
}

/** One notice (kept) and one push per recipient; a repeat call changes nothing. */
export async function tell(env, tools, recipients, make) {
  let notified = 0;
  let pushSent = 0;
  for (const person of recipients) {
    const notice = make(person);
    const created = await tools.createDocument(env, 'notices', notice.id, {
      toUid: person.id,
      kind: notice.kind,
      title: notice.title,
      body: notice.body,
      sensitive: true,
      fromUid: notice.fromUid,
      fromName: notice.fromName,
      createdAt: new Date(),
      readAt: null,
      ref: notice.ref,
    });
    if (!created) continue; // already announced
    notified++;
    pushSent += await pushTo(env, tools, person.id, {
      id: notice.id,
      title: notice.title,
      body: notice.body,
      sensitive: true,
      fromName: notice.fromName,
    });
  }
  return { notified, pushSent };
}

export async function activeWith(env, tools, roles) {
  const accounts = await tools.query(env, '', { from: [{ collectionId: 'staff' }] });
  return accounts.filter((a) => a.status === 'active' && roles.includes(a.role));
}

/**
 * - request_submitted: an assistant or the Deputy sent a request; the senior
 *   (Principal, Registrar or Bursar) gets a notice and a push.
 * - request_decided: the senior decided; only a push goes to the requester
 *   (the app already leaves the notice, so a second one would double it).
 * - application_waiting: an applicant confirmed their email; the Principal and
 *   the Deputy get a notice and a push.
 */
export async function approvalEvent(request, env, tools) {
  const uid = await tools.verifyIdToken(bearerToken(request), env.FIREBASE_PROJECT_ID);
  const body = await jsonBody(request);
  const event = body?.event;
  const id = body?.id;
  if (typeof id !== 'string' || !ID_PATTERN.test(id)) {
    throw new HttpError(400, 'Unknown event.');
  }

  if (event === 'application_waiting') {
    // The applicant is not staff yet: the record's id is their own uid.
    if (id !== uid) throw new HttpError(403, 'That is not your application.');
    const application = await tools.read(env, `staff_applications/${id}`);
    if (!application || application.status !== 'pending' || application.verified !== true) {
      throw new HttpError(409, 'That has not happened, so nobody was told.');
    }
    const occurrence = stamp(application.decidedAt);
    const name = application.name || 'Someone';
    const result = await tell(
      env,
      tools,
      await activeWith(env, tools, ['principal', 'deputyPrincipal']),
      (person) => ({
        id: `apr_app_${id}${occurrence}_${person.id}`,
        kind: 'staff_application',
        title: 'New staff application',
        body: `${name} applied as ${application.position || 'staff'}. ` +
          'Open Approvals, New staff, to review.',
        fromUid: id,
        fromName: name,
        ref: { type: 'staff_application', id },
      }),
    );
    return Response.json(result);
  }

  const caller = await tools.read(env, `staff/${uid}`);
  if (!caller || caller.status !== 'active') {
    throw new HttpError(403, 'Only active staff can send this.');
  }
  const action = await tools.read(env, `pending_actions/${id}`);

  if (event === 'request_submitted') {
    if (!action || action.status !== 'pending' || action.requestedBy !== uid ||
        !SENIORS.has(action.senior)) {
      throw new HttpError(409, 'That has not happened, so nobody was told.');
    }
    const name = caller.name || action.requestedByName || 'Staff member';
    const result = await tell(
      env,
      tools,
      (await activeWith(env, tools, [action.senior])).filter((a) => a.id !== uid),
      (person) => ({
        id: `apr_req_${id}_${person.id}`,
        kind: 'approval_request',
        title: 'Approval needed',
        body: `${name}: ${action.summary || 'A request is waiting.'}`,
        fromUid: uid,
        fromName: name,
        ref: { type: 'pending_action', id },
      }),
    );
    return Response.json(result);
  }

  if (event === 'request_decided') {
    const decided = action && (action.status === 'approved' || action.status === 'rejected');
    if (!decided || action.decidedBy !== uid || typeof action.requestedBy !== 'string') {
      throw new HttpError(409, 'That has not happened, so nobody was told.');
    }
    // Once per decision: a marker only the Worker can write.
    const marked = await tools.createDocument(
      env, 'notification_marks', `apr_dec_${id}_${action.status}`, { at: new Date() });
    if (!marked) return Response.json({ notified: 0, pushSent: 0 });
    const title = `Request ${action.status}`;
    const pushSent = await pushTo(env, tools, action.requestedBy, {
      id: `apr_dec_${id}`,
      title,
      body: action.summary || title,
      sensitive: true,
      fromName: caller.name || 'Staff member',
    });
    return Response.json({ notified: 0, pushSent });
  }

  throw new HttpError(400, 'Unknown event.');
}
