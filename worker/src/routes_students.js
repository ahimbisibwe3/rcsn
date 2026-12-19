// Student account, claim, notice and question routes.

import { HttpError } from './common.js';
import {
  claimAccept,
  decideClaim,
  pendingClaims,
  claimCheck,
  endSession,
  setPin,
  studentStatus,
  unlink,
  verifyPin,
} from './student_account.js';
import { relink, resetPin } from './student_recovery.js';
import { sendPush } from './fcm.js';
import { askQuestion, questionPhoto } from './questions.js';
import { sendStudentNotice, studentNotices } from './student_notices.js';
import {
  decideRequest,
  ownRequest,
  requestVerification,
  waitingRequests,
} from './student_claim_requests.js';
import { studentTools } from './route_tools.js';
import { activate } from './activation_activate.js';
import { blockAccount, issueActivation } from './activation.js';
import { resolveLogin, setUsername } from './student_login.js';
import { linkAccount } from './activation_link.js';
import { guardianSession } from './guardian_session.js';

export function studentRoute(request, env, pathname) {
  const only = (method) => {
    if (request.method !== method) throw new HttpError(405, 'Method not allowed.');
  };
  if (pathname === '/student/status') {
    only('GET');
    return studentStatus(request, env, studentTools);
  }
  if (pathname === '/student/activate') {
    only('POST');
    return activate(request, env, studentTools);
  }
  if (pathname === '/student/link') {
    only('POST');
    return linkAccount(request, env, studentTools);
  }
  if (pathname === '/student/guardian/session') {
    only('POST');
    return guardianSession(request, env, studentTools);
  }
  if (pathname === '/student/login/resolve') {
    only('POST');
    return resolveLogin(request, env, studentTools);
  }
  if (pathname === '/student/username') {
    only('POST');
    return setUsername(request, env, studentTools);
  }
  if (pathname === '/student/activation/issue') {
    only('POST');
    return issueActivation(request, env, studentTools);
  }
  if (pathname === '/student/activation/block') {
    only('POST');
    return blockAccount(request, env, studentTools);
  }
  if (pathname === '/student/claim') {
    only('POST');
    return claimCheck(request, env, studentTools);
  }
  const claimRequestTools = { ...studentTools, sendPush };
  if (pathname === '/student/claim/request') {
    if (request.method === 'GET') return ownRequest(request, env, claimRequestTools);
    only('POST');
    return requestVerification(request, env, claimRequestTools);
  }
  if (pathname === '/student/claim/requests') {
    only('GET');
    return waitingRequests(request, env, claimRequestTools);
  }
  if (pathname === '/student/claim/requests/decide') {
    only('POST');
    return decideRequest(request, env, claimRequestTools);
  }
  if (pathname === '/student/claim/accept') {
    only('POST');
    return claimAccept(request, env, { ...studentTools, sendPush });
  }
  if (pathname === '/student/pin') {
    only('POST');
    return setPin(request, env, studentTools);
  }
  if (pathname === '/student/pin/verify') {
    only('POST');
    return verifyPin(request, env, studentTools);
  }
  if (pathname === '/student/signout') {
    only('POST');
    return endSession(request, env, studentTools);
  }
  if (pathname === '/student/notices') {
    if (request.method === 'GET') {
      return studentNotices(request, env, studentTools);
    }
    only('POST');
    return sendStudentNotice(request, env, { ...studentTools, sendPush });
  }
  if (pathname === '/student/claims') {
    only('GET');
    return pendingClaims(request, env, studentTools);
  }
  if (pathname === '/student/claims/decide') {
    only('POST');
    return decideClaim(request, env, { ...studentTools, sendPush });
  }
  if (pathname === '/student/unlink') {
    only('POST');
    return unlink(request, env, studentTools);
  }
  const questionTools = { ...studentTools, sendPush };
  if (pathname === '/questions') {
    only('POST');
    return askQuestion(request, env, questionTools);
  }
  const photoOfQuestion = pathname.match(/^\/questions\/([^/]+)\/photo$/);
  if (photoOfQuestion) {
    only('GET');
    return questionPhoto(request, env, questionTools, photoOfQuestion[1]);
  }
  if (pathname === '/student/pin/reset') {
    only('POST');
    return resetPin(request, env, studentTools);
  }
  if (pathname === '/student/relink') {
    only('POST');
    return relink(request, env, studentTools);
  }
}
