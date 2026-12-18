// A student's or parent's circular. POST /circular with the same check as
// /fees ({code} and a student's Bearer token, or {code, guardian, answers}).
// Returns the newest published circular, only the student's own class and
// their own balance from before; never another class or another student.

import { HttpError } from './common.js';
import { read } from './service_account.js';
import { identify } from './fees_identity.js';
import { blockFor, candidateKeys, newestPublished } from './circular_pick.js';

const pay = (p = {}) => ({
  schoolPay: p.schoolPay === true, noCash: p.noCash === true,
  bankName: p.bankName ?? '', accountName: p.accountName ?? '', accountNumber: p.accountNumber ?? '',
});

const dates = (d) => (d ? {
  reportingDate: d.reportingDate, reportingTime: d.reportingTime, note: d.note ?? '',
} : null);

const behind = (b) => (b ? {
  tuitionClear: b.tuitionClear === true, tuitionBehind: b.tuitionBehind ?? 0,
  requirementsClear: b.requirementsClear === true,
  requirementsBehind: (b.requirementsBehind ?? []).map((i) => ({ name: i.name, quantity: i.quantity })),
} : null);

export async function circular(request, env) {
  const { code, records } = await identify(request, env, 'You do not have access to this circular.');
  const latest = [...records].sort((a, b) => b.year - a.year || b.semester - a.semester)[0];
  const head = await newestPublished(env);
  if (!head) throw new HttpError(404, 'No circular has been published yet.');
  const picked = await blockFor(env, head.id, candidateKeys(latest));
  if (!picked) throw new HttpError(404, 'There is no circular for your class yet.');
  const [day, balance] = await Promise.all([
    read(env, `circulars/${head.id}/dates/${picked.key}`),
    read(env, `circular_balances/${head.id}_${code}`),
  ]);
  const { block } = picked;
  return Response.json({
    circular: {
      semester: head.id, title: head.title, intro: head.intro, closing: head.closing,
      payment: pay(head.payment), publishedAt: head.publishedAt ?? null,
    },
    student: {
      name: latest.name, programType: latest.programType, year: latest.year, semester: latest.semester,
    },
    class: {
      classKey: picked.key, label: block.label, lines: block.lines, total: block.total,
      plan: block.plan, requirements: block.requirements,
    },
    dates: dates(day),
    balance: behind(balance),
  }, { headers: { 'Cache-Control': 'no-store' } });
}
