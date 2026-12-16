import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { studentKey } from '../src/student_account.js';
import {
  decideRequest,
  ownRequest,
  requestVerification,
  waitingRequests,
} from '../src/student_claim_requests.js';
import {
  env,
  NUMBER,
  KEY,
  baseDocs,
  world,
  post,
  get,
  details,
} from './_student_claim_requests_helpers.js';

describe('Student verification requests', () => {
  it('stores a request and tells only the active Registrar', async () => {
    const w = world();
    const res = await requestVerification(post(details), env, w.tools);
    assert.equal((await res.json()).status, 'pending');
    const saved = w.store.get('student_claim_requests/uid-1');
    assert.equal(saved.status, 'pending');
    assert.equal(saved.studentNumber, NUMBER);
    const notices = [...w.store.entries()].filter(([p]) => p.startsWith('notices/'));
    assert.equal(notices.length, 1);
    assert.equal(notices[0][1].toUid, 'reg');
    assert.equal(notices[0][1].kind, 'student_claim_request');
    assert.equal(w.pushes.length, 1);
    assert.equal(w.pushes[0].notice.sensitive, true);
  });

  it('answers the same whether or not the student number exists', async () => {
    const w = world();
    const res = await requestVerification(
      post({ ...details, studentNumber: 'NO-SUCH-1' }), env, w.tools);
    assert.equal((await res.json()).status, 'pending');
  });

  it('refuses an account that is already linked, and bad details', async () => {
    const linked = world({ ...baseDocs(), 'student_links/uid-1': { studentKey: KEY } });
    await assert.rejects(requestVerification(post(details), env, linked.tools),
      (e) => e.status === 409);
    for (const bad of [
      { ...details, fullNames: 'Mary' },
      { ...details, dateOfBirth: '15/05/2001' },
      { ...details, studentNumber: '' },
    ]) {
      await assert.rejects(requestVerification(post(bad), env, world().tools),
        (e) => e.status === 400);
    }
  });

  it('limits how often one account can ask', async () => {
    const w = world();
    for (let i = 0; i < 3; i++) await requestVerification(post(details), env, w.tools);
    await assert.rejects(requestVerification(post(details), env, w.tools),
      (e) => e.status === 429);
  });

  it('shows the student their own status', async () => {
    const w = world();
    assert.deepEqual(await (await ownRequest(get(), env, w.tools)).json(),
      { status: 'none', reason: '' });
    await requestVerification(post(details), env, w.tools);
    assert.equal((await (await ownRequest(get(), env, w.tools)).json()).status, 'pending');
  });

  it('lists waiting requests for the Registrar with what matches', async () => {
    const w = world();
    await requestVerification(post(details), env, w.tools);
    w.state.who = 'reg';
    const { requests } = await (await waitingRequests(get(), env, w.tools)).json();
    assert.equal(requests.length, 1);
    assert.equal(requests[0].found, true);
    assert.equal(requests[0].nameMatches, false); // Mary Banda vs Mary Anne Banda
    assert.equal(requests[0].dobMatches, false);
    assert.equal(requests[0].alreadyLinked, false);
    w.state.who = 'bur';
    await assert.rejects(waitingRequests(get(), env, w.tools), (e) => e.status === 403);
  });

  it('approving links the account; a second approval is refused', async () => {
    const w = world();
    await requestVerification(post(details), env, w.tools);
    w.state.who = 'reg';
    const res = await decideRequest(post({ uid: 'uid-1', decision: 'approve' }), env, w.tools);
    assert.equal((await res.json()).status, 'approved');
    assert.equal(w.store.get('student_links/uid-1').studentKey, KEY);
    assert.equal(w.store.get(`student_link_owners/${KEY}`).uid, 'uid-1');
    assert.equal(w.store.get('student_claim_requests/uid-1').status, 'approved');
    await assert.rejects(
      decideRequest(post({ uid: 'uid-1', decision: 'approve' }), env, w.tools),
      (e) => e.status === 409);
  });

  it('will not approve a number that another account owns', async () => {
    const w = world({ ...baseDocs(), [`student_link_owners/${KEY}`]: { uid: 'other' } });
    await requestVerification(post(details), env, w.tools);
    w.state.who = 'reg';
    await assert.rejects(
      decideRequest(post({ uid: 'uid-1', decision: 'approve' }), env, w.tools),
      (e) => e.status === 409);
    assert.equal(w.store.has('student_links/uid-1'), false);
  });

  it('rejecting needs a reason and lets the student see it', async () => {
    const w = world();
    await requestVerification(post(details), env, w.tools);
    w.state.who = 'reg';
    await assert.rejects(
      decideRequest(post({ uid: 'uid-1', decision: 'reject', reason: '' }), env, w.tools),
      (e) => e.status === 400);
    await decideRequest(
      post({ uid: 'uid-1', decision: 'reject', reason: 'Could not confirm identity' }),
      env, w.tools);
    w.state.who = 'uid-1';
    const own = await (await ownRequest(get(), env, w.tools)).json();
    assert.deepEqual(own, { status: 'rejected', reason: 'Could not confirm identity' });
    assert.equal(w.store.has('student_links/uid-1'), false);
  });
});
