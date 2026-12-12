// Students use their own account on the file, UHPAB and fee paths: Bearer
// token, a link written by the claim, and a live PIN session (`pinUntil`).
// The number comes from the link, never from the request. A linked account is
// read with the service account only: no read is made with a student's token,
// so the rules are never asked to refuse one.
import { describe, it, before, after, beforeEach } from 'node:test';
import assert from 'node:assert/strict';
import { generateKeyPairSync, createSign } from 'node:crypto';
import { fileURLToPath } from 'node:url';
import { Miniflare, Response as MfResponse } from 'miniflare';

const PROJECT = 'school-msa';
const signing = generateKeyPairSync('rsa', { modulusLength: 2048 });
const service = generateKeyPairSync('rsa', { modulusLength: 2048 });
const enc = (o) => Buffer.from(JSON.stringify(o)).toString('base64url');
const NOW = () => Math.floor(Date.now() / 1000);
function token(sub, claims = {}) {
  const now = NOW();
  const body = `${enc({ alg: 'RS256', kid: 'k1' })}.${enc({
    sub, aud: PROJECT, iss: `https://securetoken.google.com/${PROJECT}`,
    iat: now, exp: now + 3600, ...claims,
  })}`;
  return `${body}.${createSign('RSA-SHA256').update(body).sign(signing.privateKey).toString('base64url')}`;
}
// A student with a live PIN session by default.
const pinned = (uid, claims = {}) => ({
  Authorization: `Bearer ${token(uid, { pinUntil: NOW() + 3600, ...claims })}`,
});

const value = (v) => typeof v === 'number' ? { integerValue: String(v) }
  : typeof v === 'boolean' ? { booleanValue: v }
  : Array.isArray(v) ? { arrayValue: { values: v.map(value) } }
  : typeof v === 'object' ? { mapValue: { fields: encodeFields(v) } }
  : { stringValue: v };
const encodeFields = (o) => Object.fromEntries(Object.entries(o).map(([k, v]) => [k, value(v)]));
const doc = (o, name = 'x') => ({ name, fields: encodeFields(o) });

const num = (n) => `JAN26/U028/CCN/${n}`;
const key = (n) => `JAN26_U028_CCN_${n}`;
const student = (n, status = 'active', programType = 'certificateNursing') =>
  ({ studentNumber: num(n), status, programType });

let docs; // path -> record
let students; // id -> record
let fees; // studentNumber -> rows
let userTokenReads; // Firestore reads made with anything but the service account
let attempts;

const link = (id, n) => ({ studentId: id, studentNumber: num(n), studentKey: key(n) });

async function outbound(request) {
  const url = new URL(request.url);
  if (url.hostname === 'www.googleapis.com') {
    return MfResponse.json({ keys: [{ ...signing.publicKey.export({ format: 'jwk' }), kid: 'k1' }] });
  }
  if (url.hostname === 'oauth2.googleapis.com') {
    return MfResponse.json({ access_token: 'svc', expires_in: 3600 });
  }
  const path = decodeURIComponent(url.pathname.split('/documents')[1]);
  if (request.headers.get('authorization') !== 'Bearer svc') userTokenReads.push(path);
  if (path === ':commit') {
    const t = (await request.json()).writes[0].transform;
    attempts[t.document] = (attempts[t.document] || 0) +
      Number(t.fieldTransforms[0].increment.integerValue);
    return MfResponse.json({ writeResults: [{ transformResults: [value(attempts[t.document])] }] });
  }
  if (path.endsWith(':runQuery')) {
    const q = (await request.json()).structuredQuery;
    const collection = q.from[0].collectionId;
    const wanted = q.where?.fieldFilter?.value?.stringValue;
    if (collection === 'students') {
      const id = Object.keys(students).find((i) => students[i].studentNumber === wanted);
      return MfResponse.json(id ? [{ document: doc(students[id], `x/${id}`) }] : [{}]);
    }
    if (collection === 'payments') {
      return MfResponse.json([{ document: doc({ amount: 400, method: 'bank', reference: 'R1' }) }]);
    }
    if (collection === 'student_fees') {
      const field = q.where.fieldFilter.field.fieldPath;
      const rows = (fees || []).filter((r) => r[field] === wanted);
      return MfResponse.json(rows.length
        ? rows.map((r, i) => ({ document: doc(r, `x/${wanted}_${i}`) })) : [{}]);
    }
    return MfResponse.json([{}]);
  }
  const found = docs[path.slice(1)];
  return found ? MfResponse.json(doc(found)) : new MfResponse('{}', { status: 404 });
}

let mf;
before(() => {
  mf = new Miniflare({
    modules: true,
    modulesRules: [{ type: 'ESModule', include: ['**/*.js'] }],
    scriptPath: fileURLToPath(new URL('../src/index.js', import.meta.url)),
    compatibilityDate: '2026-08-01',
    r2Buckets: ['BUCKET'],
    bindings: {
      FIREBASE_PROJECT_ID: PROJECT,
      FIREBASE_SERVICE_ACCOUNT: JSON.stringify({
        client_email: 'svc@example.com',
        private_key: service.privateKey.export({ type: 'pkcs8', format: 'pem' }),
      }),
    },
    outboundService: outbound,
  });
});
after(() => mf.dispose());

beforeEach(async () => {
  userTokenReads = [];
  attempts = {};
  students = {
    id1: student('001'),
    id2: student('002', 'active', 'certificateMidwifery'),
    id3: student('003', 'suspended'),
    id4: student('004', 'retake'),
    id5: student('005', 'pushedBack'),
    id6: student('006', 'graduated'),
  };
  fees = [
    { paymentNumber: 'PN1001', studentNumber: num('001'), name: 'Mary Achieng',
      programType: 'certificateNursing', year: 1, semester: 1, tuition: 1000, paid: 1000 },
    { paymentNumber: 'PN1002', studentNumber: num('002'), name: 'Ruth Akello',
      programType: 'certificateMidwifery', year: 1, semester: 1, tuition: 1000, paid: 1000 },
    { paymentNumber: 'PN1006', studentNumber: num('006'), name: 'Grace Auma',
      programType: 'certificateNursing', year: 1, semester: 1, tuition: 1000, paid: 200 },
  ];
  docs = {
    'staff/reg': { role: 'registrar', status: 'active' },
    'subjects/anatomy': { programType: 'certificateNursing' },
    'student_links/s1': link('id1', '001'),
    'student_links/s2': link('id2', '002'),
    'student_links/s3': link('id3', '003'),
    'student_links/s4': link('id4', '004'),
    'student_links/s5': link('id5', '005'),
    'student_links/s6': link('id6', '006'),
    'student_links/ghost': link('nope', '099'),
    [`uhpab_results/${key('001')}`]: {
      units: { u1: { subjectName: 'CN 111 Anatomy', year: 1, semester: 1, mark: 61 } },
      publishedUnits: ['u1'],
      documents: {
        d1: { name: 'slip.pdf', title: 'Slip', published: true },
        d2: { name: 'draft.pdf', title: 'Draft', published: false },
      },
    },
    [`uhpab_results/${key('002')}`]: {
      units: { u1: { subjectName: 'CM 111', year: 1, semester: 1, mark: 70 } },
      publishedUnits: ['u1'], documents: {},
    },
  };
  for (const [id, record] of Object.entries(students)) docs[`students/${id}`] = record;
  const bucket = await mf.getR2Bucket('BUCKET');
  await bucket.put('subjects/anatomy/content/a.pdf', 'notes');
  await bucket.put(`uhpab/${key('001')}/d1/slip.pdf`, 'slip');
  await bucket.put(`uhpab/${key('001')}/d2/draft.pdf`, 'draft');
});

const send = async (pathname, init) => fetch(new URL(pathname, await mf.ready), init);
const status = async (pathname, init) => {
  const res = await send(pathname, init);
  await res.arrayBuffer();
  return res.status;
};
const FILE = '/files/subjects/anatomy/content/a.pdf';
const post = (pathname, headers, body) =>
  send(pathname, { method: 'POST', headers, body: JSON.stringify(body) });

describe('student Bearer: subject files', () => {
  it('lets a linked student with a PIN session download', async () => {
    assert.equal(await status(FILE, { headers: pinned('s1') }), 200);
  });
  it('reads a linked student with the service account only', async () => {
    await status(FILE, { headers: pinned('s1') });
    assert.deepEqual(userTokenReads, []);
  });
  it('allows retake and pushed-back students', async () => {
    for (const uid of ['s4', 's5']) {
      assert.equal(await status(FILE, { headers: pinned(uid) }), 200, uid);
    }
  });
  it('refuses a missing, expired or malformed PIN session', async () => {
    const plain = { Authorization: `Bearer ${token('s1')}` };
    assert.equal(await status(FILE, { headers: plain }), 403);
    assert.equal(await status(FILE, { headers: pinned('s1', { pinUntil: NOW() - 5 }) }), 403);
    assert.equal(await status(FILE, { headers: pinned('s1', { pinUntil: 'soon' }) }), 403);
    assert.equal(await status(FILE, { headers: pinned('s1', { pinUntil: 0 }) }), 403);
    assert.deepEqual(userTokenReads, []);
  });
  it('tells the app to ask for the PIN', async () => {
    const res = await send(FILE, { headers: { Authorization: `Bearer ${token('s1')}` } });
    assert.equal((await res.json()).error, 'Enter your PIN to continue.');
  });
  it('refuses an unverified email', async () => {
    assert.equal(await status(FILE, { headers: pinned('s1', { email_verified: false }) }), 403);
  });
  it('refuses suspended and graduated students, and other programmes', async () => {
    for (const uid of ['s3', 's6', 's2']) {
      assert.equal(await status(FILE, { headers: pinned(uid) }), 403, uid);
    }
  });
  it('refuses a link whose student record is gone', async () => {
    assert.equal(await status(FILE, { headers: pinned('ghost') }), 403);
  });
  it('refuses writes', async () => {
    assert.equal(await status(FILE, { method: 'DELETE', headers: pinned('s1') }), 403);
    assert.equal(await status('/files/subjects/anatomy/content/b.pdf',
      { method: 'PUT', headers: pinned('s1'), body: 'x' }), 403);
  });
  it('ignores a typed student number when signed in', async () => {
    // s2 is midwifery; the header names a nursing student. The link decides.
    assert.equal(await status(FILE,
      { headers: { ...pinned('s2'), 'X-Student-Number': num('001') } }), 403);
  });
  it('gives no access to an account with no link and no staff or tutor record', async () => {
    assert.equal(await status(FILE, { headers: pinned('stranger') }), 403);
  });
  it('rejects a forged token', async () => {
    assert.equal(await status(FILE, { headers: { Authorization: 'Bearer junk' } }), 401);
  });
  it('still lets the registrar through, reading staff records as the caller', async () => {
    assert.equal(await status(FILE, { headers: { Authorization: `Bearer ${token('reg')}` } }), 200);
    // Proves the guard above can see a read made with the caller's own token.
    assert.deepEqual(userTokenReads, ['/staff/reg']);
  });
  it('stops at once when the Registrar unlinks the student', async () => {
    delete docs['student_links/s1'];
    assert.equal(await status(FILE, { headers: pinned('s1') }), 403);
  });
});

describe('student Bearer: UHPAB results', () => {
  const results = (headers, body = {}) => post('/uhpab', headers, body);

  it('returns the signed-in student\u2019s own published results', async () => {
    const res = await results(pinned('s1'));
    assert.equal(res.status, 200);
    const body = await res.json();
    assert.equal(body.blocked, false);
    assert.deepEqual(body.units.map((u) => [u.subjectId, u.mark]), [['u1', 61]]);
    assert.deepEqual(body.documents.map((d) => d.id), ['d1']);
    assert.deepEqual(userTokenReads, []);
  });
  it('ignores a typed number: another student\u2019s results never come back', async () => {
    const res = await results(pinned('s1'), { studentNumber: num('002') });
    assert.deepEqual((await res.json()).units.map((u) => u.mark), [61]);
  });
  it('refuses with no PIN session, no link or a student who is not active', async () => {
    assert.equal((await results({ Authorization: `Bearer ${token('s1')}` })).status, 403);
    assert.equal((await results(pinned('stranger'))).status, 403);
    for (const uid of ['s3', 's4', 's5', 's6']) {
      assert.equal((await results(pinned(uid))).status, 403, uid);
    }
  });
  it('holds results while fees are unpaid', async () => {
    fees[0].paid = 100;
    const body = await (await results(pinned('s1'))).json();
    assert.equal(body.blocked, true);
    assert.deepEqual(body.units, []);
  });
  it('rejects a forged token', async () => {
    assert.equal((await results({ Authorization: 'Bearer junk' })).status, 401);
  });
});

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
