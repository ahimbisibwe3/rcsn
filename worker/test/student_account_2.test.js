import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { claimAccept, claimCheck, studentKey, studentStatus } from '../src/student_account.js';
import {
  env,
  KEY,
  baseDocs,
  world,
  post,
  get,
  good,
  failsWith,
  claim,
  link,
} from './_student_account_helpers.js';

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
