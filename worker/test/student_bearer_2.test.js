import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import {
  token,
  pinned,
  num,
  key,
  student,
  docs,
  fees,
  userTokenReads,
  link,
  status,
  post,
} from './_student_bearer_helpers.js';

describe('student Bearer: UHPAB files', () => {
  const file = (path, headers, method = 'GET') =>
    status(`/files/uhpab/${path}`, { method, headers });

  it('lets a student download their own published document', async () => {
    assert.equal(await file(`${key('001')}/d1/slip.pdf`, pinned('s1')), 200);
    assert.deepEqual(userTokenReads, []);
  });
  it('refuses another student\u2019s folder, unpublished files and wrong names', async () => {
    assert.equal(await file(`${key('001')}/d1/slip.pdf`, pinned('s2')), 403);
    assert.equal(await file(`${key('001')}/d2/draft.pdf`, pinned('s1')), 404);
    assert.equal(await file(`${key('001')}/d1/other.pdf`, pinned('s1')), 404);
  });
  it('refuses with no PIN session, writes, or a student who is not active', async () => {
    assert.equal(await file(`${key('001')}/d1/slip.pdf`,
      { Authorization: `Bearer ${token('s1')}` }), 403);
    assert.equal(await file(`${key('001')}/d1/slip.pdf`, pinned('s1'), 'DELETE'), 403);
    assert.equal(await file(`${key('001')}/d1/slip.pdf`, pinned('s3')), 403);
  });
  it('holds the file while fees are unpaid', async () => {
    fees[0].paid = 100;
    assert.equal(await file(`${key('001')}/d1/slip.pdf`, pinned('s1')), 403);
  });
  it('still lets the registrar download', async () => {
    assert.equal(await file(`${key('001')}/d1/slip.pdf`,
      { Authorization: `Bearer ${token('reg')}` }), 200);
  });
});

describe('student Bearer: fees', () => {
  const ask = (headers, body) => post('/fees', headers, body);

  it('returns the signed-in student\u2019s own fees', async () => {
    const res = await ask(pinned('s1'), { code: 'PN1001' });
    assert.equal(res.status, 200);
    const body = await res.json();
    assert.equal(body.records[0].studentNumber, num('001'));
    assert.deepEqual(userTokenReads, []);
  });
  it('refuses a payment code that belongs to another student', async () => {
    assert.equal((await ask(pinned('s1'), { code: 'PN1002' })).status, 403);
  });
  it('ignores a typed student number', async () => {
    assert.equal((await ask(pinned('s1'),
      { code: 'PN1002', studentNumber: num('002') })).status, 403);
    assert.equal((await ask(pinned('s1'),
      { code: 'PN1001', studentNumber: num('002') })).status, 200);
  });
  it('serves a student who has graduated and still owes fees', async () => {
    assert.equal((await ask(pinned('s6'), { code: 'PN1006' })).status, 200);
  });
  it('refuses with no PIN session, no link or a forged token', async () => {
    assert.equal((await ask({ Authorization: `Bearer ${token('s1')}` }, { code: 'PN1001' })).status, 403);
    assert.equal((await ask(pinned('stranger'), { code: 'PN1001' })).status, 403);
    assert.equal((await ask({ Authorization: 'Bearer junk' }, { code: 'PN1001' })).status, 401);
  });
  it('allows five lookups a day per student, matches and misses alike', async () => {
    for (let i = 0; i < 3; i += 1) assert.equal((await ask(pinned('s1'), { code: 'PN1001' })).status, 200);
    for (let i = 0; i < 2; i += 1) assert.equal((await ask(pinned('s1'), { code: 'PN1002' })).status, 403);
    assert.equal((await ask(pinned('s1'), { code: 'PN1001' })).status, 429);
    assert.equal((await ask(pinned('s1'), { code: 'PN1002' })).status, 429);
  });
  it('gives each student their own five', async () => {
    for (let i = 0; i < 6; i += 1) await ask(pinned('s1'), { code: 'PN1001' });
    assert.equal((await ask(pinned('s1'), { code: 'PN1001' })).status, 429);
    assert.equal((await ask(pinned('s2'), { code: 'PN1002' })).status, 200);
  });
  it('shares the five with parents asking about the same student', async () => {
    docs['fee_guardians/PN1001'] = { names: ['John Okot'] };
    docs[`student_bio/${key('001')}`] = { dateOfBirth: '2006-03-14' };
    const parent = () => ask({}, {
      code: 'PN1001', guardian: 'John Okot',
      answers: { dateOfBirth: '2006-03-14', studentName: 'Mary Achieng' },
    });
    for (let i = 0; i < 3; i += 1) assert.equal((await parent()).status, 200);
    for (let i = 0; i < 2; i += 1) assert.equal((await ask(pinned('s1'), { code: 'PN1001' })).status, 200);
    assert.equal((await ask(pinned('s1'), { code: 'PN1001' })).status, 429);
    assert.equal((await parent()).status, 429);
  });
  it('keeps the parent check for people with no account', async () => {
    docs['fee_guardians/PN1001'] = { names: ['John Okot'] };
    docs[`student_bio/${key('001')}`] = { dateOfBirth: '2006-03-14' };
    const res = await ask({}, {
      code: 'PN1001', guardian: 'John Okot',
      answers: { dateOfBirth: '2006-03-14', studentName: 'Mary Achieng' },
    });
    assert.equal(res.status, 200);
  });
});
