// UHPAB for students, with fee block. POST /uhpab: a signed-in student sends
// no number (it comes from the account's link); a bare number is refused. Files at /files/uhpab/{studentKey}/{docId}/{name}. Registrar
// uploads and deletes; Registrar and Principal level download; a student
// downloads only their own published documents.

import { HttpError } from './common.js';
import { read, query } from './fees.js';
import { accountStudent, studentLink } from './student_session.js';
import { verifyIdTokenClaims } from './token.js';

const READERS = ['principal', 'deputyPrincipal', 'registrar'];

// Same id as StudentNumber.bioKey in the app.
const studentKey = (studentNumber) =>
  studentNumber.includes('/') ? studentNumber.replaceAll('/', '_') : `N_${studentNumber}`;

// Open only if all fees paid or Bursar allows; no record = blocked.
async function isBlocked(env, studentNumber) {
  if ((await read(env, `result_clearance/${studentKey(studentNumber)}`))?.allowed === true) {
    return false;
  }
  const records = await query(env, '', {
    from: [{ collectionId: 'student_fees' }],
    where: { fieldFilter: {
      field: { fieldPath: 'studentNumber' }, op: 'EQUAL', value: { stringValue: studentNumber },
    } },
  });
  return !records.length ||
    !records.every((r) => r.tuition > 0 && r.paid >= r.tuition);
}

// Documents carry their own flag. A mark is published only if its subject is
// in `publishedUnits`, which only the Registrar can add to: the flag inside a
// unit can be written by an assistant, so it is ignored.
const published = (map) =>
  Object.entries(map || {}).filter(([, v]) => v?.published === true);
const publishedMarks = (record) => {
  const ids = new Set(Array.isArray(record?.publishedUnits) ? record.publishedUnits : []);
  return Object.entries(record?.units || {}).filter(([id]) => ids.has(id));
};

// The student behind a Bearer token, for a PIN session that is still live and
// a student who is active now.
async function activeAccount(env, token, denied) {
  const session = await accountStudent(env, token, denied);
  if (session.student.status !== 'active') throw new HttpError(403, denied);
  return session;
}

export async function uhpabResults(request, env) {
  let body;
  try {
    const text = await request.text();
    if (text.length > 1000) throw new Error('too long');
    body = JSON.parse(text);
  } catch {
    throw new HttpError(400, 'Invalid request.');
  }
  const auth = request.headers.get('Authorization') || '';
  if (!auth.startsWith('Bearer ')) throw new HttpError(401, 'Sign in to see your results.');
  // The number comes from the account's link, never from the request.
  const denied = 'You do not have access to these results.';
  const { studentNumber } = await activeAccount(env, auth.slice(7), denied);
  if (!/^[A-Z0-9][A-Z0-9/.\-]{2,29}$/.test(studentNumber)) {
    throw new HttpError(403, denied);
  }

  const record = await read(env, `uhpab_results/${studentKey(studentNumber)}`);
  const units = publishedMarks(record);
  const documents = published(record?.documents);
  // Nothing about the results is sent while they are blocked.
  const blocked = units.length + documents.length > 0 && (await isBlocked(env, studentNumber));
  return Response.json({
    blocked,
    units: blocked ? [] : units.map(([subjectId, u]) => ({
      subjectId, subjectName: u.subjectName, year: u.year, semester: u.semester,
      mark: u.mark,
    })),
    documents: blocked ? [] : documents.map(([id, d]) => ({
      id, name: d.name, title: d.title,
    })),
  }, { headers: { 'Cache-Control': 'no-store' } });
}

function parse(pathname) {
  let parts;
  try {
    parts = pathname.slice('/files/'.length).split('/').map(decodeURIComponent);
  } catch {
    return null;
  }
  const [, owner, docId, name, ...rest] = parts;
  if (
    rest.length ||
    !/^[A-Za-z0-9._-]{1,128}$/.test(owner || '') || owner === '.' || owner === '..' ||
    !/^[A-Za-z0-9_-]{1,128}$/.test(docId || '') ||
    !name || name === '.' || name === '..' || name.length > 200 ||
    /[\/\\\u0000-\u001f]/.test(name)
  ) return null;
  return { key: parts.join('/'), owner, docId, name };
}

export async function uhpabFile(request, env, pathname, tools) {
  const file = parse(pathname);
  if (!file) throw new HttpError(404, 'Not found.');
  if (!['GET', 'PUT', 'DELETE'].includes(request.method)) {
    throw new HttpError(405, 'Method not allowed.');
  }
  const denied = new HttpError(403, 'You do not have access to this file.');
  const auth = request.headers.get('Authorization') || '';

  if (auth.startsWith('Bearer ')) {
    const token = auth.slice(7);
    const claims = await verifyIdTokenClaims(token, env.FIREBASE_PROJECT_ID);
    const uid = claims.sub;

    // A linked account is a student account: it never reaches the staff read
    // below, which a student's token is not allowed to make.
    if (await studentLink(env, uid)) {
      if (request.method !== 'GET') throw denied;
      const { studentNumber, studentKey: key } =
        await activeAccount(env, token, 'You do not have access to this file.');
      return studentDownload(env, tools, file, studentNumber, key);
    }
    const fields = (await tools.getDocument(env, `staff/${uid}`, token))?.fields;
    const role = fields?.status?.stringValue === 'active' ? fields.role?.stringValue : null;
    if (request.method === 'GET') {
      if (!READERS.includes(role)) throw denied;
      return tools.download(env, file);
    }
    if (role !== 'registrar') throw denied;
    if (request.method === 'DELETE') return tools.remove(env, file, { uid, admin: true });
    return tools.upload(request, env, file, { uid });
  }

  throw new HttpError(401, 'Sign in to use files.');
}

// A student's own published document, once their fees allow it.
async function studentDownload(env, tools, file, studentNumber, key) {
  if (key !== file.owner) throw new HttpError(403, 'You do not have access to this file.');
  const record = await read(env, `uhpab_results/${file.owner}`);
  const listed = record?.documents?.[file.docId];
  if (listed?.published !== true || listed.name !== file.name) {
    throw new HttpError(404, 'File not found.');
  }
  if (await isBlocked(env, studentNumber)) {
    throw new HttpError(403, 'Your results are held until your fees are cleared. See the Bursar.');
  }
  return tools.download(env, file);
}
