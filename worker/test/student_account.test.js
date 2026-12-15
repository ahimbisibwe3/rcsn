import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import {
  claimAccept,
  claimCheck,
  decideClaim,
  pendingClaims,
  endSession,
  setPin,
  studentKey,
  studentStatus,
  unlink,
  verifyPin,
} from '../src/student_account.js';

const env = { FIREBASE_PROJECT_ID: 'test-project', STUDENT_PIN_KEY: 'test-pin-key' };
const now = () => Math.floor(Date.now() / 1000);
const NUMBER = 'ADM-JULY26-DNE-024';
const KEY = studentKey(NUMBER);

const baseDocs = () => ({
  'students/s1': { name: 'Mary Anne Banda', studentNumber: NUMBER, programType: 'dne', status: 'active' },
  [`student_bio/${KEY}`]: { dateOfBirth: '2001-05-14' },
  'staff/reg': { status: 'active', role: 'registrar' },
  'staff/tutorish': { status: 'active', role: 'bursar' },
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
        .map(([path, doc]) => ({ id: path.split('/')[1], ...doc }));
    },
  };
  return { tools, state, store };
}

const post = (body) => new Request('https://worker.example/x', {
  method: 'POST',
  headers: { Authorization: 'Bearer token', 'Content-Type': 'application/json' },
  body: JSON.stringify(body),
});
const get = () => new Request('https://worker.example/x', {
  headers: { Authorization: 'Bearer token' },
});
const good = { studentNumber: NUMBER, fullNames: 'Mary Anne Banda', dateOfBirth: '2001-05-14' };

async function failsWith(promise, status) {
  await assert.rejects(promise, (e) => e.status === status);
}

const claim = async (w, body = good) => (await claimCheck(post(body), env, w.tools)).json();
const decide = async (w, uid, approve, reason) => {
  const who = w.state.who;
  w.state.who = 'reg';
  try {
    return await decideClaim(post({ uid, approve, reason }), env, w.tools);
  } finally {
    w.state.who = who;
  }
};
const link = async (w) => {
  const { ticket } = await claim(w);
  return claimAccept(post({ ticket }), env, w.tools);
};
// A request left waiting by the earlier "Registrar approves every account" step.
const waitingClaim = (w) => {
  w.store.set('student_claims/uid-1', {
    studentId: 's1', studentNumber: NUMBER, studentKey: KEY, name: 'Mary Anne Banda',
    status: 'pending', requestedAt: new Date(),
  });
  w.store.set(`student_link_owners/${KEY}`, { uid: 'uid-1' });
};

describe('claiming a student number', () => {
  it('needs a sign-in', async () => {
    const w = world();
    await failsWith(studentStatus(new Request('https://worker.example/x'), env, w.tools), 401);
  });

  it('refuses unverified email accounts', async () => {
    const w = world();
    w.state.claims = { email_verified: false };
    await failsWith(claimCheck(post(good), env, w.tools), 403);
  });

  it('shows the student and a ticket when all three details match', async () => {
    const w = world();
    const result = await claim(w);
    assert.equal(result.student.name, 'Mary Anne Banda');
    assert.ok(result.ticket);
  });

  it('ignores case, punctuation and word order in names', async () => {
    const w = world();
    const result = await claim(w, { ...good, fullNames: 'banda,  MARY anne' });
    assert.ok(result.ticket);
  });

  it('gives the same answer for a wrong name, date or number', async () => {
    const wrong = [
      { ...good, fullNames: 'Mary Banda Anne Phiri' },
      { ...good, dateOfBirth: '2001-05-15' },
      { ...good, studentNumber: 'ADM-JULY26-DNE-999' },
      { ...good, fullNames: 'Mary' },
    ];
    const messages = [];
    for (const body of wrong) {
      const w = world();
      await assert.rejects(claimCheck(post(body), env, w.tools), (e) => {
        messages.push(e.message);
        return e.status === 403;
      });
    }
    assert.equal(new Set(messages).size, 1);
  });

  it('refuses when the Registrar has not filed a date of birth', async () => {
    const docs = baseDocs();
    delete docs[`student_bio/${KEY}`];
    await failsWith(claimCheck(post(good), env, world(docs).tools), 403);
  });

  it('locks an account after 5 attempts in a window', async () => {
    const w = world();
    const bad = { ...good, dateOfBirth: '1999-01-01' };
    for (let i = 0; i < 5; i++) await failsWith(claimCheck(post(bad), env, w.tools), 403);
    // Even the right details are refused now.
    await failsWith(claimCheck(post(good), env, w.tools), 429);
  });

  it('limits attempts on one number across many accounts', async () => {
    const w = world();
    const bad = { ...good, dateOfBirth: '1999-01-01' };
    for (let i = 0; i < 10; i++) {
      w.state.who = `other-${i}`;
      await failsWith(claimCheck(post(bad), env, w.tools), 403);
    }
    w.state.who = 'other-11';
    await failsWith(claimCheck(post(good), env, w.tools), 429);
  });
});

describe('matching details link at once', () => {
  it('needs no Registrar approval when all three details match', async () => {
    const w = world();
    const res = await link(w);
    assert.deepEqual(await res.json(), { linked: true });
    assert.equal(w.store.get('student_links/uid-1').studentKey, KEY);
    const status = await (await studentStatus(get(), env, w.tools)).json();
    assert.equal(status.linked, true);
    assert.equal(status.pending, false);
  });

  it('settles a request that was left waiting', async () => {
    const w = world();
    waitingClaim(w);
    const res = await link(w);
    assert.deepEqual(await res.json(), { linked: true });
    assert.equal(w.store.get('student_claims/uid-1').status, 'approved');
  });
});

describe('claims left waiting before this rule', () => {
  it('can still be listed and decided by the Registrar', async () => {
    const w = world();
    waitingClaim(w);
    w.state.who = 'reg';
    const list = await (await pendingClaims(get(), env, w.tools)).json();
    assert.deepEqual(list.claims.map((c) => c.uid), ['uid-1']);
  });

  it('frees the number and keeps the reason when rejected', async () => {
    const w = world();
    waitingClaim(w);
    await decide(w, 'uid-1', false, 'Wrong person');
    assert.equal(w.store.get(`student_link_owners/${KEY}`), undefined);
    const status = await (await studentStatus(get(), env, w.tools)).json();
    assert.equal(status.rejectionReason, 'Wrong person');
  });

  it('refuses a student deciding', async () => {
    const w = world();
    waitingClaim(w);
    await failsWith(decideClaim(post({ uid: 'uid-1', approve: true }), env, w.tools), 403);
  });
});

describe('accepting the link', () => {
  it('ties the number to the account once', async () => {
    const w = world();
    await link(w);
    const row = w.store.get('student_links/uid-1');
    assert.equal(row.studentId, 's1');
    assert.equal(row.studentKey, KEY);
    assert.equal(w.store.get(`student_link_owners/${KEY}`).uid, 'uid-1');
    const status = await (await studentStatus(get(), env, w.tools)).json();
    assert.deepEqual(status, {
      linked: true, pinSet: false, locked: false, pending: false, rejectionReason: null,
    });
  });

  it('is safe to repeat', async () => {
    const w = world();
    const { ticket } = await claim(w);
    await claimAccept(post({ ticket }), env, w.tools);
    const again = await claimAccept(post({ ticket }), env, w.tools);
    assert.deepEqual(await again.json(), { linked: true });
  });

  it('refuses a number another account already owns', async () => {
    const w = world();
    await link(w);
    w.state.who = 'uid-2';
    await failsWith(claimCheck(post(good), env, w.tools), 409);
  });

  it('refuses a second number on the same account', async () => {
    const w = world({
      ...baseDocs(),
      'students/s2': { name: 'John Phiri', studentNumber: 'ADM-JULY26-DNE-025', status: 'active' },
      [`student_bio/${studentKey('ADM-JULY26-DNE-025')}`]: { dateOfBirth: '2000-01-02' },
    });
    await link(w);
    const second = await claim(w, {
      studentNumber: 'ADM-JULY26-DNE-025', fullNames: 'John Phiri', dateOfBirth: '2000-01-02',
    });
    await failsWith(claimAccept(post({ ticket: second.ticket }), env, w.tools), 409);
  });

  it('refuses a ticket from another account, a changed ticket or an old one', async () => {
    const w = world();
    const { ticket } = await claim(w);
    w.state.who = 'uid-2';
    await failsWith(claimAccept(post({ ticket }), env, w.tools), 403);
    w.state.who = 'uid-1';
    await failsWith(claimAccept(post({ ticket: `${ticket}x` }), env, w.tools), 403);
    await failsWith(claimAccept(post({ ticket: 'junk' }), env, w.tools), 403);
    const real = Date.now;
    Date.now = () => real() + 11 * 60 * 1000;
    try {
      await failsWith(claimAccept(post({ ticket }), env, w.tools), 403);
    } finally {
      Date.now = real;
    }
  });
});

describe('the PIN', () => {
  it('needs a linked account and 6 digits', async () => {
    const w = world();
    await failsWith(setPin(post({ pin: '123456' }), env, w.tools), 403);
    await link(w);
    for (const pin of ['12345', '1234567', 'abcdef', 123456, undefined]) {
      await failsWith(setPin(post({ pin }), env, w.tools), 400);
    }
  });

  it('is stored as a keyed hash, never the PIN', async () => {
    const w = world();
    await link(w);
    await setPin(post({ pin: '482916' }), env, w.tools);
    const record = w.store.get('student_pins/uid-1');
    assert.match(record.hash, /^[0-9a-f]{64}$/);
    assert.ok(!JSON.stringify([...w.store.values()]).includes('482916'));
  });

  it('opens the PIN session and sets the claim when it is right', async () => {
    const w = world();
    await link(w);
    await setPin(post({ pin: '482916' }), env, w.tools);
    w.tools.claims['uid-1'] = 0;
    const result = await (await verifyPin(post({ pin: '482916' }), env, w.tools)).json();
    assert.equal(result.ok, true);
    assert.ok(result.pinUntil > now() + 11 * 3600);
    assert.equal(w.tools.claims['uid-1'], result.pinUntil);
  });

  it('refuses a wrong PIN and locks after 5 tries', async () => {
    const w = world();
    await link(w);
    await setPin(post({ pin: '482916' }), env, w.tools);
    for (let i = 0; i < 5; i++) await failsWith(verifyPin(post({ pin: '000000' }), env, w.tools), 401);
    await failsWith(verifyPin(post({ pin: '482916' }), env, w.tools), 429);
    const status = await (await studentStatus(get(), env, w.tools)).json();
    assert.equal(status.locked, true);
  });

  it('a right PIN clears earlier wrong tries', async () => {
    const w = world();
    await link(w);
    await setPin(post({ pin: '482916' }), env, w.tools);
    for (let i = 0; i < 4; i++) await failsWith(verifyPin(post({ pin: '000000' }), env, w.tools), 401);
    await verifyPin(post({ pin: '482916' }), env, w.tools);
    for (let i = 0; i < 4; i++) await failsWith(verifyPin(post({ pin: '000000' }), env, w.tools), 401);
  });

  it('changing it needs a recent sign-in', async () => {
    const w = world();
    await link(w);
    await setPin(post({ pin: '482916' }), env, w.tools);
    w.state.claims = { email_verified: true, auth_time: now() - 3600 };
    await failsWith(setPin(post({ pin: '111111' }), env, w.tools), 403);
    w.state.claims = { email_verified: true, auth_time: now() - 30 };
    await setPin(post({ pin: '111111' }), env, w.tools);
    await verifyPin(post({ pin: '111111' }), env, w.tools);
  });

  it('refuses when the PIN key is not set', async () => {
    const w = world();
    await failsWith(claimCheck(post(good), { FIREBASE_PROJECT_ID: 'p' }, w.tools).then(
      (r) => claimAccept(post({ ticket: 'x' }), { FIREBASE_PROJECT_ID: 'p' }, w.tools)), 503);
  });
});

describe('unlinking', () => {
  it('lets the Registrar free a number so it can be claimed again', async () => {
    const w = world();
    await link(w);
    await setPin(post({ pin: '482916' }), env, w.tools);
    w.state.who = 'reg';
    await unlink(post({ studentNumber: NUMBER.toLowerCase() }), env, w.tools);
    assert.ok(!w.store.has('student_links/uid-1'));
    assert.ok(!w.store.has('student_pins/uid-1'));
    assert.ok(!w.store.has(`student_link_owners/${KEY}`));
    assert.equal(w.tools.claims['uid-1'], 0);
    w.state.who = 'uid-2';
    await link(w);
  });

  it('is only for the Registrar and the Principal level', async () => {
    const w = world();
    await link(w);
    w.state.who = 'tutorish';
    await failsWith(unlink(post({ studentNumber: NUMBER }), env, w.tools), 403);
    w.state.who = 'uid-1';
    await failsWith(unlink(post({ studentNumber: NUMBER }), env, w.tools), 403);
  });

  it('says so when the number is not linked', async () => {
    const w = world();
    w.state.who = 'reg';
    await failsWith(unlink(post({ studentNumber: NUMBER }), env, w.tools), 404);
  });
});

describe('signing out', () => {
  it('clears the PIN claim so the next sign-in asks for the PIN', async () => {
    const w = world();
    await link(w);
    await setPin(post({ pin: '123456' }), env, w.tools);
    assert.ok(w.tools.claims['uid-1'] > now());
    const res = await endSession(post({}), env, w.tools);
    assert.equal((await res.json()).ok, true);
    assert.equal(w.tools.claims['uid-1'], 0);
  });

  it('needs a sign-in', async () => {
    const w = world();
    const noAuth = new Request('https://worker.example/x', { method: 'POST', body: '{}' });
    await failsWith(endSession(noAuth, env, w.tools), 401);
  });
});
