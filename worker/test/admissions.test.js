import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { admissions, cleanDraftApplications } from '../src/admissions.js';
import { applicationFrom, phone } from '../src/admissions_form.js';
import { cleanRejectedApplications } from '../src/admissions_decision.js';

const env = () => {
  const objects = new Map();
  return {
    FIREBASE_PROJECT_ID: 'test-project',
    objects,
    BUCKET: {
      put: async (key, bytes, options) => { objects.set(key, { bytes, ...options }); },
      delete: async (key) => { objects.delete(key); },
      list: async ({ prefix }) => ({
        objects: [...objects].filter(([key]) => key.startsWith(prefix)).map(([key, o]) =>
          ({ key, size: o.bytes.length, customMetadata: o.customMetadata })),
      }),
      get: async (key) => {
        const o = objects.get(key);
        return o && {
          body: o.bytes, size: o.bytes.length, customMetadata: o.customMetadata,
          writeHttpMetadata: (h) => h.set('Content-Type', o.httpMetadata.contentType),
        };
      },
    },
  };
};

function world() {
  const store = new Map(Object.entries({
    'intakes/JULY27': { label: 'JULY27', admissionOpen: true, uhpabVerified: false },
    'intakes/JAN27': { label: 'JAN27', admissionOpen: false, uhpabVerified: false },
    'staff/reg': { id: 'reg', status: 'active', role: 'registrar' },
    'staff/bur': { id: 'bur', status: 'active', role: 'bursar' },
    'staff/sec': { id: 'sec', status: 'active', role: 'staffMember', roles: ['registrarAssistant'] },
  }));
  const state = { who: 'reg' };
  const pushes = [];
  const tools = {
    verifyIdToken: async () => state.who,
    read: async (_e, path) => store.get(path) ?? null,
    writeDocument: async (_e, path, data) => { store.set(path, data); },
    deleteDocument: async (_e, path) => { store.delete(path); },
    mergeDocument: async (_e, path, data) => { store.set(path, { ...store.get(path), ...data }); },
    createDocument: async (_e, collection, id, data) => {
      if (store.has(`${collection}/${id}`)) return false;
      store.set(`${collection}/${id}`, data);
      return true;
    },
    increment: async (_e, path, field, by) => {
      const next = (Number(store.get(path)?.[field]) || 0) + by;
      store.set(path, { [field]: next });
      return next;
    },
    query: async (_e, parent, q) => {
      if (parent.startsWith('/notification_devices')) return [];
      if (parent.startsWith('/admission_applications/')) {
        const prefix = `${parent.slice(1)}/${q.from[0].collectionId}/`;
        return [...store].filter(([path]) => path.startsWith(prefix))
          .map(([path, doc]) => ({ id: path.split('/').pop(), ...doc }));
      }
      const collection = q.from[0].collectionId;
      const filter = q.where?.fieldFilter;
      return [...store]
        .filter(([path]) => path.startsWith(`${collection}/`))
        .filter(([, doc]) => {
          if (!filter) return true;
          const value = doc[filter.field.fieldPath];
          if (filter.op === 'LESS_THAN') {
            return value !== undefined && value < new Date(filter.value.timestampValue);
          }
          return value === (filter.value.stringValue ?? filter.value.booleanValue);
        })
        .map(([path, doc]) => ({ id: path.split('/')[1], ...doc }));
    },
    sendPush: async (_e, token, notice) => { pushes.push({ token, notice }); return { sent: true }; },
  };
  const bucket = env();
  const call = async (method, path, { json, bytes, token, staff, headers: extra } = {}) => {
    const headers = { ...extra };
    if (token) headers['X-Application-Token'] = token;
    if (staff) { headers.Authorization = 'Bearer t'; state.who = staff; }
    const url = new URL(`https://worker.example${path}`);
    const request = new Request(url, {
      method, headers, body: json ? JSON.stringify(json) : bytes,
    });
    return admissions(request, bucket, url.pathname, tools);
  };
  return { store, tools, env: bucket, call, pushes };
}

const form = (changes = {}) => ({
  intake: 'JULY27',
  programmes: ['certificateNursing', 'diplomaDirectNursing'],
  fullName: 'Test Applicant',
  gender: 'female',
  dateOfBirth: '2005-03-14',
  phone: '0700 000001',
  sponsorName: 'Test Sponsor',
  sponsorPhone: '+256700000002',
  previousSchool: 'Test School',
  indexNumber: 'u0000/001',
  grades: ['Biology', 'Chemistry', 'Physics', 'Mathematics', 'English']
    .map((subject) => ({ subject, grade: 'B' })),
  consent: true,
  ...changes,
});

const letter = {
  semester: 'Semester 1, July 2027',
  className: 'Year 1 Direct Nursing',
  startDate: '2027-08-02',
  subjects: ['Anatomy', 'Nursing fundamentals'],
  requirements: 'Bring two passport photos and a mattress.',
  schoolInfo: 'Reporting time is 8am.',
};
const JPG = new Uint8Array([0xff, 0xd8, 0xff, 0xe0, 1]);
const PDF = new Uint8Array([0x25, 0x50, 0x44, 0x46, 1]);
const PNG = new Uint8Array([0x89, 0x50, 0x4e, 0x47, 1]);
const fails = (status) => (error) => error.status === status;

async function draft(w) {
  return (await w.call('POST', '/admissions/applications', { json: form() })).json();
}
async function attach(w, { id, token }) {
  const base = `/admissions/applications/${id}`;
  await w.call('PUT', `${base}/photo?name=me.jpg`, { bytes: JPG, token });
  await w.call('PUT', `${base}/proof?name=payment.png`, { bytes: PNG, token });
  return (await w.call('POST', `${base}/documents?name=uce.pdf`, { bytes: PDF, token })).json();
}
const submit = (w, { id, token }, payment = { method: 'school' }) =>
  w.call('POST', `/admissions/applications/${id}/submit`, { token, json: { payment } });

describe('Admission form checks', () => {
  it('normalises phone numbers and rejects wrong lengths', () => {
    assert.equal(phone('0700 000001'), '+256700000001');
    for (const wrong of ['07553268552', '+2567000000', '12345']) {
      assert.throws(() => phone(wrong), fails(400));
    }
  });

  it('rejects impossible dates and ages, missing grades and no consent', () => {
    const today = new Date().toISOString().slice(0, 10);
    for (const changes of [
      { dateOfBirth: today }, { dateOfBirth: '2005-02-30' }, { grades: [] },
      { consent: false }, { programmes: [] }, { fullName: 'One' },
    ]) {
      assert.throws(() => applicationFrom(form(changes)), fails(400));
    }
  });
});

describe('Applying for admission', () => {
  it('offers only open intakes', async () => {
    const w = world();
    const res = await w.call('GET', '/admissions/intakes');
    assert.deepEqual((await res.json()).intakes, [{ id: 'JULY27', label: 'JULY27' }]);
    await assert.rejects(
      w.call('POST', '/admissions/applications', { json: form({ intake: 'JAN27' }) }),
      fails(409));
  });

  it('needs the photo and a document, then tells the Registrar once', async () => {
    const w = world();
    const app = await draft(w);
    await assert.rejects(submit(w, app), fails(409));
    await attach(w, app);
    const { reference } = await (await submit(w, app)).json();
    assert.match(reference, /^RCSN-\d{4}-\d{6}$/);
    assert.equal((await (await submit(w, app)).json()).reference, reference);
    const record = w.store.get(`admission_applications/${app.id}`);
    assert.equal(record.status, 'submitted');
    assert.equal(record.paymentStatus, 'unpaid');
    assert.equal(record.draftSince, undefined);
    const notices = [...w.store].filter(([p]) => p.startsWith('notices/'));
    assert.deepEqual(notices.map(([, n]) => n.toUid), ['reg']);
  });

  it('lets only the token holder change a draft, and nobody after submitting', async () => {
    const w = world();
    const app = await draft(w);
    const path = `/admissions/applications/${app.id}/photo?name=me.jpg`;
    await assert.rejects(w.call('PUT', path, { bytes: JPG, token: 'guess' }), fails(404));
    await attach(w, app);
    await submit(w, app);
    await assert.rejects(w.call('PUT', path, { bytes: JPG, token: app.token }), fails(409));
  });

  it('refuses disguised and oversized files', async () => {
    const w = world();
    const { id, token } = await draft(w);
    const base = `/admissions/applications/${id}/documents`;
    await assert.rejects(
      w.call('POST', `${base}?name=a.pdf`, { bytes: JPG, token }), fails(415));
    await assert.rejects(
      w.call('POST', `${base}?name=a.exe`, { bytes: PDF, token }), fails(415));
    const big = new Uint8Array(3 * 1024 * 1024 + 1);
    big.set(PDF);
    await assert.rejects(
      w.call('POST', `${base}?name=a.pdf`, { bytes: big, token }), fails(413));
  });

  it('limits repeat applications from one phone', async () => {
    const w = world();
    for (let i = 0; i < 3; i++) await draft(w);
    await assert.rejects(draft(w), fails(429));
  });

  it('shows status only with the matching phone number', async () => {
    const w = world();
    const app = await draft(w);
    await attach(w, app);
    const { reference } = await (await submit(w, app)).json();
    const check = (number) =>
      w.call('POST', '/admissions/status', { json: { reference, phone: number } });
    const shown = await (await check('0700000001')).json();
    assert.equal(shown.status, 'submitted');
    assert.equal(shown.application.fullName, 'Test Applicant');
    assert.equal(shown.application.documents, 1);
    assert.equal(shown.application.tokenHash, undefined);
    await assert.rejects(check('0700000009'), fails(404));
  });

  it('gives an applicant their own photo, and only theirs', async () => {
    const w = world();
    const app = await draft(w);
    await attach(w, app);
    const { reference } = await (await submit(w, app)).json();
    const get = (number) =>
      w.call('POST', '/admissions/photo', { json: { reference, phone: number } });
    const mine = await get('0700000001');
    assert.equal(mine.status, 200);
    assert.ok((await mine.arrayBuffer()).byteLength > 0);
    await assert.rejects(get('0700000009'), fails(404));
  });

  it('shows applications and files to the Registrar’s office only', async () => {
    const w = world();
    const app = await draft(w);
    const document = await attach(w, app);
    await submit(w, app);
    for (const staff of ['reg', 'sec']) {
      const res = await w.call('GET', '/admissions/applications', { staff });
      const [row] = (await res.json()).applications;
      assert.equal(row.fullName, 'Test Applicant');
      assert.equal(row.tokenHash, undefined);
    }
    const list = `/admissions/applications/${app.id}/files`;
    const { files } = await (await w.call('GET', list, { staff: 'sec' })).json();
    assert.deepEqual(files.map((f) => f.name).sort(), ['me.jpg', 'payment.png', 'uce.pdf']);
    await assert.rejects(w.call('GET', list, { staff: 'bur' }), fails(403));
    const file = `${list}/${document.file}`;
    assert.equal((await w.call('GET', file, { staff: 'reg' })).status, 200);
    for (const path of [file, '/admissions/applications']) {
      await assert.rejects(w.call('GET', path, { staff: 'bur' }), fails(403));
    }
  });

  it('notes the student an application became, once', async () => {
    const w = world();
    const app = await draft(w);
    await attach(w, app);
    await submit(w, app);
    w.store.set('students/s1', { studentNumber: 'ADM-1' });
    w.store.set('students/s2', { studentNumber: 'ADM-2' });
    await w.call('POST', `/admissions/applications/${app.id}/interview`,
      { json: { result: 'passed' }, staff: 'reg' });
    const admit = (studentNumber, staff = 'reg') => w.call('POST',
      `/admissions/applications/${app.id}/admitted`,
      { json: { studentNumber, offer: letter }, staff });
    await assert.rejects(admit('ADM-1', 'bur'), fails(403));
    await assert.rejects(admit('ADM-9'), fails(409));
    await admit('adm-1', 'sec');
    await admit('ADM-1');
    await assert.rejects(admit('ADM-2'), fails(409));
    assert.equal(
      w.store.get(`admission_applications/${app.id}`).admittedNumber, 'ADM-1');
  });

  it('cleans up day-old drafts and their files, not submitted ones', async () => {
    const w = world();
    const old = await draft(w);
    await attach(w, old);
    w.store.get(`admission_applications/${old.id}`).draftSince = new Date(0);
    const fresh = await draft(w);
    assert.equal(await cleanDraftApplications(w.env, w.tools), 1);
    assert.equal(w.store.has(`admission_applications/${old.id}`), false);
    assert.equal(w.store.has(`admission_applications/${fresh.id}`), true);
    assert.equal(w.env.objects.size, 0);
  });
});

describe('Interview and admission letter', () => {
  const ready = async (w) => {
    const app = await draft(w);
    await attach(w, app);
    const { reference } = await (await submit(w, app)).json();
    w.store.set('students/s1', { studentNumber: 'ADM-1' });
    return { app, reference, base: `/admissions/applications/${app.id}` };
  };
  const status = async (w, reference) => (await w.call('POST', '/admissions/status',
    { json: { reference, phone: '0700000001' } })).json();
  const register = (w, reference, token = 'x'.repeat(40)) => w.call('POST', '/admissions/device',
    { json: { reference, phone: '0700000001', token } });

  it('lets only the Registrar\'s office record the interview', async () => {
    const w = world();
    const { base } = await ready(w);
    await assert.rejects(w.call('POST', `${base}/interview`,
      { json: { result: 'passed' }, staff: 'bur' }), fails(403));
    await assert.rejects(w.call('POST', `${base}/interview`,
      { json: { result: 'maybe' }, staff: 'reg' }), fails(400));
    await assert.rejects(w.call('POST', `${base}/interview`,
      { json: { result: 'not_admitted' }, staff: 'reg' }), fails(400)); // needs a reason
    assert.equal((await w.call('POST', `${base}/interview`,
      { json: { result: 'passed', date: '2027-07-20' }, staff: 'sec' })).status, 200);
  });

  it('refuses to admit before a passed interview, then keeps the letter', async () => {
    const w = world();
    const { app, base, reference } = await ready(w);
    const admit = (json = { studentNumber: 'ADM-1', offer: letter }) =>
      w.call('POST', `${base}/admitted`, { json, staff: 'reg' });
    await assert.rejects(admit(), fails(409));
    await w.call('POST', `${base}/interview`,
      { json: { result: 'not_admitted', note: 'Did not attend' }, staff: 'reg' });
    await assert.rejects(admit(), fails(409));
    assert.equal((await status(w, reference)).admission, null);
    await w.call('POST', `${base}/interview`, { json: { result: 'passed' }, staff: 'reg' });
    await assert.rejects(admit({ studentNumber: 'ADM-1' }), fails(400)); // no letter
    await assert.rejects(admit({ studentNumber: 'ADM-1', offer: { ...letter, subjects: [] } }),
      fails(400));
    await admit();
    await admit({ studentNumber: 'ADM-1' }); // a retry keeps the saved letter
    const seen = await status(w, reference);
    assert.equal(seen.interview.result, 'passed');
    assert.equal(seen.admission.studentNumber, 'ADM-1');
    assert.equal(seen.admission.className, 'Year 1 Direct Nursing');
    assert.deepEqual(seen.admission.subjects, ['Anatomy', 'Nursing fundamentals']);
    assert.equal(w.store.get(`admission_applications/${app.id}`).offer.startDate, '2027-08-02');
  });

  it('shows the applicant nothing about a letter before admission', async () => {
    const w = world();
    const { reference } = await ready(w);
    const seen = await status(w, reference);
    assert.equal(seen.interview, null);
    assert.equal(seen.admission, null);
  });

  it('pushes a hidden-text notice to the applicant\'s phone, once per change', async () => {
    const w = world();
    const { base, reference } = await ready(w);
    assert.equal((await register(w, reference)).status, 200);
    await register(w, reference); // the same phone twice is one device
    await w.call('POST', `${base}/interview`, { json: { result: 'passed' }, staff: 'reg' });
    await w.call('POST', `${base}/interview`, { json: { result: 'passed' }, staff: 'reg' });
    assert.equal(w.pushes.length, 1);
    assert.equal(w.pushes[0].notice.sensitive, true);
    assert.doesNotMatch(JSON.stringify(w.pushes[0].notice), /passed|admitted/i);
    await w.call('POST', `${base}/admitted`,
      { json: { studentNumber: 'ADM-1', offer: letter }, staff: 'reg' });
    assert.equal(w.pushes.length, 2);
  });

  it('only registers a phone for the right reference and number', async () => {
    const w = world();
    const { reference } = await ready(w);
    await assert.rejects(w.call('POST', '/admissions/device',
      { json: { reference, phone: '0700000009', token: 'x'.repeat(40) } }), fails(404));
    await assert.rejects(register(w, reference, 'short'), fails(400));
  });

  it('keeps one wording template the Registrar\'s office can change', async () => {
    const w = world();
    const put = (staff) => w.call('PUT', '/admissions/offer-template', {
      json: { requirements: 'Bring a torch.', schoolInfo: 'Fees are due in week 1.' }, staff });
    await assert.rejects(put('bur'), fails(403));
    await put('sec');
    const got = await (await w.call('GET', '/admissions/offer-template', { staff: 'reg' })).json();
    assert.equal(got.requirements, 'Bring a torch.');
    await assert.rejects(w.call('GET', '/admissions/offer-template', { staff: 'bur' }), fails(403));
  });
});

const momo = (changes = {}) =>
  ({ method: 'mtn', payerPhone: '0700000003', transactionId: 'tx 1234567', ...changes });

async function paidClaim(w, payment = momo()) {
  const app = await draft(w);
  await attach(w, app);
  const { reference } = await (await submit(w, app, payment)).json();
  return { ...app, reference };
}
const decide = (w, app, json, staff = 'bur') =>
  w.call('POST', `/admissions/applications/${app.id}/payment`, { json, staff });
const statusOf = async (w, app) => (await w.call('POST', '/admissions/status',
  { json: { reference: app.reference, phone: '0700000001' } })).json();

describe('Application fee', () => {
  it('waits for the Bursar, and gives a receipt only once confirmed', async () => {
    const w = world();
    const app = await paidClaim(w);
    let now = await statusOf(w, app);
    assert.equal(now.paymentStatus, 'awaiting');
    assert.equal(now.receipt, null);
    const confirm = { decision: 'confirm', transactionId: 'TX1234567' };
    for (const staff of ['reg', 'sec']) {
      await assert.rejects(decide(w, app, confirm, staff), fails(403));
    }
    await decide(w, app, confirm);
    now = await statusOf(w, app);
    assert.equal(now.paymentStatus, 'confirmed');
    assert.equal(now.receipt.amount, 50000);
    assert.equal(now.receipt.transactionId, 'TX1234567');
    await assert.rejects(decide(w, app, confirm), fails(409));
  });

  it('refuses a transaction ID another application used', async () => {
    const w = world();
    await paidClaim(w);
    const other = await draft(w);
    await attach(w, other);
    await assert.rejects(submit(w, other, momo()), fails(409));
    assert.equal(w.store.get(`admission_applications/${other.id}`).status, 'draft');
  });

  it('lets a rejected applicant send it again, and frees the old ID', async () => {
    const w = world();
    const app = await paidClaim(w);
    await assert.rejects(
      decide(w, app, { decision: 'reject', transactionId: 'TX1234567' }), fails(400));
    await decide(w, app,
      { decision: 'reject', transactionId: 'TX1234567', reason: 'Not received' });
    assert.equal((await statusOf(w, app)).paymentReason, 'Not received');
    assert.equal(w.store.has('admission_transactions/mtn_TX1234567'), false);
    await w.call('PUT', '/admissions/payment-proof?name=again.png', {
      bytes: PNG,
      headers: { 'X-Application-Reference': app.reference, 'X-Application-Phone': '0700000001' },
    });
    await w.call('POST', '/admissions/payment', {
      json: { reference: app.reference, phone: '0700000001',
        ...momo({ transactionId: 'TX7654321' }) },
    });
    assert.equal((await statusOf(w, app)).paymentStatus, 'awaiting');
    // The Bursar was looking at the old ID.
    await assert.rejects(
      decide(w, app, { decision: 'confirm', transactionId: 'TX1234567' }), fails(409));
  });

  it('lets the Bursar record cash paid at the school', async () => {
    const w = world();
    const app = await paidClaim(w, { method: 'school' });
    assert.equal((await statusOf(w, app)).paymentStatus, 'unpaid');
    await decide(w, app, { decision: 'confirm', transactionId: '' });
    assert.equal((await statusOf(w, app)).receipt.method, 'school');
  });

  it('records cash after a rejected transaction', async () => {
    const w = world();
    const app = await paidClaim(w);
    await decide(w, app,
      { decision: 'reject', transactionId: 'TX1234567', reason: 'Not received' });
    await decide(w, app, { decision: 'cash' });
    const now = await statusOf(w, app);
    assert.equal(now.paymentStatus, 'confirmed');
    assert.equal(now.receipt.method, 'school');
  });

  it('shows payments to the Bursar’s office without the documents’ details', async () => {
    const w = world();
    await paidClaim(w);
    const res = await w.call('GET', '/admissions/payments', { staff: 'bur' });
    const [row] = (await res.json()).payments;
    assert.equal(row.payment.transactionId, 'TX1234567');
    assert.equal(row.nationalId, undefined);
    assert.equal(row.grades, undefined);
    await assert.rejects(
      w.call('GET', '/admissions/payments', { staff: 'sec' }), fails(403));
  });

  it('has the Bursar set the numbers to pay to', async () => {
    const w = world();
    const methods = [{ method: 'mtn', number: '0700000004', name: 'Test School' }];
    await assert.rejects(w.call('PUT', '/admissions/payment-details',
      { json: { methods }, staff: 'reg' }), fails(403));
    await w.call('PUT', '/admissions/payment-details', { json: { methods }, staff: 'bur' });
    const shown = await (await w.call('GET', '/admissions/payment-details')).json();
    assert.equal(shown.amount, 50000);
    assert.equal(shown.methods[0].number, '+256700000004');
  });
});

describe('Payment screenshot', () => {
  const noProof = async (w) => {
    const app = await draft(w);
    const base = `/admissions/applications/${app.id}`;
    await w.call('PUT', `${base}/photo?name=me.jpg`, { bytes: JPG, token: app.token });
    await w.call('POST', `${base}/documents?name=uce.pdf`, { bytes: PDF, token: app.token });
    return { app, base };
  };

  it('is needed to submit a mobile money payment, not a payment at school', async () => {
    const w = world();
    const { app, base } = await noProof(w);
    await assert.rejects(submit(w, app, momo()), fails(409));
    assert.equal(w.store.has('admission_transactions/mtn_TX1234567'), false);
    await submit(w, app, { method: 'school' });
    assert.equal(w.store.get(`admission_applications/${app.id}`).status, 'submitted');
  });

  it('must be a real JPG or PNG picture, and replaces the last one', async () => {
    const w = world();
    const { app, base } = await noProof(w);
    for (const [name, bytes, status] of [
      ['pay.pdf', PDF, 415], ['pay.png', JPG, 415], ['pay.exe', PNG, 415],
    ]) {
      await assert.rejects(
        w.call('PUT', `${base}/proof?name=${name}`, { bytes, token: app.token }), fails(status));
    }
    await assert.rejects(w.call('PUT', `${base}/proof?name=pay.png`,
      { bytes: new Uint8Array(4 * 1024 * 1024).fill(0x89), token: app.token }), fails(413));
    await w.call('PUT', `${base}/proof?name=one.png`, { bytes: PNG, token: app.token });
    await w.call('PUT', `${base}/proof?name=two.png`, { bytes: PNG, token: app.token });
    const files = (await (await w.call('GET', `${base}/files`, { staff: 'reg' })).json()).files;
    assert.equal(files.filter((f) => f.file === 'payment').length, 1);
    assert.equal(files.find((f) => f.file === 'payment').name, 'two.png');
    // It is not counted among the academic documents.
    assert.equal(files.filter((f) => f.file.startsWith('doc-')).length, 1);
  });

  it('only the token holder adds one, and only while the application is a draft', async () => {
    const w = world();
    const { app, base } = await noProof(w);
    await assert.rejects(
      w.call('PUT', `${base}/proof?name=p.png`, { bytes: PNG, token: 'wrong' }), fails(404));
    await assert.rejects(w.call('PUT', `${base}/proof?name=p.png`, { bytes: PNG }), fails(404));
    await w.call('PUT', `${base}/proof?name=p.png`, { bytes: PNG, token: app.token });
    await submit(w, app, momo());
    await assert.rejects(
      w.call('PUT', `${base}/proof?name=q.png`, { bytes: PNG, token: app.token }), fails(409));
  });

  it('is shown to the Bursar’s and Registrar’s offices only', async () => {
    const w = world();
    const app = await paidClaim(w);
    const url = `/admissions/applications/${app.id}/proof`;
    for (const staff of ['bur', 'reg', 'sec']) {
      const res = await w.call('GET', url, { staff });
      assert.equal(res.status, 200);
      assert.equal(res.headers.get('Cache-Control'), 'private, no-store');
    }
    await assert.rejects(w.call('GET', url), fails(401));
    w.store.set('staff/cook', { id: 'cook', status: 'active', role: 'staffMember', roles: [] });
    await assert.rejects(w.call('GET', url, { staff: 'cook' }), fails(403));
    // Not by applicants, and not through the Registrar's file list for the Bursar.
    await assert.rejects(
      w.call('GET', `/admissions/applications/${app.id}/files/payment`, { staff: 'bur' }), fails(403));
  });

  it('is removed when the Bursar refuses the payment, and a new one is needed', async () => {
    const w = world();
    const app = await paidClaim(w);
    await decide(w, app,
      { decision: 'reject', transactionId: 'TX1234567', reason: 'Not received' });
    assert.equal(w.env.objects.has(`admissions/${app.id}/payment`), false);
    const resend = { json: { reference: app.reference, phone: '0700000001',
      ...momo({ transactionId: 'TX7654321' }) } };
    await assert.rejects(w.call('POST', '/admissions/payment', resend), fails(409));
    assert.equal(w.store.has('admission_transactions/mtn_TX7654321'), false);
    const headers = { 'X-Application-Reference': app.reference, 'X-Application-Phone': '0700000001' };
    await w.call('PUT', '/admissions/payment-proof?name=new.png', { bytes: PNG, headers });
    await w.call('POST', '/admissions/payment', resend);
    assert.equal((await statusOf(w, app)).paymentStatus, 'awaiting');
    assert.equal(w.env.objects.get(`admissions/${app.id}/payment`).customMetadata.name, 'new.png');
  });

  it('is sent again only by the applicant, and not once the payment is confirmed', async () => {
    const w = world();
    const app = await paidClaim(w);
    const mine = { 'X-Application-Reference': app.reference, 'X-Application-Phone': '0700000001' };
    const wrong = { ...mine, 'X-Application-Phone': '0700000099' };
    await assert.rejects(
      w.call('PUT', '/admissions/payment-proof?name=x.png', { bytes: PNG, headers: wrong }), fails(404));
    await assert.rejects(
      w.call('PUT', '/admissions/payment-proof?name=x.pdf', { bytes: PDF, headers: mine }), fails(415));
    await decide(w, app, { decision: 'confirm', transactionId: 'TX1234567' });
    await assert.rejects(
      w.call('PUT', '/admissions/payment-proof?name=x.png', { bytes: PNG, headers: mine }), fails(409));
  });

  it('is deleted with an abandoned draft', async () => {
    const w = world();
    const { app } = await noProof(w);
    await w.call('PUT', `/admissions/applications/${app.id}/proof?name=p.png`, { bytes: PNG, token: app.token });
    w.store.get(`admission_applications/${app.id}`).draftSince = new Date(Date.now() - 25 * 3600 * 1000);
    await cleanDraftApplications(w.env, w.tools);
    assert.equal([...w.env.objects.keys()].some((k) => k.startsWith(`admissions/${app.id}/`)), false);
  });
});

describe('Registrar decisions', () => {
  const stageTo = (w, app, json, staff = 'reg') =>
    w.call('POST', `/admissions/applications/${app.id}/decision`, { json, staff });
  // Admission needs a passed interview and the letter; the interview itself is
  // covered under "Interview and admission letter".
  const admit = (w, app, studentNumber = 'ADM-1', staff = 'reg') => {
    const row = w.store.get(`admission_applications/${app.id}`);
    if (row && !row.interview) row.interview = { result: 'passed' };
    return w.call('POST', `/admissions/applications/${app.id}/admitted`,
      { json: { studentNumber, offer: letter }, staff });
  };
  const withStudent = (w) => w.store.set('students/s1', { studentNumber: 'ADM-1' });

  it('starts as new, and the Registrar’s office marks it contacted', async () => {
    const w = world();
    const app = await paidClaim(w);
    assert.equal((await statusOf(w, app)).stage, 'new');
    await stageTo(w, app, { stage: 'contacted' });
    assert.equal((await statusOf(w, app)).stage, 'contacted');
    await stageTo(w, app, { stage: 'new' }, 'sec');
    assert.equal((await statusOf(w, app)).stage, 'new');
    const record = w.store.get(`admission_applications/${app.id}`);
    assert.equal(record.stageBy, 'sec');
  });

  it('is for the Registrar’s office only, on a real submitted application', async () => {
    const w = world();
    const app = await paidClaim(w);
    for (const staff of ['bur']) {
      await assert.rejects(stageTo(w, app, { stage: 'contacted' }, staff), fails(403));
    }
    w.store.set('staff/cook', { id: 'cook', status: 'active', role: 'staffMember', roles: [] });
    await assert.rejects(stageTo(w, app, { stage: 'contacted' }, 'cook'), fails(403));
    await assert.rejects(
      w.call('POST', `/admissions/applications/${app.id}/decision`, { json: { stage: 'contacted' } }),
      fails(401));
    await assert.rejects(stageTo(w, { id: 'a'.repeat(32) }, { stage: 'contacted' }), fails(404));
    const unsent = await draft(w);
    await assert.rejects(stageTo(w, unsent, { stage: 'contacted' }), fails(404));
    await assert.rejects(stageTo(w, app, { stage: 'admitted' }), fails(400));
    await assert.rejects(stageTo(w, app, { stage: 'rejected' }), fails(400));
    assert.equal((await statusOf(w, app)).stage, 'new');
  });

  it('a rejection needs a reason, which the applicant sees', async () => {
    const w = world();
    const app = await paidClaim(w);
    for (const reason of [undefined, '', ' ab ', 'x'.repeat(201), 42]) {
      await assert.rejects(stageTo(w, app, { stage: 'rejected', reason }), fails(400));
    }
    await stageTo(w, app, { stage: 'rejected', reason: '  Does not meet the entry grades  ' });
    const now = await statusOf(w, app);
    assert.equal(now.stage, 'rejected');
    assert.equal(now.reason, 'Does not meet the entry grades');
    assert.ok(w.store.get(`admission_applications/${app.id}`).rejectedAt instanceof Date);
  });

  it('a rejection can be reopened, and the reason goes with it', async () => {
    const w = world();
    const app = await paidClaim(w);
    await stageTo(w, app, { stage: 'rejected', reason: 'Incomplete documents' });
    await stageTo(w, app, { stage: 'contacted' });
    const now = await statusOf(w, app);
    assert.equal(now.stage, 'contacted');
    assert.equal(now.reason, '');
    const record = w.store.get(`admission_applications/${app.id}`);
    assert.equal(record.rejectedAt, null);
    assert.equal(record.rejectionReason, '');
  });

  it('an admitted applicant is told so, with the number; the decision is then final', async () => {
    const w = world();
    const app = await paidClaim(w);
    withStudent(w);
    await admit(w, app);
    const now = await statusOf(w, app);
    assert.equal(now.stage, 'admitted');
    assert.equal(now.admittedNumber, 'ADM-1');
    assert.equal(now.reason, '');
    await assert.rejects(stageTo(w, app, { stage: 'rejected', reason: 'Changed our mind' }), fails(409));
    await assert.rejects(stageTo(w, app, { stage: 'new' }), fails(409));
  });

  it('a rejected application is reopened before it can be admitted', async () => {
    const w = world();
    const app = await paidClaim(w);
    withStudent(w);
    await stageTo(w, app, { stage: 'rejected', reason: 'Incomplete documents' });
    await assert.rejects(admit(w, app), fails(409));
    await stageTo(w, app, { stage: 'new' });
    await admit(w, app);
    assert.equal((await statusOf(w, app)).stage, 'admitted');
  });

  it('applicants see nobody else’s stage, and no number before admission', async () => {
    const w = world();
    const app = await paidClaim(w);
    const before = await statusOf(w, app);
    assert.equal(before.admittedNumber, '');
    const wrong = await w.call('POST', '/admissions/status',
      { json: { reference: app.reference, phone: '0700000099' } }).catch((e) => e);
    assert.equal(wrong.status, 404);
  });

  it('removes applications rejected over a year ago, with their files, and nothing else', async () => {
    const w = world();
    // One applicant after another from the same address and phone.
    const claim = () => {
      for (const key of [...w.store.keys()]) {
        if (key.startsWith('claim_attempts/')) w.store.delete(key);
      }
      return paidClaim(w, { method: 'school' });
    };
    const old = await claim();
    const recent = await claim();
    const reopened = await claim();
    const contacted = await claim();
    const admitted = await claim();
    withStudent(w);
    await stageTo(w, old, { stage: 'rejected', reason: 'Incomplete documents' });
    await stageTo(w, recent, { stage: 'rejected', reason: 'Incomplete documents' });
    await stageTo(w, reopened, { stage: 'rejected', reason: 'Incomplete documents' });
    await stageTo(w, reopened, { stage: 'new' });
    await stageTo(w, contacted, { stage: 'contacted' });
    await admit(w, admitted);
    const longAgo = new Date(Date.now() - 366 * 24 * 3600 * 1000);
    for (const app of [old, reopened, contacted, admitted]) {
      const record = w.store.get(`admission_applications/${app.id}`);
      record.rejectedAt = app === old ? longAgo : record.rejectedAt;
      record.submittedAt = longAgo;
    }
    // Even a stale clock on a record that is not rejected removes nothing.
    w.store.get(`admission_applications/${contacted.id}`).rejectedAt = longAgo;
    w.store.get(`admission_applications/${admitted.id}`).rejectedAt = longAgo;
    assert.equal(await cleanRejectedApplications(w.env, w.tools), 1);
    assert.equal(w.store.has(`admission_applications/${old.id}`), false);
    assert.equal([...w.env.objects.keys()].some((k) => k.startsWith(`admissions/${old.id}/`)), false);
    for (const app of [recent, reopened, contacted, admitted]) {
      assert.equal(w.store.has(`admission_applications/${app.id}`), true);
      assert.equal([...w.env.objects.keys()].some((k) => k.startsWith(`admissions/${app.id}/`)), true);
    }
  });

  it('keeps the transaction ID of a removed application, so it cannot be reused', async () => {
    const w = world();
    const app = await paidClaim(w);
    await stageTo(w, app, { stage: 'rejected', reason: 'Incomplete documents' });
    w.store.get(`admission_applications/${app.id}`).rejectedAt = new Date(0);
    assert.equal(await cleanRejectedApplications(w.env, w.tools), 1);
    assert.equal(w.store.has('admission_transactions/mtn_TX1234567'), true);
  });
});
