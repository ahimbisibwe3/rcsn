import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { addDays, runTrashJob, schoolDay } from '../src/trash.js';

const env = { FIREBASE_PROJECT_ID: 'test-project' };
const at = (iso) => new Date(iso);

// A small fake Firestore: just what the job reads and writes.
function fake({ semester = null, trash = 0, staff, failDelete = false } = {}) {
  const state = {
    semester: semester && { ...semester },
    trash: Array.from({ length: trash }, (_, i) => `t${i}`),
    staff: staff ?? [
      { id: 'reg1', role: 'registrar', status: 'active' },
      { id: 'reg2', role: 'registrar', status: 'suspended' },
      { id: 'tut1', role: 'tutor', status: 'active' },
    ],
    notices: new Map(),
    deleted: [],
    commits: 0,
    writes: [],
  };
  const tools = {
    read: async (_env, path) => {
      assert.equal(path, 'settings/semester');
      return state.semester ? { ...state.semester } : null;
    },
    query: async (_env, parent, q) => {
      assert.equal(parent, '');
      const name = q.from[0].collectionId;
      if (name === 'staff') {
        assert.equal(q.where.fieldFilter.value.stringValue, 'registrar');
        return state.staff.filter((s) => s.role === 'registrar');
      }
      assert.equal(name, 'trash');
      return state.trash.slice(0, q.limit).map((id) => ({ id }));
    },
    deleteDocuments: async (_env, paths) => {
      assert.ok(paths.length <= 500);
      if (failDelete) throw new Error('down');
      state.commits++;
      for (const p of paths) {
        state.deleted.push(p);
        state.trash = state.trash.filter((id) => `trash/${id}` !== p);
      }
    },
    createDocument: async (_env, collection, id, data) => {
      assert.equal(collection, 'notices');
      if (state.notices.has(id)) return false;
      state.notices.set(id, data);
      return true;
    },
    mergeDocument: async (_env, path, data) => {
      assert.equal(path, 'settings/semester');
      state.writes.push(data);
      state.semester = { ...state.semester, ...data };
    },
  };
  return { state, tools };
}

describe('Trash job dates', () => {
  it('uses East Africa Time for the school day', () => {
    assert.equal(schoolDay(at('2026-12-19T20:59:00Z')), '2026-12-19');
    assert.equal(schoolDay(at('2026-12-19T21:00:00Z')), '2026-12-20');
  });

  it('adds days across month ends', () => {
    assert.equal(addDays('2026-12-20', -3), '2026-12-17');
    assert.equal(addDays('2027-01-02', -3), '2026-12-30');
  });
});

describe('Trash job', () => {
  const semester = { endsOn: '2026-12-20' };

  it('does nothing without a valid end date', async () => {
    for (const s of [null, {}, { endsOn: 'soon' }, { endsOn: '2026-02-31' }, { endsOn: 20261220 }]) {
      const { state, tools } = fake({ semester: s, trash: 3 });
      assert.deepEqual(await runTrashJob(env, tools, at('2027-01-01T03:00:00Z')), { action: 'none' });
      assert.equal(state.trash.length, 3);
      assert.equal(state.notices.size, 0);
    }
  });

  it('does nothing before the reminder window', async () => {
    const { state, tools } = fake({ semester, trash: 2 });
    assert.deepEqual(await runTrashJob(env, tools, at('2026-12-16T03:00:00Z')), { action: 'none' });
    assert.equal(state.notices.size, 0);
    assert.equal(state.writes.length, 0);
  });

  it('reminds the active registrar once, 3 days before', async () => {
    const { state, tools } = fake({ semester, trash: 2 });
    const first = await runTrashJob(env, tools, at('2026-12-17T03:00:00Z'));
    assert.deepEqual(first, { action: 'reminded' });
    assert.deepEqual([...state.notices.keys()], ['trash_reminder_2026-12-20_reg1']);
    const notice = state.notices.get('trash_reminder_2026-12-20_reg1');
    assert.equal(notice.toUid, 'reg1');
    assert.equal(notice.kind, 'trash_reminder');
    assert.equal(notice.readAt, null);
    assert.deepEqual(state.writes, [{ reminderFor: '2026-12-20' }]);
    assert.equal(state.trash.length, 2);

    assert.deepEqual(await runTrashJob(env, tools, at('2026-12-18T03:00:00Z')), { action: 'none' });
    assert.deepEqual(await runTrashJob(env, tools, at('2026-12-20T03:00:00Z')), { action: 'none' });
    assert.equal(state.notices.size, 1);
    assert.equal(state.writes.length, 1);
  });

  it('keeps Trash on the end date itself and cleans the day after', async () => {
    const { state, tools } = fake({ semester: { ...semester, reminderFor: '2026-12-20' }, trash: 4 });
    // 2026-12-20 23:30 in Kampala is still the end date.
    assert.deepEqual(await runTrashJob(env, tools, at('2026-12-20T20:30:00Z')), { action: 'none' });
    assert.equal(state.trash.length, 4);
    const done = await runTrashJob(env, tools, at('2026-12-21T03:00:00Z'));
    assert.deepEqual(done, { action: 'cleaned', removed: 4 });
    assert.equal(state.trash.length, 0);
  });

  it('cleans once, tells the registrar, and records it', async () => {
    const { state, tools } = fake({ semester, trash: 3 });
    const done = await runTrashJob(env, tools, at('2026-12-21T03:00:00Z'));
    assert.deepEqual(done, { action: 'cleaned', removed: 3 });
    const notice = state.notices.get('trash_cleaned_2026-12-20_reg1');
    assert.equal(notice.kind, 'trash_cleaned');
    assert.match(notice.body, /3 items/);
    assert.equal(state.semester.cleanedFor, '2026-12-20');

    // Safe to run again, and new Trash waits for the next semester.
    state.trash.push('late1');
    assert.deepEqual(await runTrashJob(env, tools, at('2026-12-22T03:00:00Z')), { action: 'none' });
    assert.deepEqual(state.trash, ['late1']);
    assert.equal(state.notices.size, 1);
  });

  it('touches only Trash, notices and its own markers', async () => {
    const { state, tools } = fake({ semester, trash: 5 });
    await runTrashJob(env, tools, at('2026-12-21T03:00:00Z'));
    assert.ok(state.deleted.length === 5 && state.deleted.every((p) => /^trash\/t\d+$/.test(p)));
    assert.deepEqual(state.writes, [{ cleanedFor: '2026-12-20' }]);
    assert.ok([...state.notices.keys()].every((k) => k.startsWith('trash_')));
  });

  it('a new end date starts a fresh reminder and clean', async () => {
    const { state, tools } = fake({
      semester: { endsOn: '2027-05-30', reminderFor: '2026-12-20', cleanedFor: '2026-12-20' },
      trash: 1,
    });
    assert.deepEqual(await runTrashJob(env, tools, at('2027-01-10T03:00:00Z')), { action: 'none' });
    assert.deepEqual(await runTrashJob(env, tools, at('2027-05-27T03:00:00Z')), { action: 'reminded' });
    assert.deepEqual(await runTrashJob(env, tools, at('2027-05-31T03:00:00Z')), { action: 'cleaned', removed: 1 });
    assert.equal(state.semester.cleanedFor, '2027-05-30');
  });

  it('clears a large Trash in pages of 500', async () => {
    const { state, tools } = fake({ semester, trash: 1200 });
    const done = await runTrashJob(env, tools, at('2026-12-21T03:00:00Z'));
    assert.deepEqual(done, { action: 'cleaned', removed: 1200 });
    assert.equal(state.commits, 3);
  });

  it('carries on next run when one run cannot finish', async () => {
    const { state, tools } = fake({ semester, trash: 500 * 20 + 7 });
    const first = await runTrashJob(env, tools, at('2026-12-21T03:00:00Z'));
    assert.deepEqual(first, { action: 'partial', removed: 10000 });
    assert.equal(state.trash.length, 7);
    assert.equal(state.notices.size, 0);
    assert.equal(state.semester.cleanedFor, undefined);
    const second = await runTrashJob(env, tools, at('2026-12-22T03:00:00Z'));
    assert.deepEqual(second, { action: 'cleaned', removed: 7 });
  });

  it('a failed delete records nothing, so the next run retries', async () => {
    const broken = fake({ semester, trash: 2, failDelete: true });
    await assert.rejects(runTrashJob(env, broken.tools, at('2026-12-21T03:00:00Z')));
    assert.equal(broken.state.notices.size, 0);
    assert.equal(broken.state.semester.cleanedFor, undefined);
    const ok = fake({ semester, trash: 2 });
    assert.equal((await runTrashJob(env, ok.tools, at('2026-12-22T03:00:00Z'))).action, 'cleaned');
  });

  it('still cleans when no registrar is active, without notices', async () => {
    const { state, tools } = fake({ semester, trash: 2, staff: [{ id: 'reg2', role: 'registrar', status: 'suspended' }] });
    assert.deepEqual(await runTrashJob(env, tools, at('2026-12-21T03:00:00Z')), { action: 'cleaned', removed: 2 });
    assert.equal(state.notices.size, 0);
  });

  it('a repeated notice id is not an error', async () => {
    const { state, tools } = fake({ semester, trash: 1 });
    state.notices.set('trash_cleaned_2026-12-20_reg1', { old: true });
    assert.deepEqual(await runTrashJob(env, tools, at('2026-12-21T03:00:00Z')), { action: 'cleaned', removed: 1 });
    assert.deepEqual(state.notices.get('trash_cleaned_2026-12-20_reg1'), { old: true });
  });
});
