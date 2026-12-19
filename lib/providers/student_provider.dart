import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart' hide AuthProvider;
import 'package:flutter/foundation.dart';

import '../core/errors/app_failure.dart';
import '../core/utils/student_number.dart';
import '../data/models/student_claim_request.dart';
import '../data/models/student_record.dart';
import '../data/repositories/student_link_repository.dart';
import '../data/repositories/student_repository.dart';
import '../data/services/auth_service.dart';
import '../data/services/student_account_api.dart';
import 'auth_provider.dart';

part 'student_provider_student_stage.dart';
part 'student_provider_stage.dart';
part 'student_provider_show.dart';
part 'student_provider_enter.dart';
part 'student_provider_ask_registrar.dart';
part 'student_provider_change_pin.dart';

/// A student's account: Google or email sign-in, tied to a student number and
/// protected by a PIN that only the Worker checks. The PIN is never kept here.
///
/// After a correct PIN the Worker sets a `pinUntil` claim on the account; the
/// rules and this class read it, so a restored session asks for the PIN again
/// once it has run out (and after every sign-out).
class StudentProvider extends ChangeNotifier {
  final StudentAccountApi _api;
  final StudentLinkRepository _links;
  final StudentRepository _students;
  final Future<int?> Function() _pinUntil;
  final Future<void> Function() _refreshToken;
  final Future<bool> Function() _refreshEmailVerified;
  final Future<void> Function() _sendVerification;
  final DateTime Function() _now;

  AuthProvider? _auth;

  StudentProvider({
    StudentAccountApi? api,
    StudentLinkRepository? links,
    StudentRepository? repository,
    Future<int?> Function()? pinUntil,
    Future<void> Function()? refreshToken,
    Future<bool> Function()? refreshEmailVerified,
    Future<void> Function()? sendVerification,
    DateTime Function()? now,
  }) : _api = api ?? StudentAccountApi(),
       _links = links ?? StudentLinkRepository(),
       _students = repository ?? StudentRepository(),
       _pinUntil = pinUntil ?? _claimPinUntil,
       _refreshToken = refreshToken ?? _forceNewToken,
       _refreshEmailVerified =
           refreshEmailVerified ?? (() => AuthService().refreshEmailVerified()),
       _sendVerification =
           sendVerification ?? (() => AuthService().sendEmailVerification()),
       _now = now ?? DateTime.now;

  static Future<int?> _claimPinUntil() async {
    final result = await FirebaseAuth.instance.currentUser?.getIdTokenResult();
    final value = result?.claims?['pinUntil'];
    return value is num ? value.toInt() : null;
  }

  static Future<void> _forceNewToken() async {
    await FirebaseAuth.instance.currentUser?.getIdToken(true);
  }

  StudentStage _stage = StudentStage.signedOut;
  String? _uid;
  bool _emailVerified = true;
  bool _isRestoring = true;
  bool _busy = false;
  bool _locked = false;
  int _run = 0;
  AppFailure? _lastError;
  Timer? _expiry;
  ClaimPreview? _preview;
  StudentRecord? _currentStudent;

  // A parent or guardian's read-only session: the students record id.
  String? _guardianOfId;
  bool get isGuardian => _guardianOfId != null;

  bool _pending = false;
  String? _rejectionReason;

  /// Called with the sign-in's state. Does nothing while the account is still
  /// being resolved, or when nothing changed.
  @visibleForTesting
  void syncAccount({
    required String? uid,
    required bool isStudentAccount,
    bool emailVerified = true,
    bool resolving = false,
    String? guardianOfId,
  }) {
    if (resolving) return;
    if (!isStudentAccount || uid == null) {
      if (_uid != null || _stage != StudentStage.signedOut || _isRestoring) {
        _reset();
      }
      return;
    }
    // A verified address never goes back to unverified: the sign-in's own
    // copy can lag behind a check made here.
    final verified = emailVerified || (uid == _uid && _emailVerified);
    if (uid == _uid &&
        verified == _emailVerified &&
        guardianOfId == _guardianOfId) {
      return;
    }
    _uid = uid;
    _guardianOfId = guardianOfId;
    _emailVerified = verified;
    _resolve();
  }

  @override
  void dispose() {
    _expiry?.cancel();
    _auth?.removeListener(_onAuthChanged);
    _api.close();
    super.dispose();
  }
}
