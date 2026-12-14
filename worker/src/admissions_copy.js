import { isDocument } from './admissions_files.js';

/**
 * What the applicant typed, handed back to them so they can print their own
 * copy at any time. Left out: the national ID number, the consent flag and
 * everything the school added (stage, notes, who handled it).
 */
export function applicationCopy(record, files) {
  return {
    reference: record.reference,
    intake: record.intake,
    programmes: record.programmes,
    fullName: record.fullName,
    gender: record.gender,
    dateOfBirth: record.dateOfBirth,
    phone: record.phone,
    email: record.email ?? '',
    sponsorName: record.sponsorName,
    sponsorPhone: record.sponsorPhone,
    previousSchool: record.previousSchool,
    indexNumber: record.indexNumber,
    grades: record.grades,
    payment: {
      method: record.payment?.method ?? 'school',
      payerPhone: record.payment?.payerPhone ?? '',
      transactionId: record.payment?.transactionId ?? '',
    },
    documents: files.filter(isDocument).length,
  };
}
