// Checks a parent's or student's details against the records.

import { read } from './service_account.js';
import { same } from './fees_common.js';

export async function verify(env, body, records, code) {
  if (!records.length) return false;
  if (typeof body.studentNumber === 'string') {
    const studentNumber = body.studentNumber.trim().toUpperCase();
    return studentNumber !== '' && records.every((r) => r.studentNumber === '' || r.studentNumber === studentNumber) &&
      records.some((r) => r.studentNumber === studentNumber);
  }
  const guardians = (await read(env, `fee_guardians/${code}`))?.names || [];
  const studentNumber = records.find((r) => r.studentNumber)?.studentNumber;
  // The Registrar may have filed bio data under the student number or the payment code.
  const bio = {
    ...(await read(env, `student_bio/${code}`)),
    // Same id as StudentNumber.bioKey in the app.
    ...(studentNumber ? await read(env, `student_bio/${
      studentNumber.includes('/') ? studentNumber.replaceAll('/', '_') : `N_${studentNumber}`}`) : null),
  };
  const stored = {
    dateOfBirth: bio.dateOfBirth,
    address: bio.district && bio.village ? `${bio.district} ${bio.village}` : '',
    studentName: records[0].name,
    primarySchool: bio.primarySchool,
    secondarySchool: bio.secondarySchool,
  };
  // Evaluate everything before deciding.
  const results = [
    guardians.some((g) => same(body.guardian, g)),
    ...Object.entries(body.answers).map(([field, given]) => same(given, stored[field])),
  ];
  return results.every(Boolean);
}
