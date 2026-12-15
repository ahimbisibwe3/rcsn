// Interview results, the admission letter details, and telling the applicant.
//
// Applicants have no account. They follow their application with the
// reference and phone number, and can register their phone for a push through
// those same two details. The push never carries the result: the text is
// hidden and the details sit behind the reference and phone.

import { HttpError } from './common.js';
import { body, json, requireAdmissionsStaff, sha256 } from './admissions_common.js';
import { removeAllFiles } from './admissions_files.js';

// Where an application stands with the school. "Admitted" is not stored here:
// it is the admittedNumber the Registrar records when the student record exists.
export const STAGES = ['new', 'contacted', 'rejected'];

// Rejected applications are kept this long, then removed with their files.
export const REJECTED_DAYS = 365;
const REJECTED_PER_RUN = 10;
const REASON_MIN = 3;
const REASON_MAX = 200;

/** What the applicant and the Registrar's list call the stage. */
export const stageOf = (record) =>
  record.admittedNumber ? 'admitted' : STAGES.includes(record.stage) ? record.stage : 'new';

/**
 * The Registrar's office marks a submitted application New, Contacted or
 * Rejected. A rejection needs a reason, which the applicant sees; it can be
 * reopened. Once admitted, the decision is final.
 */
export async function decide(request, env, tools, id) {
  const caller = await requireAdmissionsStaff(request, env, tools);
  const given = await body(request);
  if (!STAGES.includes(given.stage)) throw new HttpError(400, 'Choose New, Contacted or Rejected.');
  const record = await tools.read(env, `admission_applications/${id}`);
  if (record?.status !== 'submitted') throw new HttpError(404, 'Application not found.');
  if (record.admittedNumber) {
    throw new HttpError(409, `Already admitted as ${record.admittedNumber}.`);
  }
  const rejected = given.stage === 'rejected';
  const reason = typeof given.reason === 'string' ? given.reason.trim() : '';
  if (rejected && (reason.length < REASON_MIN || reason.length > REASON_MAX)) {
    throw new HttpError(400, `Give a reason of ${REASON_MIN} to ${REASON_MAX} letters.`);
  }
  const now = new Date();
  await tools.mergeDocument(env, `admission_applications/${id}`, {
    stage: given.stage,
    stageBy: caller.uid,
    stageAt: now,
    // Only a rejection starts the clock for the yearly clean-up.
    rejectedAt: rejected ? now : null,
    rejectionReason: rejected ? reason : '',
    // Reopening lets the interview be recorded again.
    ...(!rejected && record.interview?.result === 'not_admitted' ? { interview: null } : {}),
  });
  if ((record.stage ?? 'new') !== given.stage) await tellApplicant(env, tools, id);
  return json({ stage: given.stage });
}

/** What the applicant is told about the decision. */
export const decisionFor = (record) => ({
  stage: stageOf(record),
  reason: stageOf(record) === 'rejected' ? record.rejectionReason ?? '' : '',
  admittedNumber: record.admittedNumber ?? '',
});

/**
 * Removes applications rejected more than a year ago, with their files. The
 * record of each transaction ID is kept, so an old payment cannot be reused.
 */
export async function cleanRejectedApplications(env, tools) {
  const cutoff = new Date(Date.now() - REJECTED_DAYS * 24 * 3600 * 1000);
  const old = await tools.query(env, '', {
    from: [{ collectionId: 'admission_applications' }],
    where: {
      fieldFilter: {
        field: { fieldPath: 'rejectedAt' }, op: 'LESS_THAN',
        value: { timestampValue: cutoff.toISOString() },
      },
    },
    limit: REJECTED_PER_RUN,
  });
  let removed = 0;
  for (const row of old) {
    // Never an admitted one, whatever its dates say.
    if (row.admittedNumber || row.stage !== 'rejected') continue;
    await removeAllFiles(env, row.id);
    await tools.deleteDocument(env, `admission_applications/${row.id}`);
    removed++;
  }
  return removed;
}

// ---------------------------------------------------------------- Interview
const DEVICES_PER_APPLICATION = 5;

function text(value, max, what, { min = 0 } = {}) {
  const clean = typeof value === 'string' ? value.trim() : '';
  if (clean.length < min || clean.length > max) {
    throw new HttpError(400, min > 0
      ? `Enter the ${what} (${min} to ${max} characters).`
      : `The ${what} is too long (${max} characters at most).`);
  }
  return clean;
}

function day(value, what) {
  const ok = typeof value === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(value) &&
    new Date(`${value}T00:00:00Z`).toISOString().slice(0, 10) === value;
  if (!ok) throw new HttpError(400, `Choose the ${what}.`);
  return value;
}

/** What the applicant is told once admitted. */
export function offerFrom(given) {
  if (!given || typeof given !== 'object') {
    throw new HttpError(400, 'Enter the admission details.');
  }
  const subjects = Array.isArray(given.subjects)
    ? given.subjects.map((s) => text(s, 80, 'subject', { min: 1 })) : [];
  if (subjects.length < 1 || subjects.length > 30) {
    throw new HttpError(400, 'List the subjects to study (1 to 30).');
  }
  return {
    semester: text(given.semester, 60, 'semester', { min: 1 }),
    className: text(given.className, 80, 'class', { min: 1 }),
    startDate: day(given.startDate, 'starting date'),
    subjects,
    requirements: text(given.requirements, 2000, 'requirements'),
    schoolInfo: text(given.schoolInfo, 2000, 'school information'),
  };
}

export async function tellApplicant(env, tools, id) {
  let devices = [];
  try {
    devices = await tools.query(env, `/admission_applications/${id}`, {
      from: [{ collectionId: 'devices' }],
    });
  } catch (error) {
    console.error('Applicant device lookup failed', error.message);
    return 0;
  }
  let sent = 0;
  for (const device of devices) {
    if (typeof device.token !== 'string') continue;
    try {
      const result = await tools.sendPush(env, device.token, {
        id: `adm_${id}`,
        title: 'Application update',
        body: 'Your RCSN application has an update. Open the app to see it.',
        sensitive: true,
        fromName: 'RCSN',
      });
      if (result.sent) sent++;
      if (result.invalid) {
        await tools.deleteDocument(env, `admission_applications/${id}/devices/${device.id}`);
      }
    } catch (error) {
      console.error('Applicant push failed', error.message);
    }
  }
  return sent;
}

/** The Registrar's office records how the interview went. */
export async function recordInterview(request, env, tools, id) {
  const staff = await requireAdmissionsStaff(request, env, tools);
  const given = await body(request);
  const result = given.result;
  if (result !== 'passed' && result !== 'not_admitted') {
    throw new HttpError(400, 'Choose the interview result.');
  }
  const note = result === 'not_admitted'
    ? text(given.note, 500, 'reason', { min: 2 })
    : text(given.note ?? '', 500, 'note');
  const date = given.date ? day(given.date, 'interview date') : '';
  const record = await tools.read(env, `admission_applications/${id}`);
  if (record?.status !== 'submitted') throw new HttpError(404, 'Application not found.');
  if (record.admittedNumber) throw new HttpError(409, `Already admitted as ${record.admittedNumber}.`);
  const changed = record.interview?.result !== result;
  const now = new Date();
  await tools.mergeDocument(env, `admission_applications/${id}`, {
    interview: { result, note, date, by: staff.uid, at: now },
    // Not admitted is a rejection, the same as the Registrar's Reject button.
    ...(result === 'not_admitted'
      ? {
        stage: 'rejected', stageBy: staff.uid, stageAt: now, rejectedAt: now,
        rejectionReason: note,
      }
      // A pass after a "not admitted" reopens the application.
      : record.stage === 'rejected'
        ? {
          stage: 'new', stageBy: staff.uid, stageAt: now, rejectedAt: null,
          rejectionReason: '',
        }
        : {}),
  });
  if (changed) await tellApplicant(env, tools, id);
  return json({ result });
}

export async function offerTemplate(request, env, tools) {
  await requireAdmissionsStaff(request, env, tools);
  const saved = await tools.read(env, 'admission_settings/offer');
  return json({
    requirements: saved?.requirements ?? '',
    schoolInfo: saved?.schoolInfo ?? '',
  });
}

/** The Registrar's wording that new admission letters start from. */
export async function saveOfferTemplate(request, env, tools) {
  const staff = await requireAdmissionsStaff(request, env, tools);
  const given = await body(request);
  const clean = {
    requirements: text(given.requirements, 2000, 'requirements'),
    schoolInfo: text(given.schoolInfo, 2000, 'school information'),
  };
  await tools.writeDocument(env, 'admission_settings/offer', {
    ...clean, updatedBy: staff.uid, updatedAt: new Date(),
  });
  return json(clean);
}

export async function registerApplicantDevice(env, tools, found, given) {
  const token = given.token;
  if (typeof token !== 'string' || token.length < 20 || token.length > 4096) {
    throw new HttpError(400, 'Invalid device.');
  }
  const key = (await sha256(token)).slice(0, 32);
  const path = `admission_applications/${found.id}/devices/${key}`;
  if (!(await tools.read(env, path))) {
    const existing = await tools.query(env, `/admission_applications/${found.id}`, {
      from: [{ collectionId: 'devices' }],
    });
    if (existing.length >= DEVICES_PER_APPLICATION) {
      throw new HttpError(409, 'Too many devices for this application.');
    }
  }
  await tools.writeDocument(env, path, { token, createdAt: new Date() });
  return json({ registered: true });
}
