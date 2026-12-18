import assert from 'node:assert/strict';
import { generateKeyPairSync } from 'node:crypto';
import { fileURLToPath } from 'node:url';
import { Miniflare, Response as MfResponse } from 'miniflare';
import { encodeFields } from '../src/firestore_values.js';

const { privateKey } = generateKeyPairSync('rsa', { modulusLength: 2048 });
export const doc = (o, name = 'x') => ({ name, fields: encodeFields(o) });

const payment = {
  schoolPay: true, noCash: true, bankName: 'Test Bank', accountName: 'Test School',
  accountNumber: '0000000000',
};
export const published = (extra = {}) => ({
  title: 'January 2027', status: 'published', intro: 'Dear parents', closing: 'Thank you',
  payment, publishedAt: '2026-12-18T08:00:00Z', ...extra,
});
export const block = (label, total) => ({
  programType: 'certificateNursing', label, total,
  lines: [{ name: 'Tuition', amount: total }],
  plan: { startMinimum: 1000, instalments: [{ amount: 500, due: '2027-03-01' }], clearBy: 'before exams' },
  requirements: [{ id: 'r1', name: 'Surgical gloves', quantity: '2 boxes' }],
});

export const RECORD = {
  paymentNumber: 'PN12345', studentNumber: 'JAN26/U028/MCK/001', name: 'Mary Achieng',
  programType: 'certificateNursing', year: 1, semester: 1, tuition: 1000, paid: 400,
};
const BASE = {
  'fee_guardians/PN12345': { names: ['John Okot'] },
  'student_bio/JAN26_U028_MCK_001': {
    dateOfBirth: '2006-03-14', district: 'Gulu', village: 'Pece',
    primarySchool: 'Pece Primary School', secondarySchool: '',
  },
};
// What the mocked Firestore holds; each test sets `store.docs` and `store.circulars`.
export const store = { docs: {}, circulars: [], attempts: {} };
export const reset = (docs = {}, circulars = []) => {
  store.docs = { ...BASE, ...docs }; store.circulars = circulars; store.attempts = {};
};

async function outbound(request) {
  const url = new URL(request.url);
  if (url.hostname === 'oauth2.googleapis.com') {
    return MfResponse.json({ access_token: 'svc', expires_in: 3600 });
  }
  assert.equal(request.headers.get('authorization'), 'Bearer svc');
  const path = decodeURIComponent(url.pathname.split('/documents')[1]);
  if (path === ':commit') {
    const t = (await request.json()).writes[0].transform;
    store.attempts[t.document] = (store.attempts[t.document] || 0) +
      Number(t.fieldTransforms[0].increment.integerValue);
    return MfResponse.json({ writeResults: [{ transformResults: [
      { integerValue: String(store.attempts[t.document]) }] }] });
  }
  if (path.endsWith(':runQuery')) {
    const q = (await request.json()).structuredQuery;
    const from = q.from[0].collectionId;
    if (from === 'circulars') {
      const want = q.where.fieldFilter.value.stringValue; // the status asked for
      return MfResponse.json(store.circulars.filter(([, c]) => c.status === want)
        .map(([id, c]) => ({ document: doc(c, `circulars/${id}`) })));
    }
    const code = q.where.fieldFilter.value.stringValue;
    return MfResponse.json(code === 'PN12345' ? [{ document: doc(RECORD, 'a/PN12345_Y1S1') }] : [{}]);
  }
  const found = store.docs[path.slice(1)];
  return found ? MfResponse.json(doc(found)) : new MfResponse('{}', { status: 404 });
}

export function startWorker() {
  return new Miniflare({
    modules: true,
    modulesRules: [{ type: 'ESModule', include: ['**/*.js'] }],
    scriptPath: fileURLToPath(new URL('../src/index.js', import.meta.url)),
    compatibilityDate: '2026-08-01',
    bindings: {
      FIREBASE_PROJECT_ID: 'school-msa',
      FIREBASE_SERVICE_ACCOUNT: JSON.stringify({
        client_email: 'svc@example.com',
        private_key: privateKey.export({ type: 'pkcs8', format: 'pem' }),
      }),
    },
    outboundService: outbound,
  });
}

export const GOOD = { dateOfBirth: '2006-03-14', address: 'Pece, Gulu' };
export const parent = (answers = GOOD, guardian = 'okot  JOHN', code = 'pn12345') =>
  ({ code, guardian, answers });
