import 'package:flutter_test/flutter_test.dart';
import 'package:rcsn_mobile_app/core/constants/academic_structure.dart';
import 'package:rcsn_mobile_app/data/models/student_record.dart';
import 'package:rcsn_mobile_app/data/models/student_status.dart';
import 'package:rcsn_mobile_app/data/repositories/student_link_repository.dart';
import 'package:rcsn_mobile_app/data/repositories/student_repository.dart';
import 'package:rcsn_mobile_app/data/services/student_account_api.dart';
import 'package:rcsn_mobile_app/providers/student_provider.dart';

// The student's steps: sign in, link, PIN. Every server call is faked.

class _FakeApi implements StudentAccountApi {
  StudentAccountStatus status0 = const StudentAccountStatus(
    linked: false,
    pinSet: false,
    locked: false,
  );
  Object? statusError;
  Object? claimError;
  Object? pinError;
  final calls = <String>[];

  @override
  Future<StudentAccountStatus> status() async {
    calls.add('status');
    if (statusError != null) throw statusError!;
    return status0;
  }

  @override
  Future<ClaimPreview> claim({
    required String studentNumber,
    required String fullNames,
    required String dateOfBirth,
  }) async {
    calls.add('claim $studentNumber');
    if (claimError != null) throw claimError!;
    return const ClaimPreview(
      name: 'Mary Anne Banda',
      studentNumber: 'ADM-JULY26-DNE-024',
      programType: 'certificateNursing',
      status: 'active',
      ticket: 'ticket-1',
    );
  }

  @override
  Future<void> acceptClaim(String ticket) async => calls.add('accept $ticket');

  @override
  Future<void> setPin(String pin) async {
    calls.add('setPin');
    if (pinError != null) throw pinError!;
  }

  @override
  Future<void> verifyPin(String pin) async {
    calls.add('verifyPin');
    if (pinError != null) throw pinError!;
  }

  @override
  Future<void> endSession() async => calls.add('endSession');

  @override
  void close() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeLinks implements StudentLinkRepository {
  StudentLink? link = const StudentLink(
    studentId: 's1',
    studentNumber: 'ADM-JULY26-DNE-024',
    studentKey: 'N_ADM-JULY26-DNE-024',
  );

  @override
  Future<StudentLink?> getOwn(String uid, {bool cacheFirst = false}) async =>
      link;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeStudents implements StudentRepository {
  StudentStatus status = StudentStatus.active;
  bool missing = false;

  @override
  Future<StudentRecord?> findByStudentNumber(String number) async => missing
      ? null
      : StudentRecord(
          id: 's1',
          studentNumber: number,
          name: 'Mary Anne Banda',
          programType: ProgramType.certificateNursing,
          year: 1,
          semester: 1,
          status: status,
          admittedAt: DateTime(2026, 7, 6),
        );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Rig {
  final api = _FakeApi();
  final links = _FakeLinks();
  final students = _FakeStudents();
  int? pinUntil;
  bool verified = false;
  int tokenRefreshes = 0;
  late final StudentProvider provider = StudentProvider(
    api: api,
    links: links,
    repository: students,
    pinUntil: () async => pinUntil,
    refreshToken: () async => tokenRefreshes++,
    refreshEmailVerified: () async => verified,
    sendVerification: () async {},
    now: () => DateTime.fromMillisecondsSinceEpoch(1000 * 1000),
  );

  void signIn({bool emailVerified = true}) => provider.syncAccount(
        uid: 'uid-1',
        isStudentAccount: true,
        emailVerified: emailVerified,
      );
}

Future<void> _settle() => Future<void>.delayed(Duration.zero);

void main() {
  test('not signed in as a student: signed out, and nothing is asked', () async {
    final rig = _Rig();
    rig.provider.syncAccount(uid: null, isStudentAccount: false);
    expect(rig.provider.stage, StudentStage.signedOut);
    expect(rig.provider.isRestoring, isFalse);
    expect(rig.api.calls, isEmpty);
  });

  test('an unlinked account sees Welcome and no student data', () async {
    final rig = _Rig();
    rig.signIn();
    await _settle();
    expect(rig.provider.stage, StudentStage.welcome);
    expect(rig.provider.currentStudent, isNull);
    expect(rig.provider.isUsableSession, isFalse);
  });

  test('an email that is not verified waits at the verify step', () async {
    final rig = _Rig();
    rig.signIn(emailVerified: false);
    await _settle();
    expect(rig.provider.stage, StudentStage.verifyEmail);
    expect(rig.api.calls, isEmpty);

    rig.verified = true;
    expect(await rig.provider.checkEmailVerified(), isTrue);
    await _settle();
    expect(rig.provider.stage, StudentStage.welcome);
  });

  test('claim, confirm, then set a PIN and the dashboard opens', () async {
    final rig = _Rig();
    rig.signIn();
    await _settle();

    rig.provider.startClaim();
    expect(rig.provider.stage, StudentStage.claim);
    await rig.provider.submitClaim(
      studentNumber: 'adm-july26-dne-024',
      fullNames: 'Mary Anne Banda',
      dateOfBirth: '2001-05-14',
    );
    expect(rig.provider.stage, StudentStage.confirm);
    expect(rig.provider.preview?.ticket, 'ticket-1');

    await rig.provider.acceptClaim();
    expect(rig.provider.stage, StudentStage.welcome);
    expect(rig.provider.isAwaitingVerification, isTrue);
    expect(rig.api.calls, contains('accept ticket-1'));

    await rig.provider.setPin('123456');
    expect(rig.provider.stage, StudentStage.active);
    expect(rig.provider.isUsableSession, isTrue);
    expect(rig.provider.currentStudent?.studentNumber, 'ADM-JULY26-DNE-024');
    expect(rig.tokenRefreshes, 1);
  });

  test('cancelling the confirm screen changes nothing', () async {
    final rig = _Rig();
    rig.signIn();
    await _settle();
    rig.provider.startClaim();
    await rig.provider.submitClaim(
      studentNumber: 'ADM-JULY26-DNE-024',
      fullNames: 'Mary Anne Banda',
      dateOfBirth: '2001-05-14',
    );
    rig.provider.cancelClaim();
    expect(rig.provider.stage, StudentStage.welcome);
    expect(rig.provider.preview, isNull);
    expect(rig.api.calls.where((c) => c.startsWith('accept')), isEmpty);
  });

  test('a mismatch stays on the form with the server\'s one message', () async {
    final rig = _Rig()
      ..api.claimError = const StudentAccountFailure('These details do not match.', 403);
    rig.signIn();
    await _settle();
    rig.provider.startClaim();
    await rig.provider.submitClaim(
      studentNumber: 'ADM-JULY26-DNE-024',
      fullNames: 'Wrong Name',
      dateOfBirth: '2001-05-14',
    );
    expect(rig.provider.stage, StudentStage.claim);
    expect(rig.provider.lastError?.message, 'These details do not match.');
  });

  test('a badly formed number never reaches the server', () async {
    final rig = _Rig();
    rig.signIn();
    await _settle();
    rig.provider.startClaim();
    await rig.provider.submitClaim(
      studentNumber: ' ',
      fullNames: 'Mary Anne Banda',
      dateOfBirth: '2001-05-14',
    );
    expect(rig.api.calls.where((c) => c.startsWith('claim')), isEmpty);
    expect(rig.provider.lastError, isNotNull);
  });

  test('a linked account with a PIN and no live PIN session asks for the PIN',
      () async {
    final rig = _Rig()
      ..api.status0 = const StudentAccountStatus(
        linked: true,
        pinSet: true,
        locked: false,
      );
    rig.signIn();
    await _settle();
    expect(rig.provider.stage, StudentStage.enterPin);
    expect(rig.provider.currentStudent, isNull);

    await rig.provider.submitPin('123456');
    expect(rig.provider.stage, StudentStage.active);
  });

  test('a PIN session still in force opens the dashboard at once', () async {
    final rig = _Rig()
      ..pinUntil = 2000 // seconds; the clock reads 1000
      ..api.status0 = const StudentAccountStatus(
        linked: true,
        pinSet: true,
        locked: false,
      );
    rig.signIn();
    await _settle();
    expect(rig.provider.stage, StudentStage.active);
  });

  test('an expired PIN session asks again', () async {
    final rig = _Rig()
      ..pinUntil = 999
      ..api.status0 = const StudentAccountStatus(
        linked: true,
        pinSet: true,
        locked: false,
      );
    rig.signIn();
    await _settle();
    expect(rig.provider.stage, StudentStage.enterPin);
  });

  test('a wrong PIN stays on the PIN step; the sixth try shows the lockout',
      () async {
    final rig = _Rig()
      ..api.status0 = const StudentAccountStatus(
        linked: true,
        pinSet: true,
        locked: false,
      );
    rig.signIn();
    await _settle();

    rig.api.pinError = const StudentAccountFailure('Wrong PIN.', 401);
    await rig.provider.submitPin('000000');
    expect(rig.provider.stage, StudentStage.enterPin);
    expect(rig.provider.lastError?.message, 'Wrong PIN.');
    expect(rig.provider.isLocked, isFalse);

    rig.api.pinError = const StudentAccountFailure('Too many tries.', 429);
    await rig.provider.submitPin('000000');
    expect(rig.provider.isLocked, isTrue);
    expect(rig.provider.stage, StudentStage.enterPin);
  });

  test('an account the Registrar unlinked goes back to Welcome', () async {
    final rig = _Rig()
      ..pinUntil = 2000
      ..links.link = null
      ..api.status0 = const StudentAccountStatus(
        linked: true,
        pinSet: true,
        locked: false,
      );
    rig.signIn();
    await _settle();
    expect(rig.provider.stage, StudentStage.welcome);
  });

  test('a suspended student is signed in but not usable', () async {
    final rig = _Rig()
      ..pinUntil = 2000
      ..students.status = StudentStatus.suspended
      ..api.status0 = const StudentAccountStatus(
        linked: true,
        pinSet: true,
        locked: false,
      );
    rig.signIn();
    await _settle();
    expect(rig.provider.stage, StudentStage.active);
    expect(rig.provider.currentStudent, isNotNull);
    expect(rig.provider.isUsableSession, isFalse);
  });

  test('offline with a PIN session still in force opens what is saved',
      () async {
    final rig = _Rig()
      ..pinUntil = 2000
      ..api.statusError = const StudentAccountFailure('offline', 0);
    rig.signIn();
    await _settle();
    expect(rig.provider.stage, StudentStage.active);
  });

  test('offline with no PIN session shows a retry, never student data',
      () async {
    final rig = _Rig()
      ..api.statusError = const StudentAccountFailure('offline', 0);
    rig.signIn();
    await _settle();
    expect(rig.provider.stage, StudentStage.error);
    expect(rig.provider.currentStudent, isNull);
  });

  test('signing out of the account clears the student and the steps', () async {
    final rig = _Rig()
      ..pinUntil = 2000
      ..api.status0 = const StudentAccountStatus(
        linked: true,
        pinSet: true,
        locked: false,
      );
    rig.signIn();
    await _settle();
    expect(rig.provider.isUsableSession, isTrue);

    rig.provider.syncAccount(uid: null, isStudentAccount: false);
    expect(rig.provider.stage, StudentStage.signedOut);
    expect(rig.provider.currentStudent, isNull);
  });

  test('changing the PIN refreshes the token around the server call',
      () async {
    final rig = _Rig()
      ..pinUntil = 2000
      ..api.status0 = const StudentAccountStatus(
        linked: true,
        pinSet: true,
        locked: false,
      );
    rig.signIn();
    await _settle();

    expect(await rig.provider.changePin('654321'), isTrue);
    expect(rig.tokenRefreshes, 2);
    expect(rig.api.calls, contains('setPin'));
  });

  test('a refused PIN change reports why and stays signed in', () async {
    final rig = _Rig()
      ..pinUntil = 2000
      ..api.status0 = const StudentAccountStatus(
        linked: true,
        pinSet: true,
        locked: false,
      );
    rig.signIn();
    await _settle();

    rig.api.pinError =
        const StudentAccountFailure('Sign in again to change your PIN.', 403);
    expect(await rig.provider.changePin('654321'), isFalse);
    expect(rig.provider.lastError?.message, contains('Sign in again'));
    expect(rig.provider.stage, StudentStage.active);
  });
}
