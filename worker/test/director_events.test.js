import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { directorEvent } from '../src/director_events.js';

const env = { FIREBASE_PROJECT_ID: 'test-project' };
const post = (body) => new Request('https://worker.example/notifications/director-events', {
  method: 'POST',
  headers: { Authorization: 'Bearer firebase-id-token', 'Content-Type': 'application/json' },
  body: JSON.stringify(body),
});

function toolsFor({ caller, proposal, existing = new Set() } = {}) {
  const writes = [];
  const pushes = [];
  return {
    writes,
    pushes,
    verifyIdToken: async () => 'dir-1',
    read: async (_env, path) => {
      if (path === 'staff/dir-1') return caller ?? null;
      if (path === 'principal_terminations/prop1') return proposal ?? null;
      return null;
    },
    query: async (_env, parent) => {
      if (parent === '') {
        return [
          { id: 'dir-1', role: 'director', status: 'active' },
          { id: 'dir-2', role: 'director', status: 'active' },
          { id: 'dir-3', role: 'director', status: 'suspended' },
          { id: 'prin-1', role: 'principal', status: 'active' },
        ];
      }
      return [{ id: 'dev1', token: 'fcm-token' }];
    },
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

const director = { status: 'active', role: 'director', name: 'Dir One', leading: false };

describe('Director event endpoint', () => {
  it('tells the other active Directors, privately, and no one else', async () => {
    const tools = toolsFor({
      caller: director,
      proposal: { state: 'open', createdBy: 'dir-1', approvals: ['dir-1'] },
    });
    const response = await directorEvent(
      post({ event: 'termination_proposed', proposalId: 'prop1' }), env, tools);
    const result = await response.json();
    assert.equal(result.notified, 1);
    assert.equal(result.pushSent, 1);
    assert.equal(tools.writes.length, 1);
    assert.equal(tools.writes[0].data.toUid, 'dir-2');
    assert.equal(tools.writes[0].data.kind, 'director_event');
    assert.equal(tools.writes[0].data.sensitive, true);
    assert.equal(tools.pushes[0].notice.sensitive, true);
  });

  it('is repeatable without announcing twice', async () => {
    const tools = toolsFor({
      caller: director,
      proposal: { state: 'open', createdBy: 'dir-1', approvals: ['dir-1'] },
      existing: new Set(['dir_termination_proposed_prop1_dir-1_dir-2']),
    });
    const response = await directorEvent(
      post({ event: 'termination_proposed', proposalId: 'prop1' }), env, tools);
    assert.equal((await response.json()).notified, 0);
    assert.equal(tools.pushes.length, 0);
  });

  it('refuses callers who are not active Directors', async () => {
    for (const caller of [
      { status: 'active', role: 'principal', name: 'P' },
      { status: 'suspended', role: 'director', name: 'D' },
      null,
    ]) {
      const tools = toolsFor({ caller, proposal: { state: 'open', createdBy: 'dir-1' } });
      await assert.rejects(
        directorEvent(post({ event: 'termination_proposed', proposalId: 'prop1' }), env, tools),
        (error) => error.status === 403,
      );
      assert.equal(tools.writes.length, 0);
    }
  });

  it('refuses events that did not happen', async () => {
    const cases = [
      ['termination_proposed', { state: 'open', createdBy: 'someone-else' }],
      ['termination_approved', { state: 'open', approvals: ['dir-2'] }],
      ['termination_cancelled', { state: 'open' }],
      ['termination_executed', { state: 'executed' }], // caller is not leading
    ];
    for (const [event, proposal] of cases) {
      const tools = toolsFor({ caller: director, proposal });
      await assert.rejects(
        directorEvent(post({ event, proposalId: 'prop1' }), env, tools),
        (error) => error.status === 409,
      );
      assert.equal(tools.writes.length, 0);
    }
  });

  it('lets the Leading Director announce an executed termination', async () => {
    const tools = toolsFor({
      caller: { ...director, leading: true },
      proposal: { state: 'executed' },
    });
    const response = await directorEvent(
      post({ event: 'termination_executed', proposalId: 'prop1' }), env, tools);
    assert.equal((await response.json()).notified, 1);
  });

  it('rejects unknown events and bad ids', async () => {
    const tools = toolsFor({ caller: director, proposal: { state: 'open' } });
    await assert.rejects(
      directorEvent(post({ event: 'free_text', proposalId: 'prop1' }), env, tools),
      (error) => error.status === 400,
    );
    await assert.rejects(
      directorEvent(post({ event: 'termination_proposed', proposalId: '../x' }), env, tools),
      (error) => error.status === 400,
    );
  });
});

describe('Director leadership events', () => {
  const run = async ({ event, id, caller, record }) => {
    const tools = toolsFor({ caller });
    const read = tools.read;
    tools.read = async (e, path) =>
      (path === 'staff/dir-1' ? read(e, path) : record[path] ?? null);
    const response = await directorEvent(post({ event, proposalId: id }), env, tools);
    return { tools, result: await response.json() };
  };

  it('announces a proposed leader replacement', async () => {
    const { tools, result } = await run({
      event: 'replacement_proposed',
      id: 'r1',
      caller: director,
      record: { 'leader_replacements/r1': { state: 'open', createdBy: 'dir-1' } },
    });
    assert.equal(result.notified, 1);
    assert.equal(tools.writes[0].data.ref.type, 'leader_replacement');
  });

  it('tells each handover apart', async () => {
    const handover = (updatedAt) => run({
      event: 'leader_handed_over',
      id: 'dir-2',
      caller: { ...director, handedTo: 'dir-2', updatedAt },
      record: { 'staff/dir-2': { role: 'director', leading: true } },
    });
    const first = await handover('2026-01-01T00:00:00Z');
    const second = await handover('2026-02-01T00:00:00Z');
    assert.notEqual(first.tools.writes[0].id, second.tools.writes[0].id);
  });

  it('announces a removal only by the leader who made it', async () => {
    const record = { 'staff/dir-9': { role: 'director', status: 'terminated', terminatedBy: 'dir-1' } };
    const ok = await run({ event: 'director_removed', id: 'dir-9', caller: { ...director, leading: true }, record });
    assert.equal(ok.result.notified, 1);
    await assert.rejects(
      run({ event: 'director_removed', id: 'dir-9', caller: director, record }),
      (error) => error.status === 409,
    );
  });

  it('refuses a handover that did not happen', async () => {
    await assert.rejects(
      run({
        event: 'leader_handed_over',
        id: 'dir-2',
        caller: director,
        record: { 'staff/dir-2': { role: 'director', leading: true } },
      }),
      (error) => error.status === 409,
    );
  });
});

describe('Director return and repeat removal', () => {
  const announce = async (event, target) => {
    const tools = toolsFor({ caller: { ...director, leading: true } });
    const read = tools.read;
    tools.read = async (e, path) => (path === 'staff/dir-1' ? read(e, path) : target);
    await directorEvent(post({ event, proposalId: 'dir-9' }), env, tools);
    return tools.writes[0].id;
  };
  const removed = (terminatedAt) =>
    ({ role: 'director', status: 'terminated', terminatedBy: 'dir-1', terminatedAt });

  it('tells a second removal apart from the first', async () => {
    assert.notEqual(
      await announce('director_removed', removed('2026-01-01T00:00:00Z')),
      await announce('director_removed', removed('2026-02-01T00:00:00Z')),
    );
  });

  it('announces a reinstatement', async () => {
    const id = await announce('director_reinstated', {
      role: 'director', status: 'active', reinstatedBy: 'dir-1', reinstatedAt: '2026-03-01T00:00:00Z',
    });
    assert.match(id, /^dir_director_reinstated_dir-9_/);
  });
});
