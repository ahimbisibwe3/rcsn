import { HttpError } from './common.js';
import { body, json, requireAdmissionsStaff } from './admissions_common.js';
import { cleanNumber, findStudent } from './student_account.js';

// Notes which student record the application became. The record itself is
// created by the app under the Registrar's own rules.
export async function markAdmitted(request, env, tools, id) {
  const caller = await requireAdmissionsStaff(request, env, tools);
  const number = cleanNumber((await body(request)).studentNumber);
  const record = await tools.read(env, `admission_applications/${id}`);
  if (record?.status !== 'submitted') throw new HttpError(404, 'Application not found.');
  if (record.admittedNumber && record.admittedNumber !== number) {
    throw new HttpError(409, `Already admitted as ${record.admittedNumber}.`);
  }
  if (record.stage === 'rejected') {
    throw new HttpError(409, 'This application was rejected. Reopen it before admitting.');
  }
  if (!number || !(await findStudent(env, tools, number))) {
    throw new HttpError(409, 'There is no student with that number.');
  }
  await tools.mergeDocument(env, `admission_applications/${id}`, {
    admittedNumber: number, admittedBy: caller.uid, admittedAt: new Date(),
  });
  return json({ admittedNumber: number });
}
