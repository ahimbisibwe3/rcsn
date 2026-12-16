// Applying for admission from the Public Space. Applicants have no account:
// starting an application returns a secret token that alone can change that
// draft. Submitting gives a reference number and tells the Registrar. Nothing
// here creates a student record.
//
//   GET    /admissions/intakes                           intakes taking applications
//   POST   /admissions/applications                      form -> {id, token}
//   PUT    /admissions/applications/{id}/photo?name=     (X-Application-Token)
//   POST   /admissions/applications/{id}/documents?name= (X-Application-Token)
//   DELETE /admissions/applications/{id}/documents/{f}   (X-Application-Token)
//   POST   /admissions/applications/{id}/decision       {stage, reason}  Registrar's office
//   PUT    /admissions/applications/{id}/proof?name=     (X-Application-Token)
//                                       the screenshot of the payment message
//   PUT    /admissions/payment-proof?name=  after submitting: new screenshot,
//                          with X-Application-Reference and X-Application-Phone
//   GET    /admissions/applications/{id}/proof           Bursar's and Registrar's offices
//   POST   /admissions/applications/{id}/submit          (X-Application-Token)
//   POST   /admissions/status            {reference, phone} -> {status, ...}
//   POST   /admissions/photo             {reference, phone} -> the applicant's own photo
//   POST   /admissions/applications/{id}/admitted {studentNumber}  Registrar's office
//   Payment endpoints: see admissions_payment.js.
//   GET    /admissions/applications                      Registrar and assistants
//   GET    /admissions/applications/{id}/files           Registrar and assistants
//   GET    /admissions/applications/{id}/files/{f}       Registrar and assistants
//
// Collections, written and read by this Worker only (default-deny blocks apps):
//   admission_applications/{id}
//   admission_submissions/{id}       one submission per application
//   admission_references/{reference} keeps reference numbers unique
//
// Submitting carries the applicant's payment claim; only staff confirm it.

import { HttpError } from './common.js';
import { applicantCopy } from './admissions_copy.js';
import { sameHash } from './device_common.js';
import {
  address, body, json, requireAdmissionsStaff, sha256,
} from './admissions_common.js';
import {
  decidePayment, paymentDetails, paymentFrom, payments, proofFile, reservePayment,
  receiptFor, savePaymentDetails, sendPayment, tellBursars,
} from './admissions_payment.js';
import { countAttempt } from './student_account.js';
import { markAdmitted } from './admissions_admit.js';
import {
  decide, decisionFor, offerTemplate, recordInterview, registerApplicantDevice,
  saveOfferTemplate,
} from './admissions_decision.js';
import { activeWith, tell } from './approval_events.js';
import { applicationFrom, phone } from './admissions_form.js';
import {
  filesProblem, listFiles, removeAllFiles, removeFile, sendFile, storeFile,
} from './admissions_files.js';

// Many phones share one address on mobile networks, so this is generous.
const ADDRESS_LIMIT = 20; // new applications per address per 15 minutes
const PHONE_LIMIT = 3; // new applications per phone per 15 minutes
const UPLOAD_LIMIT = 30; // uploads per application per 15 minutes
const STATUS_LIMIT = 20; // status checks per address per 15 minutes
const DAILY_LIMIT = 300; // new applications from everyone in a day
export const DRAFT_HOURS = 24;
const DRAFTS_PER_RUN = 10;

async function openIntakes(env, tools) {
  const rows = await tools.query(env, '', {
    from: [{ collectionId: 'intakes' }],
    where: {
      fieldFilter: {
        field: { fieldPath: 'admissionOpen' }, op: 'EQUAL', value: { booleanValue: true },
      },
    },
  });
  return rows.filter((i) => !i.uhpabVerified).map((i) => ({ id: i.id, label: i.label ?? i.id }));
}

async function start(request, env, tools) {
  const form = applicationFrom(await body(request));
  await countAttempt(env, tools, `adm_ip_${await address(request)}`, ADDRESS_LIMIT);
  await countAttempt(env, tools, `adm_ph_${form.phone.slice(1)}`, PHONE_LIMIT);
  if (!(await openIntakes(env, tools)).some((i) => i.id === form.intake)) {
    throw new HttpError(409, 'That intake is not taking applications.');
  }
  const day = new Date().toISOString().slice(0, 10);
  if (await tools.increment(env, `claim_attempts/adm_day_${day}`, 'failures', 1) > DAILY_LIMIT) {
    throw new HttpError(429, 'Too many applications today. Try again tomorrow.');
  }
  const id = crypto.randomUUID().replaceAll('-', '');
  const token = `${crypto.randomUUID()}${crypto.randomUUID()}`.replaceAll('-', '');
  const now = new Date();
  await tools.writeDocument(env, `admission_applications/${id}`, {
    ...form,
    status: 'draft',
    tokenHash: await sha256(token),
    createdAt: now,
    // Only drafts have this; the clean-up looks for it.
    draftSince: now,
  });
  return json({ id, token }, 201);
}

async function ownApplication(request, env, tools, id) {
  const record = await tools.read(env, `admission_applications/${id}`);
  const token = request.headers.get('X-Application-Token') || '';
  if (!record || !sameHash(await sha256(token), record.tokenHash)) {
    throw new HttpError(404, 'Application not found. Start again.');
  }
  return record;
}

function mustBeDraft(record) {
  if (record.status !== 'draft') {
    throw new HttpError(409, 'This application has already been submitted.');
  }
}

async function newReference(env, tools, id) {
  const year = new Date().getUTCFullYear();
  for (let i = 0; i < 5; i++) {
    const number = crypto.getRandomValues(new Uint32Array(1))[0] % 1000000;
    const reference = `RCSN-${year}-${String(number).padStart(6, '0')}`;
    if (await tools.createDocument(env, 'admission_references', reference, { applicationId: id })) {
      return reference;
    }
  }
  throw new HttpError(503, 'This service is unavailable. Try again.');
}

async function submit(request, env, tools, id) {
  const record = await ownApplication(request, env, tools, id);
  // A repeat (say after a lost reply) gets the same reference back.
  if (record.status !== 'draft') return json({ reference: record.reference });
  const payment = paymentFrom((await body(request)).payment, { atSchool: true });
  // Mobile money must come with a screenshot of the payment message.
  const problem = filesProblem(await listFiles(env, id), {
    needsProof: payment.method !== 'school',
  });
  if (problem) throw new HttpError(409, problem);
  if (!(await openIntakes(env, tools)).some((i) => i.id === record.intake)) {
    throw new HttpError(409, 'That intake is no longer taking applications.');
  }

  // Before anything is final, so a used transaction ID stops the submit.
  await reservePayment(env, tools, id, payment);

  let lock = await tools.read(env, `admission_submissions/${id}`);
  if (!lock) {
    const reference = await newReference(env, tools, id);
    lock = await tools.createDocument(env, 'admission_submissions', id, { reference })
      ? { reference }
      : await tools.read(env, `admission_submissions/${id}`);
  }
  const { draftSince, ...kept } = record;
  await tools.writeDocument(env, `admission_applications/${id}`, {
    ...kept,
    createdAt: new Date(record.createdAt),
    status: 'submitted',
    paymentStatus: payment.method === 'school' ? 'unpaid' : 'awaiting',
    payment,
    reference: lock.reference,
    submittedAt: new Date(),
  });

  // The application is saved; a failed notice must not fail the applicant.
  try {
    const registrars = await activeWith(env, tools, ['registrar']);
    await tell(env, tools, registrars, (person) => ({
      id: `adm_${id}_${person.id}`,
      kind: 'admission_application',
      title: 'New admission application',
      body: `${record.fullName} applied for the ${record.intake} intake ` +
        `(${lock.reference}).`,
      fromUid: 'system',
      fromName: record.fullName,
      ref: { type: 'admission_application', id },
    }));
  } catch (error) {
    console.error('Admission notice failed', error.message);
  }
  if (payment.method !== 'school') {
    await tellBursars(env, tools, id, { ...record, reference: lock.reference, payment });
  }
  return json({ reference: lock.reference });
}

// The same answer for a wrong reference and a wrong phone number.
async function findByReference(env, tools, given) {
  const reference = typeof given.reference === 'string'
    ? given.reference.trim().toUpperCase() : '';
  const number = phone(given.phone);
  const missing = new HttpError(404, 'No application matches those details.');
  if (!/^RCSN-\d{4}-\d{6}$/.test(reference)) throw missing;
  const pointer = await tools.read(env, `admission_references/${reference}`);
  const record = pointer &&
    await tools.read(env, `admission_applications/${pointer.applicationId}`);
  if (!record || record.reference !== reference || record.phone !== number) throw missing;
  return { id: pointer.applicationId, record };
}

async function status(request, env, tools) {
  const given = await body(request);
  await countAttempt(env, tools, `adm_st_${await address(request)}`, STATUS_LIMIT);
  const { id, record } = await findByReference(env, tools, given);
  return json({
    status: record.status,
    application: await applicantCopy(env, id, record),
    paymentStatus: record.paymentStatus,
    paymentReason: record.paymentStatus === 'rejected' ? record.paymentReason : '',
    intake: record.intake,
    programmes: record.programmes,
    receipt: receiptFor(record),
    ...decisionFor(record),
    interview: record.interview
      ? { result: record.interview.result, note: record.interview.note, date: record.interview.date }
      : null,
    // The student number and letter only once admitted.
    admission: record.admittedNumber && record.offer
      ? { studentNumber: record.admittedNumber, ...record.offer }
      : null,
  });
}

// The applicant's own passport photo, for the copy they print.
async function myPhoto(request, env, tools) {
  const given = await body(request);
  await countAttempt(env, tools, `adm_st_${await address(request)}`, STATUS_LIMIT);
  const { id } = await findByReference(env, tools, given);
  return sendFile(env, id, 'photo');
}

async function submitted(request, env, tools) {
  await requireAdmissionsStaff(request, env, tools);
  const rows = await tools.query(env, '', {
    from: [{ collectionId: 'admission_applications' }],
    where: {
      fieldFilter: {
        field: { fieldPath: 'status' }, op: 'EQUAL', value: { stringValue: 'submitted' },
      },
    },
    limit: 500,
  });
  return json({
    applications: rows
      .map(({ tokenHash, ...row }) => row)
      .sort((a, b) => String(b.submittedAt).localeCompare(String(a.submittedAt))),
  });
}

/** Removes applications started but not submitted within a day. */
export async function cleanDraftApplications(env, tools) {
  const cutoff = new Date(Date.now() - DRAFT_HOURS * 3600 * 1000);
  const drafts = await tools.query(env, '', {
    from: [{ collectionId: 'admission_applications' }],
    where: {
      fieldFilter: {
        field: { fieldPath: 'draftSince' }, op: 'LESS_THAN',
        value: { timestampValue: cutoff.toISOString() },
      },
    },
    limit: DRAFTS_PER_RUN,
  });
  for (const draft of drafts) {
    await removeAllFiles(env, draft.id);
    await tools.deleteDocument(env, `admission_applications/${draft.id}`);
  }
  return drafts.length;
}

// A new screenshot after the first was refused. Found by reference and phone,
// like the payment itself; a confirmed payment needs none.
async function resendProof(request, env, tools) {
  await countAttempt(env, tools, `adm_st_${await address(request)}`, STATUS_LIMIT);
  const { id, record } = await findByReference(env, tools, {
    reference: request.headers.get('X-Application-Reference'),
    phone: request.headers.get('X-Application-Phone'),
  });
  if (record.status !== 'submitted') throw new HttpError(404, 'Application not found.');
  if (record.paymentStatus === 'confirmed') {
    throw new HttpError(409, 'Your payment is already confirmed.');
  }
  await countAttempt(env, tools, `adm_up_${id}`, UPLOAD_LIMIT);
  return json(await storeFile(request, env, id, 'payment'), 201);
}

export async function admissions(request, env, pathname, tools) {
  const only = (method) => {
    if (request.method !== method) throw new HttpError(405, 'Method not allowed.');
  };
  if (pathname === '/admissions/intakes') {
    only('GET');
    return json({ intakes: await openIntakes(env, tools) });
  }
  if (pathname === '/admissions/photo') {
    only('POST');
    return myPhoto(request, env, tools);
  }
  if (pathname === '/admissions/status') {
    only('POST');
    return status(request, env, tools);
  }
  if (pathname === '/admissions/payment-details') {
    if (request.method === 'GET') return paymentDetails(env, tools);
    only('PUT');
    return savePaymentDetails(request, env, tools);
  }
  if (pathname === '/admissions/payment') {
    only('POST');
    const given = await body(request);
    await countAttempt(env, tools, `adm_st_${await address(request)}`, STATUS_LIMIT);
    return sendPayment(env, tools, await findByReference(env, tools, given), given);
  }
  if (pathname === '/admissions/payment-proof') {
    only('PUT');
    return resendProof(request, env, tools);
  }
  if (pathname === '/admissions/payments') {
    only('GET');
    return payments(request, env, tools);
  }
  if (pathname === '/admissions/device') {
    only('POST');
    const given = await body(request);
    await countAttempt(env, tools, `adm_st_${await address(request)}`, STATUS_LIMIT);
    return registerApplicantDevice(env, tools, await findByReference(env, tools, given), given);
  }
  if (pathname === '/admissions/offer-template') {
    if (request.method === 'GET') return offerTemplate(request, env, tools);
    only('PUT');
    return saveOfferTemplate(request, env, tools);
  }
  const interview = pathname.match(/^\/admissions\/applications\/([a-f0-9]{32})\/interview$/);
  if (interview) {
    only('POST');
    return recordInterview(request, env, tools, interview[1]);
  }
  const admitted = pathname.match(/^\/admissions\/applications\/([a-f0-9]{32})\/admitted$/);
  if (admitted) {
    only('POST');
    return markAdmitted(request, env, tools, admitted[1]);
  }
  const decision = pathname.match(/^\/admissions\/applications\/([a-f0-9]{32})\/payment$/);
  if (decision) {
    only('POST');
    return decidePayment(request, env, tools, decision[1]);
  }
  const stage = pathname.match(/^\/admissions\/applications\/([a-f0-9]{32})\/decision$/);
  if (stage) {
    only('POST');
    return decide(request, env, tools, stage[1]);
  }
  if (pathname === '/admissions/applications') {
    if (request.method === 'GET') return submitted(request, env, tools);
    only('POST');
    return start(request, env, tools);
  }
  const match = pathname.match(
    /^\/admissions\/applications\/([a-f0-9]{32})\/(photo|documents|submit|files|proof)(?:\/(photo|payment|doc-[a-f0-9-]{36}\.[a-z]{3,4}))?$/);
  if (!match) throw new HttpError(404, 'Not found.');
  const [, id, part, file] = match;

  if (part === 'files') {
    only('GET');
    await requireAdmissionsStaff(request, env, tools);
    return file ? sendFile(env, id, file) : json({ files: await listFiles(env, id) });
  }
  if (part === 'proof' && !file) {
    if (request.method === 'GET') return proofFile(request, env, tools, id);
    only('PUT');
    mustBeDraft(await ownApplication(request, env, tools, id));
    await countAttempt(env, tools, `adm_up_${id}`, UPLOAD_LIMIT);
    return json(await storeFile(request, env, id, 'payment'), 201);
  }
  if (part === 'submit' && !file) {
    only('POST');
    return submit(request, env, tools, id);
  }
  if (part === 'documents' && file && file !== 'photo' && file !== 'payment') {
    only('DELETE');
    mustBeDraft(await ownApplication(request, env, tools, id));
    await removeFile(env, id, file);
    return new Response(null, { status: 204 });
  }
  if ((part === 'photo' || part === 'documents') && !file) {
    only(part === 'photo' ? 'PUT' : 'POST');
    mustBeDraft(await ownApplication(request, env, tools, id));
    await countAttempt(env, tools, `adm_up_${id}`, UPLOAD_LIMIT);
    return json(await storeFile(request, env, id, part === 'photo' ? 'photo' : 'document'), 201);
  }
  throw new HttpError(404, 'Not found.');
}
