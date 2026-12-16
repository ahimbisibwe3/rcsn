import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { claimAccept, claimCheck, endSession, setPin, studentStatus, unlink, verifyPin } from '../src/student_account.js';
import {
  env,
  now,
  NUMBER,
  KEY,
  world,
  post,
  get,
  good,
  failsWith,
  claim,
  link,
} from './_student_account_helpers.js';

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
