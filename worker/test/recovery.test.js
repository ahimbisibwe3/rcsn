import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { cancelAccess, issueCodeForOther, runAccessCleanup } from '../src/recovery.js';
import { createOrChangeCode, registerDevice } from '../src/devices.js';

const env = { FIREBASE_PROJECT_ID: 'test-project', ACCESS_CODE_KEY: 'test-key' };
const now = () => Math.floor(Date.now() / 1000);

// An in-memory Firestore: a map of path -> plain object. `caller` is who the
// token belongs to.
function toolsFor(docs = {}, caller = 'principal-1') {
  const store = new Map(Object.entries(docs));
  const matches = (doc, filter) => {
    if (!filter) return true;
    const { field, op, value } = filter.fieldFilter;
    if (op === 'IN') {
      return value.arrayValue.values.map((v) => v.stringValue).includes(doc[field.fieldPath]);
    }
    return doc[field.fieldPath] === value.stringValue;
  };
  return {
    store,
    verifyIdTokenClaims: async () => ({ sub: caller, auth_time: now() }),
    read: async (_env, path) => store.get(path) ?? null,
    writeDocument: async (_env, path, data) => { store.set(path, data); },
    deleteDocument: async (_env, path) => { store.delete(path); },
    deleteDocuments: async (_env, paths) => { for (const p of paths) store.delete(p); },
    query: async (_env, _parent, q) => {
      const collection = q.from[0].collectionId;
      return [...store.entries()]
        .filter(([path, doc]) => path.startsWith(`${collection}/`) && matches(doc, q.where))
        .slice(0, q.limit ?? Infinity)
        .map(([path, doc]) => ({ id: path.split('/')[1], ...doc }));
    },
  };
}

const people = {
  'staff/principal-1': { status: 'active', role: 'principal' },
  'staff/deputy-1': { status: 'active', role: 'deputyPrincipal' },
  'staff/registrar-1': { status: 'active', role: 'registrar' },
  'staff/bursar-1': { status: 'active', role: 'bursar' },
  'staff/leading-1': { status: 'active', role: 'director', leading: true },
  'staff/director-2': { status: 'active', role: 'director', leading: false },
  'tutors/tutor-1': { status: 'active' },
  'tutors/tutor-pending': { status: 'pending' },
};

const post = (path, body) => new Request(`https://worker.example${path}`, {
  method: 'POST',
  headers: { Authorization: 'Bearer token', 'Content-Type': 'application/json' },
  body: JSON.stringify(body),
});
const issue = (tools, uid) => issueCodeForOther(post('/access-code/issue', { uid }), env, tools);
const cancel = (tools, uid) => cancelAccess(post('/access-code/cancel', { uid }), env, tools);
const failsWith = (promise, status) =>
  assert.rejects(promise, (e) => e.status === status);
const logs = (tools) =>
  [...tools.store.entries()].filter(([p]) => p.startsWith('access_code_log/')).map(([, d]) => d);

describe('POST /access-code/issue', () => {
  it('lets the Principal issue a code for staff and tutors', async () => {
    for (const uid of ['deputy-1', 'registrar-1', 'bursar-1', 'tutor-1']) {
      const tools = toolsFor(people);
      const { code } = await (await issue(tools, uid)).json();
      assert.match(code, /^[2-9A-HJ-NP-Z]{12}$/);
      assert.equal(tools.store.get(`access_codes/${uid}`).issuedBy, 'principal-1');
    }
  });

  it('lets the Deputy issue for staff and tutors', async () => {
    const tools = toolsFor(people, 'deputy-1');
    await issue(tools, 'registrar-1');
    await issue(tools, 'tutor-1');
  });

  it('never stores the code in the clear and leaves it unconfirmed', async () => {
    const tools = toolsFor(people);
    const { code } = await (await issue(tools, 'registrar-1')).json();
    const stored = tools.store.get('access_codes/registrar-1');
    assert.equal(stored.confirmed, false);
    assert.ok(!JSON.stringify([...tools.store.values()]).includes(code));
  });

  it('replaces the old code at once', async () => {
    const tools = toolsFor(people);
    const first = await (await issue(tools, 'registrar-1')).json();
    const hash = tools.store.get('access_codes/registrar-1').hash;
    const second = await (await issue(tools, 'registrar-1')).json();
    assert.notEqual(first.code, second.code);
    assert.notEqual(tools.store.get('access_codes/registrar-1').hash, hash);
  });

  it('records who issued for whom, and when', async () => {
    const tools = toolsFor(people);
    await issue(tools, 'registrar-1');
    await issue(tools, 'tutor-1');
    const entries = logs(tools);
    assert.equal(entries.length, 2);
    assert.deepEqual(
      entries.map((e) => [e.kind, e.byUid, e.forUid]),
      [['issued', 'principal-1', 'registrar-1'], ['issued', 'principal-1', 'tutor-1']],
    );
    assert.ok(entries.every((e) => e.at instanceof Date));
    assert.ok(!JSON.stringify(entries).match(/[2-9A-HJ-NP-Z]{12}/));
  });

  it('keeps the history of every issue, not just the latest', async () => {
    const tools = toolsFor(people);
    await issue(tools, 'registrar-1');
    await issue(tools, 'registrar-1');
    assert.equal(logs(tools).length, 2);
  });

  it('lets only the Leading Director issue for the Principal', async () => {
    await issue(toolsFor(people, 'leading-1'), 'principal-1');
    await failsWith(issue(toolsFor(people, 'deputy-1'), 'principal-1'), 403);
    await failsWith(issue(toolsFor(people, 'director-2'), 'principal-1'), 403);
  });

  it('lets the Leading Director issue for another Director, and nobody for the Leading Director', async () => {
    await issue(toolsFor(people, 'leading-1'), 'director-2');
    await failsWith(issue(toolsFor(people, 'principal-1'), 'director-2'), 403);
    await failsWith(issue(toolsFor(people, 'principal-1'), 'leading-1'), 403);
    await failsWith(issue(toolsFor(people, 'director-2'), 'leading-1'), 403);
  });

  it('refuses everyone else, tutors and yourself included', async () => {
    await failsWith(issue(toolsFor(people, 'registrar-1'), 'bursar-1'), 403);
    await failsWith(issue(toolsFor(people, 'tutor-1'), 'registrar-1'), 403);
    await failsWith(issue(toolsFor(people, 'principal-1'), 'principal-1'), 403);
    await failsWith(issue(toolsFor(people, 'leading-1'), 'leading-1'), 403);
    await failsWith(issue(toolsFor(people, 'leading-1'), 'tutor-1'), 403);
  });

  it('refuses a suspended or pending caller', async () => {
    const suspended = { ...people, 'staff/principal-1': { status: 'suspended', role: 'principal' } };
    await failsWith(issue(toolsFor(suspended), 'registrar-1'), 403);
  });

  it('only issues for active accounts', async () => {
    const docs = {
      ...people,
      'staff/gone-1': { status: 'terminated', role: 'registrar' },
      'staff/held-1': { status: 'suspended', role: 'bursar' },
    };
    await failsWith(issue(toolsFor(docs), 'gone-1'), 409);
    await failsWith(issue(toolsFor(docs), 'held-1'), 409);
    await failsWith(issue(toolsFor(docs), 'tutor-pending'), 409);
  });

  it('refuses unknown people and bad input', async () => {
    await failsWith(issue(toolsFor(people), 'nobody-1'), 404);
    await failsWith(issue(toolsFor(people), 'a/b'), 400);
    await failsWith(issue(toolsFor(people), 'x'), 400);
    await failsWith(issueCodeForOther(post('/x', {}), env, toolsFor(people)), 400);
    await failsWith(issueCodeForOther(post('/x', { uid: 5 }), env, toolsFor(people)), 400);
  });

  it('needs a token', async () => {
    const bare = new Request('https://worker.example/x', { method: 'POST', body: '{}' });
    await failsWith(issueCodeForOther(bare, env, toolsFor(people)), 401);
  });

  it('gives a code the person can use on a new phone while registration is closed', async () => {
    const docs = { ...people, 'system/registration': { open: false } };
    const issuer = toolsFor(docs);
    const { code } = await (await issue(issuer, 'registrar-1')).json();
    // The person, on a new phone, using the handed-over code.
    const person = toolsFor(docs, 'registrar-1');
    for (const [k, v] of issuer.store) person.store.set(k, v);
    const res = await registerDevice(
      post('/device/register', { deviceId: 'new-phone-device-1', platform: 'android', code }),
      env, person);
    const body = await res.json();
    assert.equal(body.registered, true);
    assert.notEqual(body.newCode, code); // the used code died; a new one is shown
  });

  it('lets the person replace a handed-over code they never confirmed, with no password check', async () => {
    const issuer = toolsFor(people);
    const { code } = await (await issue(issuer, 'registrar-1')).json();
    const person = toolsFor(people, 'registrar-1');
    for (const [k, v] of issuer.store) person.store.set(k, v);
    const own = new Request('https://worker.example/x', {
      method: 'POST',
      headers: { Authorization: 'Bearer token' },
    });
    const next = await (await createOrChangeCode(own, env, person)).json();
    assert.notEqual(next.code, code);
  });
});

describe('POST /access-code/cancel', () => {
  const withAccess = (extra = {}) => ({
    ...people,
    'staff/gone-1': { status: 'terminated', role: 'registrar' },
    'access_codes/gone-1': { hash: 'h', confirmed: true },
    'access_attempts/uid_gone-1': { failures: 3 },
    'staff_devices/gone-1_aaa': { uid: 'gone-1', deviceKey: 'aaa' },
    'staff_devices/gone-1_bbb': { uid: 'gone-1', deviceKey: 'bbb' },
    'staff_devices/tutor-1_ccc': { uid: 'tutor-1', deviceKey: 'ccc' },
    'access_codes/tutor-1': { hash: 'k', confirmed: true },
    ...extra,
  });

  it('removes the code, lockout and every device of a terminated account', async () => {
    const tools = toolsFor(withAccess());
    const body = await (await cancel(tools, 'gone-1')).json();
    assert.deepEqual(body, { cancelled: true, devices: 2 });
    for (const p of ['access_codes/gone-1', 'access_attempts/uid_gone-1',
      'staff_devices/gone-1_aaa', 'staff_devices/gone-1_bbb']) {
      assert.equal(tools.store.has(p), false, p);
    }
  });

  it('leaves everyone else untouched', async () => {
    const tools = toolsFor(withAccess());
    await cancel(tools, 'gone-1');
    assert.ok(tools.store.has('staff_devices/tutor-1_ccc'));
    assert.ok(tools.store.has('access_codes/tutor-1'));
  });

  it('works for a suspended tutor', async () => {
    const tools = toolsFor(withAccess({
      'tutors/tutor-2': { status: 'suspended' },
      'staff_devices/tutor-2_ddd': { uid: 'tutor-2', deviceKey: 'ddd' },
    }));
    const body = await (await cancel(tools, 'tutor-2')).json();
    assert.equal(body.devices, 1);
  });

  it('refuses an account that is still active', async () => {
    const tools = toolsFor(withAccess());
    await failsWith(cancel(tools, 'tutor-1'), 409);
    assert.ok(tools.store.has('staff_devices/tutor-1_ccc'));
    assert.ok(tools.store.has('access_codes/tutor-1'));
  });

  it('follows the same who-may rules as issuing', async () => {
    const docs = withAccess({ 'staff/gone-principal': { status: 'suspended', role: 'principal' } });
    await failsWith(cancel(toolsFor(docs, 'registrar-1'), 'gone-1'), 403);
    await failsWith(cancel(toolsFor(docs, 'tutor-1'), 'gone-1'), 403);
    await failsWith(cancel(toolsFor(docs, 'deputy-1'), 'gone-principal'), 403);
    await cancel(toolsFor(docs, 'leading-1'), 'gone-principal');
    await cancel(toolsFor(docs, 'deputy-1'), 'gone-1');
  });

  it('records the cancellation', async () => {
    const tools = toolsFor(withAccess());
    await cancel(tools, 'gone-1');
    const [entry] = logs(tools);
    assert.deepEqual(
      [entry.kind, entry.byUid, entry.forUid, entry.devices],
      ['cancelled', 'principal-1', 'gone-1', 2],
    );
  });

  it('can be repeated', async () => {
    const tools = toolsFor(withAccess());
    await cancel(tools, 'gone-1');
    const again = await (await cancel(tools, 'gone-1')).json();
    assert.equal(again.devices, 0);
  });

  it('refuses unknown people', async () => {
    await failsWith(cancel(toolsFor(withAccess()), 'nobody-1'), 404);
  });

  it('leaves a terminated account unable to use the device endpoints', async () => {
    const tools = toolsFor(withAccess(), 'gone-1');
    await assert.rejects(
      registerDevice(
        post('/device/register', { deviceId: 'old-phone-device-1', platform: 'android' }),
        env, tools),
      (e) => e.status === 403);
  });
});

describe('daily cleanup', () => {
  it('clears suspended and terminated accounts and nobody else', async () => {
    const tools = toolsFor({
      ...people,
      'staff/gone-1': { status: 'terminated', role: 'registrar' },
      'tutors/held-1': { status: 'suspended' },
      'access_codes/gone-1': { hash: 'h' },
      'access_codes/held-1': { hash: 'h' },
      'access_codes/tutor-1': { hash: 'h' },
      'access_attempts/uid_gone-1': { failures: 1 },
      'staff_devices/gone-1_a': { uid: 'gone-1' },
      'staff_devices/held-1_a': { uid: 'held-1' },
      'staff_devices/tutor-1_a': { uid: 'tutor-1' },
      'staff_devices/registrar-1_a': { uid: 'registrar-1' },
    });
    const result = await runAccessCleanup(env, tools);
    assert.equal(result.devices, 2);
    for (const p of ['access_codes/gone-1', 'access_codes/held-1', 'access_attempts/uid_gone-1',
      'staff_devices/gone-1_a', 'staff_devices/held-1_a']) {
      assert.equal(tools.store.has(p), false, p);
    }
    for (const p of ['access_codes/tutor-1', 'staff_devices/tutor-1_a', 'staff_devices/registrar-1_a']) {
      assert.ok(tools.store.has(p), p);
    }
  });

  it('does nothing, cheaply, when everyone is active', async () => {
    const tools = toolsFor({ ...people, 'staff_devices/tutor-1_a': { uid: 'tutor-1' } });
    let calls = 0;
    const counted = { ...tools, query: async (...a) => { calls++; return tools.query(...a); } };
    assert.deepEqual(await runAccessCleanup(env, counted), { accounts: 0, devices: 0 });
    assert.equal(calls, 2);
    assert.ok(tools.store.has('staff_devices/tutor-1_a'));
  });
});
