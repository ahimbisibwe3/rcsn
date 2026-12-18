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

describe('student circular: who may ask', () => {
  beforeEach(() => reset({ [NEXT]: block('Next class', 2000000) }, [['2027-01', published()]]));

  it('refuses a wrong guardian, wrong answers and an unknown code with the same message', async () => {
    const wrongGuardian = await ask(parent(GOOD, 'No One'));
    const wrongAnswer = await ask(parent({ ...GOOD, address: 'Kampala' }));
    const unknownCode = await ask(parent(GOOD, 'okot john', 'NOPE99'));
    for (const r of [wrongGuardian, wrongAnswer, unknownCode]) assert.equal(r.status, 403);
    assert.deepEqual(wrongAnswer.body, wrongGuardian.body);
    assert.deepEqual(unknownCode.body, wrongGuardian.body);
  });

  it('needs a guardian name and two answers, and a valid code', async () => {
    assert.equal((await ask({ code: 'pn12345' })).status, 400);
    assert.equal((await ask(parent({ dateOfBirth: '2006-03-14' }))).status, 400);
    assert.equal((await ask(parent(GOOD, 'okot john', 'x'))).status, 400);
  });

  it('allows only POST', async () => {
    assert.equal((await ask(null, 'GET')).status, 405);
  });

  it('shares the daily lookup quota with the fee check', async () => {
    for (let i = 0; i < 5; i++) assert.equal((await ask(parent())).status, 200);
    assert.equal((await ask(parent())).status, 429);
  });
});
