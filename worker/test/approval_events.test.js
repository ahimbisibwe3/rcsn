import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { approvalEvent } from '../src/approval_events.js';

const env = { FIREBASE_PROJECT_ID: 'test-project' };
const post = (body) => new Request('https://worker.example/notifications/approval-events', {
  method: 'POST',
  headers: { Authorization: 'Bearer firebase-id-token', 'Content-Type': 'application/json' },
  body: JSON.stringify(body),
});

const staff = [
  { id: 'prin-1', role: 'principal', status: 'active' },
  { id: 'dep-1', role: 'deputyPrincipal', status: 'active' },
  { id: 'reg-1', role: 'registrar', status: 'active' },
  { id: 'reg-old', role: 'registrar', status: 'suspended' },
  { id: 'bur-1', role: 'bursar', status: 'active' },
];

function toolsFor({ uid, docs = {}, existing = new Set() }) {
  const writes = [];
  const pushes = [];
  return {
    writes,
    pushes,
    verifyIdToken: async () => uid,
    read: async (_env, path) => docs[path] ?? null,
    query: async (_env, parent) =>
      parent === '' ? staff : [{ id: 'dev1', token: 'fcm-token' }],
    createDocument: async (_env, collection, id, data) => {
      if (existing.has(id)) return false;
      writes.push({ collection, id, data });
      return true;
    },
    deleteDocument: async () => {},
    sendPush: async (_env, token, notice) => {
      pushes.push({ token, notice });
      return { sent: true, invalid: false };
    },
  };
}

const assistant = { status: 'active', name: 'Assistant', role: 'staffMember' };
const waiting = {
  status: 'pending',
  senior: 'registrar',
  requestedBy: 'asst-1',
  requestedByName: 'Assistant',
  summary: 'Delete the subject Anatomy',
};

describe('Approval event endpoint', () => {
  it('tells only the active senior when a request is submitted', async () => {
    const tools = toolsFor({
      uid: 'asst-1',
      docs: { 'staff/asst-1': assistant, 'pending_actions/a1': waiting },
    });
    const result = await (await approvalEvent(
      post({ event: 'request_submitted', id: 'a1' }), env, tools)).json();
    assert.deepEqual(result, { notified: 1, pushSent: 1 });
    assert.equal(tools.writes[0].data.toUid, 'reg-1');
    assert.equal(tools.writes[0].data.kind, 'approval_request');
    assert.equal(tools.writes[0].id, 'apr_req_a1_reg-1');
    assert.equal(tools.pushes[0].notice.sensitive, true);
  });

  it('does not announce a request that is not the caller\'s or not waiting', async () => {
    for (const record of [
      { ...waiting, requestedBy: 'someone-else' },
      { ...waiting, status: 'approved' },
      { ...waiting, senior: 'director' },
    ]) {
      const tools = toolsFor({
        uid: 'asst-1',
        docs: { 'staff/asst-1': assistant, 'pending_actions/a1': record },
      });
      await assert.rejects(
        approvalEvent(post({ event: 'request_submitted', id: 'a1' }), env, tools),
        (error) => error.status === 409,
      );
      assert.equal(tools.writes.length, 0);
    }
  });

  it('repeating a call tells nobody twice', async () => {
    const tools = toolsFor({
      uid: 'asst-1',
      docs: { 'staff/asst-1': assistant, 'pending_actions/a1': waiting },
      existing: new Set(['apr_req_a1_reg-1']),
    });
    const result = await (await approvalEvent(
      post({ event: 'request_submitted', id: 'a1' }), env, tools)).json();
    assert.deepEqual(result, { notified: 0, pushSent: 0 });
    assert.equal(tools.pushes.length, 0);
  });

  it('pushes a decision to the requester once, without a second notice', async () => {
    const decided = { ...waiting, status: 'approved', decidedBy: 'reg-1' };
    const docs = {
      'staff/reg-1': { status: 'active', name: 'Registrar', role: 'registrar' },
      'pending_actions/a1': decided,
    };
    const tools = toolsFor({ uid: 'reg-1', docs });
    const result = await (await approvalEvent(
      post({ event: 'request_decided', id: 'a1' }), env, tools)).json();
    assert.equal(result.pushSent, 1);
    assert.equal(tools.writes.length, 1);
    assert.equal(tools.writes[0].collection, 'notification_marks');
    assert.equal(tools.pushes[0].notice.title, 'Request approved');

    const again = toolsFor({
      uid: 'reg-1', docs, existing: new Set(['apr_dec_a1_approved']) });
    const repeat = await (await approvalEvent(
      post({ event: 'request_decided', id: 'a1' }), env, again)).json();
    assert.equal(repeat.pushSent, 0);
    assert.equal(again.pushes.length, 0);
  });

  it('only the person who decided can announce the decision', async () => {
    const tools = toolsFor({
      uid: 'asst-1',
      docs: {
        'staff/asst-1': assistant,
        'pending_actions/a1': { ...waiting, status: 'approved', decidedBy: 'reg-1' },
      },
    });
    await assert.rejects(
      approvalEvent(post({ event: 'request_decided', id: 'a1' }), env, tools),
      (error) => error.status === 409,
    );
  });

  it('tells the Principal and Deputy about a confirmed application', async () => {
    const tools = toolsFor({
      uid: 'app-1',
      docs: {
        'staff_applications/app-1': {
          status: 'pending', verified: true, name: 'Jane', position: 'Librarian',
        },
      },
    });
    const result = await (await approvalEvent(
      post({ event: 'application_waiting', id: 'app-1' }), env, tools)).json();
    assert.deepEqual(result, { notified: 2, pushSent: 2 });
    assert.deepEqual(tools.writes.map((w) => w.data.toUid).sort(), ['dep-1', 'prin-1']);
  });

  it('refuses an application that is unconfirmed or not the caller\'s own', async () => {
    const own = toolsFor({
      uid: 'app-1',
      docs: { 'staff_applications/app-1': { status: 'pending', verified: false } },
    });
    await assert.rejects(
      approvalEvent(post({ event: 'application_waiting', id: 'app-1' }), env, own),
      (error) => error.status === 409,
    );
    const other = toolsFor({ uid: 'app-2', docs: {} });
    await assert.rejects(
      approvalEvent(post({ event: 'application_waiting', id: 'app-1' }), env, other),
      (error) => error.status === 403,
    );
  });

  it('a reapplication after a rejection is told again', async () => {
    const record = {
      status: 'pending', verified: true, name: 'Jane', position: 'Librarian',
      decidedAt: '2026-12-01T10:00:00Z',
    };
    const tools = toolsFor({ uid: 'app-1', docs: { 'staff_applications/app-1': record } });
    await approvalEvent(post({ event: 'application_waiting', id: 'app-1' }), env, tools);
    assert.match(tools.writes[0].id, /^apr_app_app-1_20261201100000000_/);
  });
});
