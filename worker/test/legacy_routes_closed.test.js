import assert from 'node:assert/strict';
import { test } from 'node:test';
import { studentRoute } from '../src/routes_students.js';

const call = (method, path) =>
  studentRoute(new Request(`https://worker.example${path}`, { method, body: method === 'POST' ? '{}' : undefined }), {}, path);

test('the self-claim by date of birth and every approve-to-link route are closed', () => {
  for (const path of [
    '/student/claim', '/student/claim/accept', '/student/claim/requests/decide', '/student/claims/decide',
  ]) assert.equal(call('POST', path), undefined, path);
  // Asking the Registrar to check details can no longer be created.
  assert.throws(() => call('POST', '/student/claim/request'), (e) => e.status === 405);
});

test('the activation-code routes are the way in', () => {
  for (const path of [
    '/student/activate', '/student/link', '/student/guardian/session', '/student/login/resolve',
    '/student/username', '/student/activation/issue', '/student/activation/block',
  ]) {
    const result = call('POST', path);
    assert.ok(result instanceof Promise, path);
    result.catch(() => {}); // no body or env here: only that the route exists
  }
});
