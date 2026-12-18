import { describe, it, before, after, beforeEach } from 'node:test';
import assert from 'node:assert/strict';
import {
  block, parent, published, reset, startWorker, GOOD,
} from './_circular_worker_helpers.js';

let mf;
before(() => { mf = startWorker(); });
after(() => mf.dispose());

const ask = async (body, method = 'POST') => {
  const res = await fetch(new URL('/circular', await mf.ready), {
    method, body: method === 'POST' ? JSON.stringify(body) : undefined,
  });
  return { status: res.status, body: await res.json() };
};
const NEXT = 'circulars/2027-01/classes/certificateNursing_Y1S2';
const OWN = 'circulars/2027-01/classes/certificateNursing_Y1S1';

describe('student circular', () => {
  beforeEach(() => reset({
    [NEXT]: block('Next class', 2000000),
    [OWN]: block('Own class', 1000000),
    'circulars/2027-01/dates/certificateNursing_Y1S2': {
      reportingDate: '2027-01-24', reportingTime: '17:00', note: 'Bring your ID',
    },
    'circular_balances/2027-01_PN12345': {
      semester: '2027-01', paymentNumber: 'PN12345', tuitionClear: false, tuitionBehind: 150000,
      requirementsClear: false, requirementsBehind: [{ name: 'Brooms', quantity: 2 }],
      updatedBy: 'bursar1',
    },
    'circular_balances/2027-01_PN99999': {
      tuitionClear: false, tuitionBehind: 777, requirementsClear: true, requirementsBehind: [],
    },
  }, [['2027-01', published()]]));

  it('gives a parent the published circular, only for the class the student moves up to', async () => {
    const { status, body } = await ask(parent());
    assert.equal(status, 200);
    assert.equal(body.circular.title, 'January 2027');
    assert.equal(body.circular.payment.noCash, true);
    assert.equal(body.class.classKey, 'certificateNursing_Y1S2');
    assert.equal(body.class.label, 'Next class');
    assert.equal(body.class.total, 2000000);
    assert.deepEqual(body.class.requirements, [{ id: 'r1', name: 'Surgical gloves', quantity: '2 boxes' }]);
    assert.equal(body.class.plan.startMinimum, 1000);
    assert.deepEqual(body.dates, { reportingDate: '2027-01-24', reportingTime: '17:00', note: 'Bring your ID' });
    assert.equal(body.student.name, 'Mary Achieng');
  });

  it("returns the student's own balance from before, never another student's", async () => {
    const { body } = await ask(parent());
    assert.deepEqual(body.balance, {
      tuitionClear: false, tuitionBehind: 150000, requirementsClear: false,
      requirementsBehind: [{ name: 'Brooms', quantity: 2 }],
    });
    assert.equal(JSON.stringify(body).includes('777'), false);
    assert.equal(JSON.stringify(body).includes('bursar1'), false);
  });

  it('has no balance entry yet, and no dates yet, as empty rather than an error', async () => {
    reset({ [NEXT]: block('Next class', 2000000) }, [['2027-01', published()]]);
    const { status, body } = await ask(parent());
    assert.equal(status, 200);
    assert.equal(body.balance, null);
    assert.equal(body.dates, null);
  });

  it('falls back to the student\'s own class when the circular has none for the next one', async () => {
    reset({ [OWN]: block('Own class', 1000000) }, [['2027-01', published()]]);
    const { body } = await ask(parent());
    assert.equal(body.class.classKey, 'certificateNursing_Y1S1');
  });

  it('says so when the circular has no block for the student at all', async () => {
    reset({}, [['2027-01', published()]]);
    const { status, body } = await ask(parent());
    assert.equal(status, 404);
    assert.match(body.error ?? body.message ?? JSON.stringify(body), /no circular for your class/i);
  });

  it('never shows a draft, and shows the newest published one', async () => {
    reset({ [NEXT]: block('Next class', 2000000) }, [['2027-02', published({ status: 'draft' })]]);
    assert.equal((await ask(parent())).status, 404);
    reset({ [NEXT]: block('Next class', 2000000), 'circulars/2027-05/classes/certificateNursing_Y1S2': block('May', 1) },
      [['2027-01', published()], ['2027-05', published({ title: 'May 2027' })], ['2027-09', published({ status: 'draft' })]]);
    assert.equal((await ask(parent())).body.circular.semester, '2027-05');
  });
});
