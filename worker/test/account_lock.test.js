import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { checkKind } from '../src/account_kind.js';
import { claimAccept, claimCheck } from '../src/student_account.js';
import { resetPin } from '../src/student_recovery.js';
import { keyedHash } from '../src/device_common.js';
import {
  env,
  NUMBER,
  NEXT,
  DEVICE,
  world,
  post,
  fails,
  record,
  reset,
  link,
  answers,
} from './_account_lock_helpers.js';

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
