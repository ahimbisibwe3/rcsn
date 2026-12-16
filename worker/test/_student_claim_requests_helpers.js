import { studentKey } from '../src/student_account.js';

const env = { FIREBASE_PROJECT_ID: 'test-project', STUDENT_PIN_KEY: 'test-pin-key' };

const NUMBER = 'ADM-JULY26-DNE-024';

const KEY = studentKey(NUMBER);

const baseDocs = () => ({
  'students/s1': { name: 'Mary Anne Banda', studentNumber: NUMBER, programType: 'dne', status: 'active' },
  [`student_bio/${KEY}`]: { dateOfBirth: '2001-05-14' },
  'staff/reg': { id: 'reg', status: 'active', role: 'registrar', name: 'Registrar' },
  'staff/bur': { id: 'bur', status: 'active', role: 'bursar', name: 'Bursar' },
  'staff/old': { id: 'old', status: 'suspended', role: 'registrar', name: 'Old' },
});

function world(docs = baseDocs()) {
  const store = new Map(Object.entries(docs));
  const state = { who: 'uid-1' };
  const pushes = [];
  const tools = {
    verifyIdTokenClaims: async () => ({ sub: state.who, email: 'mary@example.com', email_verified: true }),
    read: async (_e, path) => store.get(path) ?? null,
    writeDocument: async (_e, path, data) => { store.set(path, data); },
    deleteDocument: async (_e, path) => { store.delete(path); },
    createDocument: async (_e, collection, id, data) => {
      const path = `${collection}/${id}`;
      if (store.has(path)) return false;
      store.set(path, data);
      return true;
    },
    increment: async (_e, path, field, by) => {
      const next = (Number(store.get(path)?.[field]) || 0) + by;
      store.set(path, { [field]: next });
      return next;
    },
    query: async (_e, parent, q) => {
      if (parent.startsWith('/notification_devices')) return [{ id: 'dev1', token: 'fcm-token' }];
      const collection = q.from[0].collectionId;
      const filter = q.where?.fieldFilter;
      return [...store.entries()]
        .filter(([path, doc]) => path.startsWith(`${collection}/`) &&
          (!filter || doc[filter.field.fieldPath] === filter.value.stringValue))
        .map(([path, doc]) => ({ id: path.split('/')[1], ...doc }));
    },
    sendPush: async (_e, token, notice) => {
      pushes.push({ token, notice });
      return { sent: true, invalid: false };
    },
  };
  return { tools, state, store, pushes };
}

const post = (body) => new Request('https://worker.example/student/claim/request', {
  method: 'POST',
  headers: { Authorization: 'Bearer t', 'Content-Type': 'application/json' },
  body: JSON.stringify(body),
});

const get = () => new Request('https://worker.example/x', {
  method: 'GET', headers: { Authorization: 'Bearer t' },
});

const details = { studentNumber: NUMBER, fullNames: 'Mary Banda', dateOfBirth: '2001-05-15' };

export {
  env,
  NUMBER,
  KEY,
  baseDocs,
  world,
  post,
  get,
  details,
};
