import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { claimCheck, decideClaim, pendingClaims, studentStatus } from '../src/student_account.js';
import {
  env,
  now,
  KEY,
  baseDocs,
  world,
  post,
  get,
  good,
  failsWith,
  claim,
  decide,
  link,
  waitingClaim,
} from './_student_account_helpers.js';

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
