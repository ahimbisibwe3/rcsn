import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { checkKind, deviceCode, recordKind, resetDevice } from '../src/account_kind.js';
import { claimAccept, claimCheck, studentKey, studentStatus, unlink } from '../src/student_account.js';
import { relink, resetPin } from '../src/student_recovery.js';
import { keyedHash } from '../src/device_common.js';

const env = {
  FIREBASE_PROJECT_ID: 'test-project',
  STUDENT_PIN_KEY: 'test-pin-key',
  ACCESS_CODE_KEY: 'test-access-key',
};
const now = () => Math.floor(Date.now() / 1000);
const NUMBER = 'ADM-JULY26-DNE-024';
const NEXT = 'ADM-JAN27-DNE-003';
const KEY = studentKey(NUMBER);
const DEVICE = 'device-0001';
const code = async () => deviceCode(await keyedHash(env, 'device', DEVICE));

const baseDocs = () => ({
  'students/s1': { name: 'Mary Anne Banda', studentNumber: NUMBER, setNumber: 6 },
  [`student_bio/${KEY}`]: { dateOfBirth: '2001-05-14' },
  'student_fees/f1': { studentNumber: NUMBER, paymentNumber: 'PAY1' },
  'fee_guardians/PAY1': { names: ['John Banda'] },
  'staff/reg': { status: 'active', role: 'registrar' },
  'staff/boss': { status: 'active', role: 'principal' },
  'staff/burs': { status: 'active', role: 'bursar' },
});

// An in-memory Firestore plus the Worker's tools. `who` is the signed-in uid.
function world(docs = baseDocs()) {
  const store = new Map(Object.entries(docs));
  const claims = {};
  const state = { who: 'uid-1', claims: { email_verified: true } };
  const tools = {
    store,
    claims,
    verifyIdTokenClaims: async () => ({ sub: state.who, auth_time: now(), ...state.claims }),
    read: async (_e, path) => store.get(path) ?? null,
    writeDocument: async (_e, path, data) => { store.set(path, data); },
    deleteDocument: async (_e, path) => { store.delete(path); },
    createDocument: async (_e, collection, id, data) => {
      const path = `${collection}/${id}`;
      if (store.has(path)) return false;
      store.set(path, data);
      return true;
    },
    increment: async (_e, path, field, by) => {
      const next = (Number(store.get(path)?.[field]) || 0) + by;
      store.set(path, { [field]: next });
      return next;
    },
    setPinClaim: async (_e, uid, until) => { claims[uid] = until; },
    query: async (_e, _parent, q) => {
      const collection = q.from[0].collectionId;
      const { field, value } = q.where.fieldFilter;
      return [...store.entries()]
        .filter(([path, doc]) =>
          path.startsWith(`${collection}/`) && doc[field.fieldPath] === value.stringValue)
        .map(([path, doc]) => ({ id: path.split('/')[1], ...doc }))
        .slice(0, q.limit ?? Infinity);
    },
  };
  return { tools, state, store };
}

const post = (body) => new Request('https://worker.example/x', {
  method: 'POST',
  headers: { Authorization: 'Bearer token', 'Content-Type': 'application/json' },
  body: JSON.stringify(body),
});
const fails = (promise, status) => assert.rejects(promise, (e) => e.status === status);
const record = (w, uid, kind, deviceId = DEVICE) => {
  w.state.who = uid;
  return recordKind(post({ deviceId, kind }), env, w.tools);
};
const reset = async (w, uid) => {
  w.state.who = uid;
  return resetDevice(post({ deviceCode: await code() }), env, w.tools);
};
const link = (w) => {
  w.store.set('student_links/uid-1', { studentId: 's1', studentNumber: NUMBER, studentKey: KEY });
  w.store.set(`student_link_owners/${KEY}`, { uid: 'uid-1' });
};

describe('device and account type', () => {
  it('locks a device both ways', async () => {
    for (const [first, second] of [['student', 'staff'], ['staff', 'student']]) {
      const w = world();
      await record(w, 'uid-1', first);
      await fails(record(w, 'uid-2', second), 403);
      await fails(checkKind(post({ deviceId: DEVICE, kind: second }), env, w.tools), 403);
      await record(w, 'uid-3', first);
    }
  });

  it('locks an account on any device', async () => {
    const w = world();
    await record(w, 'uid-1', 'student');
    await fails(record(w, 'uid-1', 'staff', 'device-0002'), 403);
  });

  it('treats a remembered staff device as staff', async () => {
    const w = world();
    const deviceKey = await keyedHash(env, 'device', DEVICE);
    w.store.set(`staff_devices/reg_${deviceKey}`, { uid: 'reg', deviceKey });
    await fails(record(w, 'uid-1', 'student'), 403);
  });

  it('lets the Registrar reset student devices only', async () => {
    const w = world();
    await record(w, 'uid-1', 'staff');
    await fails(reset(w, 'reg'), 403);
    await fails(reset(w, 'burs'), 403);
    await reset(w, 'boss');
    await record(w, 'uid-1', 'student');
    await reset(w, 'reg');
    await record(w, 'uid-1', 'staff');
  });

  it('removes a mistaken application on reset', async () => {
    const w = world();
    await record(w, 'uid-1', 'staff');
    w.store.set('staff_applications/uid-1', { status: 'pending' });
    await reset(w, 'boss');
    assert.equal(w.store.has('staff_applications/uid-1'), false);
    assert.equal(w.store.has('account_kinds/uid-1'), false);
  });

  it('keeps a linked student a student after a reset', async () => {
    const w = world();
    await record(w, 'uid-1', 'student');
    link(w);
    await reset(w, 'reg');
    await fails(record(w, 'uid-1', 'staff'), 403);
  });

  it('refuses a claim from a staff account', async () => {
    const w = world();
    w.state.who = 'reg';
    const body = { studentNumber: NUMBER, fullNames: 'Mary Anne Banda', dateOfBirth: '2001-05-14' };
    await fails(claimCheck(post(body), env, w.tools), 403);
    await fails(claimAccept(post({ ticket: 'x.y' }), env, w.tools), 403);
  });
});

const answers = {
  studentNumber: NUMBER,
  fullNames: 'banda mary anne',
  dateOfBirth: '2001-05-14',
  setNumber: 6,
  guardian: 'John Banda',
};

describe('forgotten PIN', () => {
  it('clears the PIN and the session when everything matches', async () => {
    const w = world();
    link(w);
    w.store.set('student_pins/uid-1', { hash: 'x' });
    await resetPin(post(answers), env, w.tools);
    assert.equal(w.store.has('student_pins/uid-1'), false);
    assert.equal(w.tools.claims['uid-1'], 0);
  });

  it('refuses any wrong answer, then locks', async () => {
    const w = world();
    link(w);
    for (const [key, value] of Object.entries({
      studentNumber: NEXT, fullNames: 'Someone Else', dateOfBirth: '2000-01-01',
      setNumber: 7, guardian: 'Nobody Here',
    })) {
      await fails(resetPin(post({ ...answers, [key]: value }), env, w.tools), 403);
    }
    await fails(resetPin(post(answers), env, w.tools), 429);
  });

  it('sends a student with no guardian record to the Bursar', async () => {
    const w = world();
    link(w);
    w.store.delete('fee_guardians/PAY1');
    await fails(resetPin(post(answers), env, w.tools), 409);
  });
});

const reenter = (w) => {
  w.store.set('students/s1', { ...w.store.get('students/s1'), movedTo: NEXT, movedToId: 's2' });
  w.store.set('students/s2', { name: 'Mary Anne Banda', studentNumber: NEXT });
};

describe('re-entry and corrections', () => {
  it('moves the link to the new record by itself', async () => {
    const w = world();
    link(w);
    reenter(w);
    w.store.set(`student_profiles/${KEY}`, { photo: new Uint8Array([1, 2]) });
    w.store.set('student_questions/q1', { studentKey: KEY, createdAt: '2026-12-01T00:00:00Z' });
    await studentStatus(new Request('https://worker.example/x', {
      headers: { Authorization: 'Bearer token' },
    }), env, w.tools);
    assert.equal(w.store.get('student_links/uid-1').studentId, 's2');
    assert.equal(w.store.get(`student_link_owners/${studentKey(NEXT)}`).uid, 'uid-1');
    assert.equal(w.store.get(`student_link_owners/${KEY}`).uid, 'uid-1');
    assert.ok(w.store.get(`student_profiles/${studentKey(NEXT)}`).photo);
    assert.equal(w.store.has(`student_profiles/${KEY}`), false);
    assert.equal(w.store.get('student_questions/q1').studentKey, studentKey(NEXT));
    assert.ok(w.store.get('student_questions/q1').createdAt instanceof Date);
  });

  it('moves every question of a student with more than one batch', async () => {
    const w = world();
    link(w);
    reenter(w);
    for (let i = 0; i < 95; i++) {
      w.store.set(`student_questions/q${i}`, { studentKey: KEY, createdAt: '2026-12-01T00:00:00Z' });
    }
    const check = () => studentStatus(new Request('https://worker.example/x', {
      headers: { Authorization: 'Bearer token' },
    }), env, w.tools);
    const under = (key) => [...w.store.entries()]
      .filter(([path, doc]) => path.startsWith('student_questions/') && doc.studentKey === key).length;
    const NEW = studentKey(NEXT);

    await check();
    assert.equal(under(NEW), 40);
    assert.deepEqual(w.store.get('student_links/uid-1').questionsFrom, [KEY]);
    await check();
    assert.equal(under(NEW), 80);
    await check();
    assert.equal(under(NEW), 95);
    assert.equal(under(KEY), 0);
    assert.equal('questionsFrom' in w.store.get('student_links/uid-1'), false);
    // The link keeps its other details, and a further check changes nothing.
    assert.equal(w.store.get('student_links/uid-1').studentKey, NEW);
    await check();
    assert.equal(under(NEW), 95);
  });

  it('keeps moving old questions when the student is moved again', async () => {
    const w = world();
    link(w);
    reenter(w);
    for (let i = 0; i < 50; i++) {
      w.store.set(`student_questions/q${i}`, { studentKey: KEY, createdAt: '2026-12-01T00:00:00Z' });
    }
    w.state.who = 'reg';
    w.store.set('students/s3', { name: 'Mary Anne Banda', studentNumber: 'ADM-JUL27-DNE-001' });
    // First move (relink): 40 of 50 move, 10 wait under the first key.
    await relink(post({ studentNumber: NUMBER, newStudentNumber: NEXT }), env, w.tools);
    assert.deepEqual(w.store.get('student_links/uid-1').questionsFrom, [KEY]);
    // Second move before the first finished: nothing is stranded.
    await relink(post({ studentNumber: NEXT, newStudentNumber: 'ADM-JUL27-DNE-001' }), env, w.tools);
    const last = studentKey('ADM-JUL27-DNE-001');
    const count = (key) => [...w.store.entries()]
      .filter(([path, doc]) => path.startsWith('student_questions/') && doc.studentKey === key).length;
    assert.equal(count(KEY) + count(studentKey(NEXT)) + count(last), 50);
    assert.equal(count(KEY), 0);
  });

  it('frees both numbers on unlink after a re-entry', async () => {
    const w = world();
    link(w);
    reenter(w);
    w.store.set('student_links/uid-1', { studentId: 's2', studentNumber: NEXT, studentKey: studentKey(NEXT) });
    w.store.set(`student_link_owners/${studentKey(NEXT)}`, { uid: 'uid-1' });
    w.state.who = 'reg';
    await unlink(post({ studentNumber: NUMBER }), env, w.tools);
    assert.equal(w.store.has(`student_link_owners/${studentKey(NEXT)}`), false);
  });

  it('lets the Registrar move a link, and nobody else', async () => {
    const w = world();
    link(w);
    w.store.set('students/s2', { name: 'Mary Anne Banda', studentNumber: NEXT });
    const body = { studentNumber: NUMBER, newStudentNumber: NEXT };
    w.state.who = 'burs';
    await fails(relink(post(body), env, w.tools), 403);
    w.state.who = 'reg';
    await relink(post(body), env, w.tools);
    assert.equal(w.store.get('student_links/uid-1').studentNumber, NEXT);
    assert.equal(w.store.has(`student_link_owners/${KEY}`), false);
  });
});
