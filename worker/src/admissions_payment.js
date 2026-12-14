// The application fee, paid by hand: the applicant sends mobile money (or pays
// at the school) and the Bursar confirms it arrived. Nothing the applicant
// sends can mark a payment as received; a payment provider's confirmation
// would later go through markPaid, like the Bursar's.
//
//   GET  /admissions/payment-details                   the fee and where to pay
//   PUT  /admissions/payment-details    {methods}      Bursar
//   POST /admissions/payment  {reference, phone, method, payerPhone,
//                              transactionId}          send or correct it
//   GET  /admissions/payments                          Bursar and assistants
//   POST /admissions/applications/{id}/payment
//        {decision: confirm|reject|cash, transactionId, reason}      Bursar
//        "cash" records money paid at the school instead.
//
// paymentStatus: unpaid (paying at the school), awaiting, confirmed, rejected.
// admission_transactions/{method}_{id} stops one transaction being used twice.

import { HttpError } from './common.js';
import { activeWith, tell } from './approval_events.js';
import { body, holds, json, staffCaller } from './admissions_common.js';
import { hasProof, removeFile, sendFile } from './admissions_files.js';
import { phone } from './admissions_form.js';

export const APPLICATION_FEE = 50000; // UGX
const NETWORKS = ['mtn', 'airtel'];

const requireBursar = (request, env, tools) => staffCaller(
  request, env, tools, (s) => s.role === 'bursar',
  'Only the Bursar can do this.');

/** The applicant's claim: {method} and, for mobile money, what to check. */
export function paymentFrom(value, { atSchool = false } = {}) {
  if (atSchool && value?.method === 'school') return { method: 'school' };
  if (!NETWORKS.includes(value?.method)) {
    throw new HttpError(400, 'Choose how you paid.');
  }
  const transactionId = typeof value.transactionId === 'string'
    ? value.transactionId.replace(/\s/g, '').toUpperCase() : '';
  if (!/^[A-Z0-9][A-Z0-9.-]{5,39}$/.test(transactionId)) {
    throw new HttpError(400, 'Enter the transaction ID from your payment message.');
  }
  return {
    method: value.method,
    payerPhone: phone(value.payerPhone, 'paying phone number'),
    transactionId,
  };
}

const transactionPath = (p) => `admission_transactions/${p.method}_${p.transactionId}`;

export async function reservePayment(env, tools, id, payment) {
  if (payment.method === 'school') return;
  const [collection, key] = transactionPath(payment).split('/');
  if (await tools.createDocument(env, collection, key, { applicationId: id })) return;
  if ((await tools.read(env, transactionPath(payment)))?.applicationId === id) return;
  throw new HttpError(409,
    'That transaction ID has already been used. Check it or contact the school.');
}

// The record is already saved, so a failed notice is only logged.
async function notify(env, tools, role, noticeId, record, id, title, text) {
  try {
    await tell(env, tools, await activeWith(env, tools, [role]), (person) => ({
      id: `${noticeId}_${person.id}`,
      kind: 'admission_application',
      title,
      body: text,
      fromUid: 'system',
      fromName: record.fullName,
      ref: { type: 'admission_application', id },
    }));
  } catch (error) {
    console.error('Admission notice failed', error.message);
  }
}

export const tellBursars = (env, tools, id, record) => notify(
  env, tools, 'bursar', `admpay_${id}_${record.payment.transactionId}`, record, id,
  'Application fee to confirm',
  `${record.fullName} (${record.reference}) says they paid by ` +
    `${record.payment.method.toUpperCase()}, ID ${record.payment.transactionId}.`);

export async function sendPayment(env, tools, { id, record }, given) {
  if (record.paymentStatus === 'confirmed') {
    throw new HttpError(409, 'Your payment is already confirmed.');
  }
  const payment = paymentFrom(given);
  // The screenshot comes first, so an ID is never held for a payment with none.
  if (!(await hasProof(env, id))) {
    throw new HttpError(409, 'Attach a screenshot of your payment message first.');
  }
  await reservePayment(env, tools, id, payment);
  const old = record.payment;
  await tools.mergeDocument(env, `admission_applications/${id}`, {
    payment, paymentStatus: 'awaiting', paymentReason: '',
  });
  if (old?.transactionId && transactionPath(old) !== transactionPath(payment)) {
    await tools.deleteDocument(env, transactionPath(old));
  }
  await tellBursars(env, tools, id, { ...record, payment });
  return json({ paymentStatus: 'awaiting' });
}

// Only a confirmed payment has a receipt.
export function receiptFor(record) {
  if (record.paymentStatus !== 'confirmed') return null;
  return {
    reference: record.reference,
    fullName: record.fullName,
    amount: record.amountPaid,
    method: record.payment.method,
    transactionId: record.payment.transactionId ?? '',
    confirmedAt: record.paymentDecidedAt,
  };
}

async function markPaid(env, tools, id, record, by) {
  await tools.mergeDocument(env, `admission_applications/${id}`, {
    paymentStatus: 'confirmed',
    paymentReason: '',
    amountPaid: APPLICATION_FEE,
    paymentDecidedBy: by,
    paymentDecidedAt: new Date(),
  });
  await notify(env, tools, 'registrar', `admpaid_${id}`, record, id,
    'Application fee confirmed',
    `${record.fullName} (${record.reference}) has paid the application fee.`);
}

export async function decidePayment(request, env, tools, id) {
  const bursar = await requireBursar(request, env, tools);
  const given = await body(request);
  if (!['confirm', 'reject', 'cash'].includes(given.decision)) {
    throw new HttpError(400, 'Choose to confirm or reject.');
  }
  const record = await tools.read(env, `admission_applications/${id}`);
  if (record?.status !== 'submitted') throw new HttpError(404, 'Application not found.');
  if (record.paymentStatus === 'confirmed') {
    throw new HttpError(409, 'This payment is already confirmed.');
  }
  if (given.decision === 'cash') {
    await tools.mergeDocument(env, `admission_applications/${id}`,
      { payment: { method: 'school' } });
    if (record.paymentStatus === 'awaiting') {
      await tools.deleteDocument(env, transactionPath(record.payment));
    }
    await markPaid(env, tools, id, record, bursar.uid);
    return json({ paymentStatus: 'confirmed' });
  }
  // The applicant may have corrected it since the Bursar's list was loaded.
  if ((given.transactionId ?? '') !== (record.payment.transactionId ?? '')) {
    throw new HttpError(409, 'The payment details changed. Refresh the list.');
  }
  if (given.decision === 'confirm') {
    // A rejected one must be sent again first, so its ID is reserved.
    if (record.paymentStatus === 'rejected') {
      throw new HttpError(409, 'The applicant must send the payment again.');
    }
    await markPaid(env, tools, id, record, bursar.uid);
    return json({ paymentStatus: 'confirmed' });
  }
  if (record.paymentStatus !== 'awaiting') {
    throw new HttpError(409, 'There is no payment waiting to be checked.');
  }
  const reason = typeof given.reason === 'string' ? given.reason.trim() : '';
  if (reason.length < 2 || reason.length > 200) {
    throw new HttpError(400, 'Give a short reason (2 to 200 characters).');
  }
  await tools.mergeDocument(env, `admission_applications/${id}`, {
    paymentStatus: 'rejected',
    paymentReason: reason,
    paymentDecidedBy: bursar.uid,
    paymentDecidedAt: new Date(),
  });
  await tools.deleteDocument(env, transactionPath(record.payment));
  // The refused screenshot goes; the applicant must send a new one.
  await removeFile(env, id, 'payment');
  return json({ paymentStatus: 'rejected' });
}

/** The payment screenshot, for the Bursar's and the Registrar's offices. */
export async function proofFile(request, env, tools, id) {
  await staffCaller(request, env, tools,
    (s) => s.role === 'bursar' || s.role === 'registrar' ||
      holds(s, 'bursarAssistant') || holds(s, 'registrarAssistant'),
    'Only the Bursar’s or Registrar’s office can see payment screenshots.');
  const record = await tools.read(env, `admission_applications/${id}`);
  if (record?.status !== 'submitted') throw new HttpError(404, 'Application not found.');
  return sendFile(env, id, 'payment');
}

export async function payments(request, env, tools) {
  await staffCaller(request, env, tools,
    (s) => s.role === 'bursar' || holds(s, 'bursarAssistant'),
    'Only the Bursar’s office can see payments.');
  const rows = await tools.query(env, '', {
    from: [{ collectionId: 'admission_applications' }],
    where: {
      fieldFilter: {
        field: { fieldPath: 'status' }, op: 'EQUAL', value: { stringValue: 'submitted' },
      },
    },
    limit: 500,
  });
  // Only what is needed to match money to a person.
  return json({
    payments: rows.map((r) => ({
      id: r.id,
      reference: r.reference,
      fullName: r.fullName,
      phone: r.phone,
      intake: r.intake,
      paymentStatus: r.paymentStatus,
      payment: r.payment,
      submittedAt: r.submittedAt,
    })),
  });
}

export async function paymentDetails(env, tools) {
  const saved = await tools.read(env, 'admission_settings/payment');
  return json({ amount: APPLICATION_FEE, currency: 'UGX', methods: saved?.methods ?? [] });
}

export async function savePaymentDetails(request, env, tools) {
  const bursar = await requireBursar(request, env, tools);
  const { methods } = await body(request);
  if (!Array.isArray(methods) || methods.length > 4) {
    throw new HttpError(400, 'Enter the numbers to pay to.');
  }
  const clean = methods.map((m) => {
    const name = typeof m?.name === 'string' ? m.name.trim() : '';
    // A merchant code is digits only; a phone number is stored with +256.
    const given = typeof m?.number === 'string' ? m.number.replace(/\s/g, '') : '';
    if (!NETWORKS.includes(m?.method) || name.length < 2 || name.length > 80) {
      throw new HttpError(400, 'Give the network and account name for each number.');
    }
    const number = /^[0-9]{4,8}$/.test(given) ? given : phone(given);
    return { method: m.method, number, name };
  });
  await tools.writeDocument(env, 'admission_settings/payment', {
    methods: clean, updatedBy: bursar.uid, updatedAt: new Date(),
  });
  return json({ methods: clean });
}
