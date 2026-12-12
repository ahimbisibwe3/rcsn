import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import {
  accessCodeStatus,
  cleanCode,
  confirmCode,
  createOrChangeCode,
  deviceStatus,
  listDevices,
  newCode,
  registerDevice,
  removeDevice,
} from '../src/devices.js';

const env = { FIREBASE_PROJECT_ID: 'test-project', ACCESS_CODE_KEY: 'test-key' };
const DEVICE = 'android-device-id-0001';
const now = () => Math.floor(Date.now() / 1000);

// An in-memory Firestore: a map of path -> plain object.
function toolsFor({ docs = {}, claims = {} } = {}) {
  const store = new Map(Object.entries(docs));
  return {
    store,
    verifyIdTokenClaims: async () => ({ sub: 'uid-1', auth_time: now(), ...claims }),
    read: async (_env, path) => store.get(path) ?? null,
    writeDocument: async (_env, path, data) => { store.set(path, data); },
    deleteDocument: async (_env, path) => { store.delete(path); },
    query: async (_env, _parent, q) => {
      const collection = q.from[0].collectionId;
      const { field, value } = q.where.fieldFilter;
      return [...store.entries()]
        .filter(([path, doc]) =>
          path.startsWith(`${collection}/`) && doc[field.fieldPath] === value.stringValue)
        .map(([path, doc]) => ({ id: path.split('/')[1], ...doc }));
    },
  };
}

const staff = { 'staff/uid-1': { status: 'active', role: 'registrar' } };
const closed = { 'system/registration': { open: false } };

const post = (body, path = '/x') => new Request(`https://worker.example${path}`, {
  method: 'POST',
  headers: { Authorization: 'Bearer token', 'Content-Type': 'application/json' },
  body: JSON.stringify(body),
});
const get = (headers = {}) => new Request('https://worker.example/x', {
  headers: { Authorization: 'Bearer token', ...headers },
});

const register = (tools, body = {}) => registerDevice(
  post({ deviceId: DEVICE, platform: 'android', name: 'Phone', ...body }), env, tools);

async function failsWith(promise, status) {
  await assert.rejects(promise, (e) => e.status === status);
}

describe('access codes', () => {
  it('are 12 characters without look-alikes', () => {
    for (let i = 0; i < 200; i++) assert.match(newCode(), /^[2-9A-HJ-NP-Z]{12}$/);
  });

  it('accept spaces, dashes and lower case when typed', () => {
    assert.equal(cleanCode(' abcd-efgh jklm '), 'ABCDEFGHJKLM');
  });
});

describe('POST /device/status', () => {
  it('says unknown devices are not recognised', async () => {
    const res = await deviceStatus(post({ deviceId: DEVICE }), env, toolsFor());
    assert.deepEqual(await res.json(), { recognised: false });
  });

  it('recognises a registered device without sign-in', async () => {
    const tools = toolsFor({ docs: staff });
    await register(tools);
    const res = await deviceStatus(post({ deviceId: DEVICE }), env, tools);
    assert.deepEqual(await res.json(), { recognised: true });
    const other = await deviceStatus(post({ deviceId: 'some-other-device' }), env, tools);
    assert.deepEqual(await other.json(), { recognised: false });
  });

  it('rejects a missing or malformed device id', async () => {
    await failsWith(deviceStatus(post({}), env, toolsFor()), 400);
    await failsWith(deviceStatus(post({ deviceId: 'x y' }), env, toolsFor()), 400);
  });

  it('stores only a keyed hash of the device id', async () => {
    const tools = toolsFor({ docs: staff });
    await register(tools);
    const [path, doc] = [...tools.store.entries()].find(([p]) => p.startsWith('staff_devices/'));
    assert.ok(!path.includes(DEVICE));
    assert.ok(!JSON.stringify(doc).includes(DEVICE));
  });
});

describe('POST /device/register', () => {
  it('needs a signed-in, active account', async () => {
    await failsWith(register(toolsFor()), 403);
    await failsWith(register(toolsFor({ docs: { 'staff/uid-1': { status: 'suspended' } } })), 403);
    const noToken = new Request('https://worker.example/x', { method: 'POST', body: '{}' });
    await failsWith(registerDevice(noToken, env, toolsFor({ docs: staff })), 401);
  });

  it('remembers the device with no code while registration is open', async () => {
    const tools = toolsFor({ docs: staff });
    const body = await (await register(tools)).json();
    assert.equal(body.registered, true);
    assert.equal(body.newCode, undefined);
    assert.equal([...tools.store.keys()].filter((p) => p.startsWith('staff_devices/')).length, 1);
  });

  it('works for tutors too', async () => {
    const tools = toolsFor({ docs: { 'tutors/uid-1': { status: 'active' } } });
    assert.equal((await (await register(tools)).json()).registered, true);
  });

  it('refuses a pending tutor', async () => {
    const tools = toolsFor({ docs: { 'tutors/uid-1': { status: 'pending' } } });
    await failsWith(register(tools), 403);
  });

  it('needs the code when closed, then kills it and issues a new one', async () => {
    const tools = toolsFor({ docs: { ...staff, ...closed } });
    // First code, issued while signed in on a recognised device.
    const first = (await (await createOrChangeCode(post({}), env, tools)).json()).code;

    const res = await register(tools, { code: first.toLowerCase() });
    const body = await res.json();
    assert.equal(body.registered, true);
    assert.match(body.newCode, /^[2-9A-HJ-NP-Z]{12}$/);
    assert.notEqual(body.newCode, first);

    // The used code is dead: a second device cannot use it.
    await failsWith(
      registerDevice(post({ deviceId: 'second-device-0002', platform: 'android', code: first }),
        env, tools), 403);
    // The new one works.
    const again = await registerDevice(
      post({ deviceId: 'second-device-0002', platform: 'android', code: body.newCode }),
      env, tools);
    assert.equal((await again.json()).registered, true);
  });

  it('refuses a wrong or missing code when closed', async () => {
    const tools = toolsFor({ docs: { ...staff, ...closed } });
    await createOrChangeCode(post({}), env, tools);
    await failsWith(register(tools, { code: 'AAAAAAAAAAAA' }), 403);
    await failsWith(register(tools), 403);
    assert.equal([...tools.store.keys()].some((p) => p.startsWith('staff_devices/')), false);
  });

  it('refuses when closed and the person has no code at all', async () => {
    await failsWith(register(toolsFor({ docs: { ...staff, ...closed } }), { code: 'AAAAAAAAAAAA' }), 403);
  });

  it('does not ask a known device for a code again', async () => {
    const tools = toolsFor({ docs: staff });
    await register(tools);
    tools.store.set('system/registration', { open: false });
    const body = await (await register(tools)).json();
    assert.equal(body.registered, true);
    assert.equal(body.newCode, undefined);
  });

  it('locks for 15 minutes after 5 wrong codes, even for the right code', async () => {
    const tools = toolsFor({ docs: { ...staff, ...closed } });
    const code = (await (await createOrChangeCode(post({}), env, tools)).json()).code;
    for (let i = 0; i < 5; i++) await failsWith(register(tools, { code: 'AAAAAAAAAAAA' }), 403);
    await failsWith(register(tools, { code }), 429);
    // Another device of the same account is locked too (per account).
    await failsWith(
      registerDevice(post({ deviceId: 'second-device-0002', platform: 'android', code }), env, tools),
      429);
  });

  it('locks the device for every account', async () => {
    const tools = toolsFor({ docs: { ...staff, ...closed } });
    for (let i = 0; i < 5; i++) await failsWith(register(tools, { code: 'AAAAAAAAAAAA' }), 403);
    tools.verifyIdTokenClaims = async () => ({ sub: 'uid-2', auth_time: now() });
    tools.store.set('staff/uid-2', { status: 'active', role: 'bursar' });
    await failsWith(register(tools, { code: 'BBBBBBBBBBBB' }), 429);
  });

  it('allows a try again once the lock has passed', async () => {
    const tools = toolsFor({ docs: { ...staff, ...closed } });
    const code = (await (await createOrChangeCode(post({}), env, tools)).json()).code;
    for (let i = 0; i < 5; i++) await failsWith(register(tools, { code: 'AAAAAAAAAAAA' }), 403);
    for (const [path, doc] of tools.store) {
      if (path.startsWith('access_attempts/')) {
        tools.store.set(path, { ...doc, lockedUntil: new Date(Date.now() - 1000).toISOString() });
      }
    }
    assert.equal((await (await register(tools, { code })).json()).registered, true);
  });

  it('a right code clears earlier wrong attempts', async () => {
    const tools = toolsFor({ docs: { ...staff, ...closed } });
    const code = (await (await createOrChangeCode(post({}), env, tools)).json()).code;
    await failsWith(register(tools, { code: 'AAAAAAAAAAAA' }), 403);
    await register(tools, { code });
    assert.equal([...tools.store.keys()].some((p) => p.startsWith('access_attempts/')), false);
  });

  it('refuses a bad platform', async () => {
    await failsWith(register(toolsFor({ docs: staff }), { platform: 'toaster' }), 400);
  });
});

describe('access code endpoints', () => {
  it('create the first code without a recent password check', async () => {
    const tools = toolsFor({ docs: staff, claims: { auth_time: now() - 86400 } });
    const { code } = await (await createOrChangeCode(post({}), env, tools)).json();
    assert.match(code, /^[2-9A-HJ-NP-Z]{12}$/);
  });

  it('never store the code in the clear', async () => {
    const tools = toolsFor({ docs: staff });
    const { code } = await (await createOrChangeCode(post({}), env, tools)).json();
    assert.ok(!JSON.stringify(tools.store.get('access_codes/uid-1')).includes(code));
  });

  it('replace an unconfirmed code without a password check', async () => {
    const tools = toolsFor({ docs: staff });
    await createOrChangeCode(post({}), env, tools);
    tools.verifyIdTokenClaims = async () => ({ sub: 'uid-1', auth_time: now() - 86400 });
    assert.ok((await (await createOrChangeCode(post({}), env, tools)).json()).code);
  });

  it('change a confirmed code only after a recent password entry', async () => {
    const tools = toolsFor({ docs: staff });
    await createOrChangeCode(post({}), env, tools);
    await confirmCode(post({}), env, tools);
    tools.verifyIdTokenClaims = async () => ({ sub: 'uid-1', auth_time: now() - 3600 });
    await failsWith(createOrChangeCode(post({}), env, tools), 403);
    tools.verifyIdTokenClaims = async () => ({ sub: 'uid-1', auth_time: now() - 30 });
    assert.ok((await (await createOrChangeCode(post({}), env, tools)).json()).code);
  });

  it('a changed code replaces the old one', async () => {
    const tools = toolsFor({ docs: { ...staff, ...closed } });
    const old = (await (await createOrChangeCode(post({}), env, tools)).json()).code;
    await confirmCode(post({}), env, tools);
    await createOrChangeCode(post({}), env, tools);
    await failsWith(register(tools, { code: old }), 403);
  });

  it('report whether a code exists and was confirmed', async () => {
    const tools = toolsFor({ docs: staff });
    const status = async () => (await accessCodeStatus(get(), env, tools)).json();
    assert.deepEqual(await status(), { exists: false, confirmed: false });
    await createOrChangeCode(post({}), env, tools);
    assert.deepEqual(await status(), { exists: true, confirmed: false });
    await confirmCode(post({}), env, tools);
    assert.deepEqual(await status(), { exists: true, confirmed: true });
  });

  it('a new code after use needs confirming again', async () => {
    const tools = toolsFor({ docs: { ...staff, ...closed } });
    const code = (await (await createOrChangeCode(post({}), env, tools)).json()).code;
    await confirmCode(post({}), env, tools);
    await register(tools, { code });
    assert.equal(tools.store.get('access_codes/uid-1').confirmed, false);
  });

  it('cannot confirm a code that does not exist', async () => {
    await failsWith(confirmCode(post({}), env, toolsFor({ docs: staff })), 404);
  });
});

describe('device list and removal', () => {
  it('lists only the caller\'s devices and marks the current one', async () => {
    const tools = toolsFor({ docs: { ...staff, 'staff/uid-2': { status: 'active', role: 'bursar' } } });
    await register(tools);
    await registerDevice(post({ deviceId: 'second-device-0002', platform: 'windows', name: 'Office PC' }),
      env, tools);
    tools.verifyIdTokenClaims = async () => ({ sub: 'uid-2', auth_time: now() });
    await registerDevice(post({ deviceId: 'third-device-00003', platform: 'android' }), env, tools);

    tools.verifyIdTokenClaims = async () => ({ sub: 'uid-1', auth_time: now() });
    const { devices } = await (await listDevices(get({ 'X-Device-Id': DEVICE }), env, tools)).json();
    assert.equal(devices.length, 2);
    assert.deepEqual(devices.filter((d) => d.current).map((d) => d.name), ['Phone']);
    assert.ok(devices.every((d) => !('deviceKey' in d) && !('uid' in d)));
  });

  it('removes an own device and nobody else\'s', async () => {
    const tools = toolsFor({ docs: { ...staff, 'staff/uid-2': { status: 'active', role: 'bursar' } } });
    await register(tools);
    const id = [...tools.store.keys()].find((p) => p.startsWith('staff_devices/')).split('/')[1];

    tools.verifyIdTokenClaims = async () => ({ sub: 'uid-2', auth_time: now() });
    await failsWith(removeDevice(get(), env, tools, id), 404);
    assert.ok(tools.store.has(`staff_devices/${id}`));

    tools.verifyIdTokenClaims = async () => ({ sub: 'uid-1', auth_time: now() });
    const res = await removeDevice(get(), env, tools, id);
    assert.equal(res.status, 204);
    assert.equal(tools.store.has(`staff_devices/${id}`), false);
    const status = await deviceStatus(post({ deviceId: DEVICE }), env, tools);
    assert.deepEqual(await status.json(), { recognised: false });
  });
});

describe('configuration', () => {
  it('fails safely without ACCESS_CODE_KEY', async () => {
    const original = console.error;
    console.error = () => {};
    try {
      await failsWith(
        deviceStatus(post({ deviceId: DEVICE }), { FIREBASE_PROJECT_ID: 'p' }, toolsFor()), 503);
    } finally {
      console.error = original;
    }
  });
});
