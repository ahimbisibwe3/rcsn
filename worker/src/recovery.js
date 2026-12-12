// Recovery of access codes (DEVICE_ACCESS_PLAN.md, phase 4): a senior issues a
// code for someone who lost their phone or code, an account that is suspended
// or terminated loses its code and devices, and every issue is recorded.
//
// Who may issue or cancel for whom:
//   staff (Deputy, Registrar, Bursar and the rest) and tutors: Principal or Deputy
//   the Principal: the Leading Director
//   other Directors: the Leading Director (the plan is silent; the Leading
//     Director already manages them)
//   the Leading Director: nobody here (whoever manages the Firebase project)
//
// Written by this Worker only, so the default-deny rule blocks apps:
//   access_code_log/{id}   who issued or cancelled, for whom, and when
// The log is never edited and never read back by apps.

import { HttpError } from './common.js';
import { issueCode, signedInAccount } from './devices.js';

// The daily cron (wrangler.toml, third entry) that runs the cleanup; index.js
// uses it to tell the daily runs apart.
export const ACCESS_CLEANUP_CRON = '20 3 * * *';

const MAX_BODY_BYTES = 500;
// Firebase uids are 28 characters; allow some slack but never a path.
const UID_PATTERN = /^[A-Za-z0-9_-]{6,128}$/;
const DEVICE_ROWS = 1000;
const SENIOR_ROLES = new Set(['principal', 'deputyPrincipal']);

async function targetFrom(request) {
  const text = await request.text();
  if (text.length > MAX_BODY_BYTES) throw new HttpError(413, 'Request is too large.');
  let uid;
  try {
    uid = JSON.parse(text)?.uid;
  } catch {
    throw new HttpError(400, 'Invalid request.');
  }
  if (typeof uid !== 'string' || !UID_PATTERN.test(uid)) {
    throw new HttpError(400, 'Invalid request.');
  }
  return uid;
}

// The person's record, active or not: staff first, then tutors.
async function findAccount(env, uid, tools) {
  const staff = await tools.read(env, `staff/${uid}`);
  if (staff) {
    return {
      uid,
      type: 'staff',
      role: staff.role,
      leading: staff.leading === true,
      status: staff.status,
    };
  }
  const tutor = await tools.read(env, `tutors/${uid}`);
  if (tutor) return { uid, type: 'tutor', role: 'tutor', leading: false, status: tutor.status };
  return null;
}

// Throws unless `caller` may issue or cancel for `target`.
function assertSeniorOver(caller, target) {
  const denied = new HttpError(403, 'You cannot manage this person\'s access code.');
  if (caller.type !== 'staff') throw denied;
  if (caller.uid === target.uid) throw denied;
  const callerIsLeading = caller.role === 'director' && caller.leading === true;
  if (target.type === 'staff' && target.role === 'director') {
    // The Leading Director is covered by nobody here; other Directors by them.
    if (target.leading || !callerIsLeading) throw denied;
    return;
  }
  if (target.type === 'staff' && target.role === 'principal') {
    if (!callerIsLeading) throw denied;
    return;
  }
  if (!SENIOR_ROLES.has(caller.role)) throw denied;
}

async function senior(request, env, tools) {
  const caller = await signedInAccount(request, env, tools);
  // signedInAccount does not carry "leading", so read it for Directors.
  const record = caller.type === 'staff' ? await tools.read(env, `staff/${caller.uid}`) : null;
  return { ...caller, leading: record?.leading === true };
}

const randomId = () => crypto.randomUUID().replace(/-/g, '');

async function record(env, tools, entry) {
  await tools.writeDocument(env, `access_code_log/${randomId()}`, {
    ...entry,
    at: new Date(),
  });
}

// Deletes the person's code, lockout counter and every remembered device.
// Returns how many devices went. Safe to repeat.
export async function removeAccess(env, tools, uid) {
  const rows = await tools.query(env, '', {
    from: [{ collectionId: 'staff_devices' }],
    where: {
      fieldFilter: {
        field: { fieldPath: 'uid' },
        op: 'EQUAL',
        value: { stringValue: uid },
      },
    },
    limit: 100,
  });
  for (const row of rows) await tools.deleteDocument(env, `staff_devices/${row.id}`);
  await tools.deleteDocument(env, `access_codes/${uid}`);
  await tools.deleteDocument(env, `access_attempts/uid_${uid}`);
  return rows.length;
}

// POST /access-code/issue (signed in, senior): a new code for someone else,
// shown once to the issuer to hand over. The person's old code stops working
// at once. They are asked to save the new one at their next sign-in, and
// using it on a new phone replaces it again.
export async function issueCodeForOther(request, env, tools) {
  const caller = await senior(request, env, tools);
  const uid = await targetFrom(request);
  const target = await findAccount(env, uid, tools);
  if (!target) throw new HttpError(404, 'Person not found.');
  assertSeniorOver(caller, target);
  // A code is a secret handed over in person, so it cannot wait in the
  // Approvals queue: with Auto-verify off, only the Principal issues it.
  if (caller.role === 'deputyPrincipal') {
    const switches = await tools.read(env, 'settings/autoVerify');
    if (switches?.principal === false) {
      throw new HttpError(403, 'Ask the Principal to issue this code.');
    }
  }
  if (target.status !== 'active') {
    throw new HttpError(409, 'Only active accounts can have an access code.');
  }
  const code = await issueCode(env, tools, uid, caller.uid);
  await record(env, tools, { kind: 'issued', forUid: uid, byUid: caller.uid });
  return Response.json({ code });
}

// POST /access-code/cancel (signed in, senior): removes the code and devices
// of an account that is suspended or terminated. An active account is
// refused, so this cannot be used to lock out a working person.
export async function cancelAccess(request, env, tools) {
  const caller = await senior(request, env, tools);
  const uid = await targetFrom(request);
  const target = await findAccount(env, uid, tools);
  if (!target) throw new HttpError(404, 'Person not found.');
  assertSeniorOver(caller, target);
  if (target.status === 'active') {
    throw new HttpError(409, 'This account is still active.');
  }
  const devices = await removeAccess(env, tools, uid);
  await record(env, tools, { kind: 'cancelled', forUid: uid, byUid: caller.uid, devices });
  return Response.json({ cancelled: true, devices });
}

// Daily backstop for cancelAccess, in case the app could not reach the Worker
// when someone was suspended or terminated: clears the codes and devices of
// every suspended or terminated staff member and tutor. A handful of
// subrequests however many accounts there are.
export async function runAccessCleanup(env, tools) {
  const inactive = new Set();
  for (const collectionId of ['staff', 'tutors']) {
    const rows = await tools.query(env, '', {
      from: [{ collectionId }],
      where: {
        fieldFilter: {
          field: { fieldPath: 'status' },
          op: 'IN',
          value: {
            arrayValue: { values: [{ stringValue: 'suspended' }, { stringValue: 'terminated' }] },
          },
        },
      },
      limit: 1000,
    });
    for (const row of rows) inactive.add(row.id);
  }
  if (inactive.size === 0) return { accounts: 0, devices: 0 };

  const devices = await tools.query(env, '', {
    from: [{ collectionId: 'staff_devices' }],
    limit: DEVICE_ROWS,
  });
  const paths = devices
    .filter((d) => inactive.has(d.uid))
    .map((d) => `staff_devices/${d.id}`);
  for (const uid of inactive) {
    paths.push(`access_codes/${uid}`, `access_attempts/uid_${uid}`);
  }
  await tools.deleteDocuments(env, paths);
  return { accounts: inactive.size, devices: paths.filter((p) => p.startsWith('staff_devices/')).length };
}
