// An applicant's passport photo and academic documents, under
// admissions/{applicationId}/ in the private bucket. What is stored there is
// the record of what was attached: there is no second list to drift from it.

import { HttpError } from './common.js';

const MB = 1024 * 1024;
export const PHOTO_MAX = 5 * MB;
export const DOCUMENT_MAX = 3 * MB;
export const PROOF_MAX = 3 * MB;
export const DOCUMENTS_TOTAL_MAX = 6 * MB;
export const DOCUMENTS_MAX = 6;

const TYPES = {
  jpg: 'image/jpeg', jpeg: 'image/jpeg', png: 'image/png',
  heic: 'image/heic', pdf: 'application/pdf',
};

// The first bytes must agree with the extension, so a file cannot pose as
// another kind.
function looksLike(ext, b) {
  const at = (offset, ...values) => values.every((v, i) => b[offset + i] === v);
  if (ext === 'jpg' || ext === 'jpeg') return at(0, 0xff, 0xd8, 0xff);
  if (ext === 'png') return at(0, 0x89, 0x50, 0x4e, 0x47);
  if (ext === 'pdf') return at(0, 0x25, 0x50, 0x44, 0x46);
  return at(4, 0x66, 0x74, 0x79, 0x70); // heic: "ftyp"
}

const prefix = (id) => `admissions/${id}/`;

export async function listFiles(env, id) {
  const { objects } = await env.BUCKET.list({
    prefix: prefix(id), include: ['customMetadata'],
  });
  return objects.map((o) => ({
    file: o.key.slice(prefix(id).length),
    name: o.customMetadata?.name ?? '',
    size: o.size,
  }));
}

export const isPhoto = (f) => f.file === 'photo';
// The screenshot of the payment message; one file, kept apart from the documents.
export const isProof = (f) => f.file === 'payment';
export const isDocument = (f) => !isPhoto(f) && !isProof(f);

/** True once a payment screenshot is attached. */
export async function hasProof(env, id) {
  return (await listFiles(env, id)).some(isProof);
}

/**
 * Why these files cannot be submitted, or null. A payment by mobile money
 * ([needsProof]) must come with a screenshot of the payment message.
 */
export function filesProblem(files, { needsProof = false } = {}) {
  const documents = files.filter(isDocument);
  if (!files.some(isPhoto)) return 'Attach your passport photo.';
  if (needsProof && !files.some(isProof)) {
    return 'Attach a screenshot of your payment message.';
  }
  if (documents.length === 0) return 'Attach your academic documents.';
  if (documents.length > DOCUMENTS_MAX) return `Attach at most ${DOCUMENTS_MAX} documents.`;
  if (documents.reduce((sum, f) => sum + f.size, 0) > DOCUMENTS_TOTAL_MAX) {
    return 'Your documents are more than 6 MB together.';
  }
  return null;
}

// Reads the body, stopping as soon as it passes [limit], so a request that
// hides its size cannot make the Worker hold a huge upload. Null: too large.
async function readCapped(request, limit) {
  if (!request.body) return new Uint8Array(0);
  const reader = request.body.getReader();
  const chunks = [];
  let total = 0;
  for (;;) {
    const { done, value } = await reader.read();
    if (done) break;
    total += value.length;
    if (total > limit) {
      await reader.cancel();
      return null;
    }
    chunks.push(value);
  }
  const out = new Uint8Array(total);
  let at = 0;
  for (const c of chunks) {
    out.set(c, at);
    at += c.length;
  }
  return out;
}

/**
 * [kind] is "photo" or "payment" (each replaces the last one) or "document".
 */
export async function storeFile(request, env, id, kind) {
  const given = new URL(request.url).searchParams.get('name') || '';
  const ext = given.includes('.') ? given.split('.').pop().toLowerCase() : '';
  const single = kind === 'photo' || kind === 'payment';
  const allowed = single ? ['jpg', 'jpeg', 'png'] : Object.keys(TYPES);
  if (!allowed.includes(ext) || given.length > 200 || /[\u0000-\u001f]/.test(given)) {
    throw new HttpError(415, kind === 'photo'
      ? 'The photo must be a JPG or PNG picture.'
      : kind === 'payment'
        ? 'The payment screenshot must be a JPG or PNG picture.'
        : 'Documents must be a photo (JPG, PNG, HEIC) or a PDF.');
  }
  const limit = kind === 'photo' ? PHOTO_MAX : kind === 'payment' ? PROOF_MAX : DOCUMENT_MAX;
  const tooLarge = new HttpError(413, `The file is larger than ${limit / MB} MB.`);
  if (Number(request.headers.get('Content-Length')) > limit) throw tooLarge;
  const bytes = await readCapped(request, limit);
  if (!bytes) throw tooLarge;
  if (bytes.length === 0) throw new HttpError(411, 'The file is empty.');
  if (!looksLike(ext, bytes)) throw new HttpError(415, 'This file is not what its name says.');

  if (kind === 'document') {
    const documents = (await listFiles(env, id)).filter(isDocument);
    const total = documents.reduce((sum, f) => sum + f.size, bytes.length);
    if (documents.length >= DOCUMENTS_MAX || total > DOCUMENTS_TOTAL_MAX) {
      throw new HttpError(413, 'You can attach up to 6 documents, 6 MB together.');
    }
  }
  const file = single ? kind : `doc-${crypto.randomUUID()}.${ext}`;
  await env.BUCKET.put(prefix(id) + file, bytes, {
    httpMetadata: { contentType: TYPES[ext] },
    customMetadata: { name: given },
  });
  return { file, name: given, size: bytes.length };
}

export const removeFile = (env, id, file) => env.BUCKET.delete(prefix(id) + file);

export async function removeAllFiles(env, id) {
  for (const f of await listFiles(env, id)) await removeFile(env, id, f.file);
}

export async function sendFile(env, id, file) {
  const object = await env.BUCKET.get(prefix(id) + file);
  if (!object) throw new HttpError(404, 'File not found.');
  const headers = new Headers();
  object.writeHttpMetadata(headers);
  headers.set('Content-Length', String(object.size));
  headers.set('Cache-Control', 'private, no-store');
  headers.set('X-Content-Type-Options', 'nosniff');
  const name = object.customMetadata?.name || file;
  headers.set('Content-Disposition', `attachment; filename*=UTF-8''${encodeURIComponent(name)}`);
  return new Response(object.body, { headers });
}
