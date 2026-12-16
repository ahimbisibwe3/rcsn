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
import { address, body, json, requireAdmissionsStaff } from './admissions_common.js';
import { decidePayment, paymentDetails, payments, proofFile, savePaymentDetails, sendPayment } from './admissions_payment.js';
import { countAttempt } from './student_account.js';
import { markAdmitted } from './admissions_admit.js';
import { decide, offerTemplate, recordInterview, registerApplicantDevice, saveOfferTemplate } from './admissions_decision.js';
import { listFiles, removeFile, sendFile, storeFile } from './admissions_files.js';
import { STATUS_LIMIT, UPLOAD_LIMIT, mustBeDraft, openIntakes, ownApplication, start } from './admissions_start.js';
import { findByReference, submit } from './admissions_submit.js';
import { myPhoto, resendProof, status, submitted } from './admissions_status.js';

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

export { DRAFT_HOURS } from './admissions_start.js';
export { cleanDraftApplications } from './admissions_status.js';
