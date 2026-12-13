// A device and an account are either staff (tutors included) or student, from
// their first sign-up or sign-in, verified or not. Neither can then be used as
// the other until an admin resets the device.
//
//   POST /account/kind/check  {deviceId, kind}   before creating an account
//   POST /account/kind        {deviceId, kind}   signed in: record both
//   POST /account/kind/reset  {deviceCode}       Director, Principal, Deputy;
//                                                Registrar for students only
//
// Collections, written and read by this Worker (rules only look at
// account_kinds; apps cannot read or write either):
//   account_kinds/{uid}      kind
//   device_kinds/{deviceKey} kind, code (shown to the admin), uids

import { HttpError } from './common.js';
import { deviceIdFrom, jsonBody, keyedHash } from './device_common.js';

const KINDS = ['staff', 'student'];
const ANY_DEVICE = ['director', 'principal', 'deputyPrincipal'];

export const deviceCode = (deviceKey) => deviceKey.slice(0, 8).toUpperCase();

const blockedDevice = (kind, code) => new HttpError(403,
  `This device is registered for ${kind === 'staff' ? 'staff' : 'a student'}. ` +
  `To change it, give an administrator this device code: ${code}`);

const blockedAccount = (kind) => new HttpError(403,
  `This account is a ${kind} account and cannot be used here. ` +
  'Contact an administrator if this is a mistake.');

// What an account already is: its records decide first, then what was
// recorded at sign-up. Null for a new account.
export async function accountKind(env, tools, uid) {
  for (const path of [`staff/${uid}`, `tutors/${uid}`, `staff_applications/${uid}`]) {
    if (await tools.read(env, path)) return 'staff';
  }
  if (await tools.read(env, `student_links/${uid}`)) return 'student';
  if ((await tools.read(env, `student_claims/${uid}`))?.status === 'pending') return 'student';
  return (await tools.read(env, `account_kinds/${uid}`))?.kind ?? null;
}

const byDeviceKey = (deviceKey) => ({
  from: [{ collectionId: 'staff_devices' }],
  where: {
    fieldFilter: {
      field: { fieldPath: 'deviceKey' }, op: 'EQUAL', value: { stringValue: deviceKey },
    },
  },
  limit: 50,
});

// What the device already is. A remembered staff device counts as staff.
async function deviceRecord(env, tools, deviceKey) {
  const record = await tools.read(env, `device_kinds/${deviceKey}`);
  if (record) return record;
  const staff = await tools.query(env, '', byDeviceKey(deviceKey));
  return staff.length ? { kind: 'staff', uids: [] } : null;
}

async function readKind(request, env) {
  const body = await jsonBody(request);
  if (!KINDS.includes(body.kind)) throw new HttpError(400, 'Invalid request.');
  const deviceKey = await keyedHash(env, 'device', deviceIdFrom(body));
  return { kind: body.kind, deviceKey };
}

async function signedInUid(request, env, tools) {
  const header = request.headers.get('Authorization') || '';
  if (!header.startsWith('Bearer ')) throw new HttpError(401, 'Sign in to continue.');
  return (await tools.verifyIdTokenClaims(header.slice(7), env.FIREBASE_PROJECT_ID)).sub;
}

export async function checkKind(request, env, tools) {
  const { kind, deviceKey } = await readKind(request, env);
  const device = await deviceRecord(env, tools, deviceKey);
  if (device && device.kind !== kind) throw blockedDevice(device.kind, deviceCode(deviceKey));
  return Response.json({ allowed: true });
}

export async function recordKind(request, env, tools) {
  const uid = await signedInUid(request, env, tools);
  const { kind, deviceKey } = await readKind(request, env);
  const device = await deviceRecord(env, tools, deviceKey);
  if (device && device.kind !== kind) throw blockedDevice(device.kind, deviceCode(deviceKey));
  const account = await accountKind(env, tools, uid);
  if (account && account !== kind) throw blockedAccount(account);

  await tools.writeDocument(env, `account_kinds/${uid}`, { kind, setAt: new Date() });
  const uids = [...new Set([...(device?.uids ?? []), uid])].slice(-50);
  await tools.writeDocument(env, `device_kinds/${deviceKey}`, {
    kind, code: deviceCode(deviceKey), uids, setAt: new Date(),
  });
  return Response.json({ kind });
}

// Clears the device, and the type of the accounts used on it that hold no
// real record: a waiting application or tutor registration made by mistake is
// removed. Approved staff, tutors and linked students keep their type.
export async function resetDevice(request, env, tools) {
  const uid = await signedInUid(request, env, tools);
  const admin = await tools.read(env, `staff/${uid}`);
  if (admin?.status !== 'active' || ![...ANY_DEVICE, 'registrar'].includes(admin.role)) {
    throw new HttpError(403, 'You cannot reset devices.');
  }
  const body = await jsonBody(request);
  const code = String(body.deviceCode ?? '').replace(/\s/g, '').toUpperCase();
  if (!/^[0-9A-F]{8}$/.test(code)) throw new HttpError(400, 'Enter the 8 character device code.');

  const rows = await tools.query(env, '', {
    from: [{ collectionId: 'device_kinds' }],
    where: { fieldFilter: { field: { fieldPath: 'code' }, op: 'EQUAL', value: { stringValue: code } } },
    limit: 2,
  });
  if (rows.length !== 1) throw new HttpError(404, 'No registered device has that code.');
  const [device] = rows;
  if (admin.role === 'registrar' && device.kind !== 'student') {
    throw new HttpError(403, 'The Registrar can reset student devices only.');
  }

  for (const used of device.uids ?? []) {
    const staff = await tools.read(env, `staff/${used}`);
    const tutor = await tools.read(env, `tutors/${used}`);
    const link = await tools.read(env, `student_links/${used}`);
    if (staff || link || (tutor && tutor.status !== 'pending')) continue;
    if (tutor) await tools.deleteDocument(env, `tutors/${used}`);
    await tools.deleteDocument(env, `staff_applications/${used}`);
    await tools.deleteDocument(env, `account_kinds/${used}`);
  }
  if (device.kind === 'staff') {
    for (const row of await tools.query(env, '', byDeviceKey(device.id))) {
      await tools.deleteDocument(env, `staff_devices/${row.id}`);
    }
  }
  await tools.deleteDocument(env, `device_kinds/${device.id}`);
  console.log(`device ${code} (${device.kind}) reset by ${uid}`);
  return Response.json({ reset: true });
}
