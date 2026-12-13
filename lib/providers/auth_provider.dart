import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../data/services/student_topics.dart';
import '../data/services/account_lock.dart';
import '../data/services/auth_service.dart';
import '../data/repositories/staff_repository.dart';
import '../data/repositories/tutor_repository.dart';
import '../data/repositories/staff_application_repository.dart';
import '../data/repositories/registration_repository.dart';
import '../data/repositories/student_link_repository.dart';
import '../data/models/staff_application.dart';
import '../data/models/staff_account.dart';
import '../data/models/tutor_account.dart';
import '../data/services/local_data_cleaner.dart';
import '../data/services/notification_service.dart';
import '../core/constants/staff_roles.dart';
import '../core/constants/user_role.dart';
import '../core/errors/app_failure.dart';

part 'auth_role_resolution.dart';

/// Login used. The account decides the screen, never a pick, and no role is
/// named in an error. Null = a restored session. [student] is the Student
/// sign-in: an account with no staff, tutor or application record is a student
/// account there (never a staff registration).
enum LoginDoor { staff, student }

/// Signed-in staff or tutor and role (from `staff`, else `tutors`). A person
/// with neither is a student account: the student steps are StudentProvider's.
class AuthProvider extends ChangeNotifier {
  final AuthService _authService;
  final StaffRepository _staffRepository;
  final TutorRepository _tutorRepository;
  final StaffApplicationRepository _applicationRepository;

  /// Whether new people may still register (tests pass their own).
  final Future<bool> Function() _registrationOpen;

  /// Whether this account is already tied to a student number.
  final Future<bool> Function(String uid) _hasStudentLink;

  /// Keeps a device and account either staff or student.
  final AccountLock _accountLock;

  AuthProvider({
    AccountLock? accountLock,
    AuthService? authService,
    StaffRepository? staffRepository,
    TutorRepository? tutorRepository,
    StaffApplicationRepository? applicationRepository,
    Future<bool> Function()? registrationOpen,
    Future<bool> Function(String uid)? hasStudentLink,
  })  : _accountLock = accountLock ?? AccountLock(),
        _registrationOpen =
            registrationOpen ?? (() => RegistrationRepository().fetchOpen()),
        _hasStudentLink = hasStudentLink ??
            ((uid) => StudentLinkRepository().hasLink(uid)),
        _authService = authService ?? AuthService(),
        _staffRepository = staffRepository ?? StaffRepository(),
        _tutorRepository = tutorRepository ?? TutorRepository(),
        _applicationRepository =
            applicationRepository ?? StaffApplicationRepository() {
    _authService.authStateChanges.listen(_onAuthStateChanged);
  }

  User? _firebaseUser;
  UserRole? _resolvedRole;
  StaffAccount? _staffAccount;
  TutorAccount? _tutorAccount;
  StaffApplication? _application;
  bool _registering = false;
  bool _isResolving = false;
  AppFailure? _lastError;

  // Survives the sign-out it causes.
  AppFailure? _errorAfterSignOut;

  // Door used for this sign-in.
  LoginDoor? _selectedDoor;

  // This sign-in was with Google, so a missing account can be created.
  bool _viaGoogle = false;

  // Signed in with Google, no account yet, registration open: the person
  // finishes Create account without a password.
  bool _awaitingRegistration = false;

  // Signed in with no staff, tutor or application record, through the Student
  // door or with a student link: a student account, whose steps (link, PIN)
  // are StudentProvider's.
  bool _studentAccount = false;

  // Live own record, so role changes apply at once.
  StreamSubscription<StaffAccount?>? _staffWatch;
  StreamSubscription<TutorAccount?>? _tutorWatch;
  StreamSubscription<StaffApplication?>? _applicationWatch;

  User? get firebaseUser => _firebaseUser;

  /// A student account: signed in, and neither staff, tutor nor applicant.
  bool get isStudentAccount =>
      _studentAccount &&
      _firebaseUser != null &&
      _resolvedRole == null &&
      _application == null;
  UserRole? get resolvedRole => _resolvedRole;
  StaffAccount? get staffAccount => _staffAccount;
  TutorAccount? get tutorAccount => _tutorAccount;
  StaffApplication? get application => _application;

  /// Signed in with an application that has not been approved yet.
  bool get isApplicant => _application != null && _resolvedRole == null;

  /// Signed in with Google but has no account yet. They continue into Create
  /// account instead of being told "No account found".
  bool get needsRegistration =>
      _awaitingRegistration &&
      _firebaseUser != null &&
      _resolvedRole == null &&
      _application == null;

  /// A tutor who registered and is waiting for the Principal or Deputy. They
  /// share the waiting screen with staff applicants.
  bool get isPendingTutor =>
      _resolvedRole == UserRole.tutor && (_tutorAccount?.isPending ?? false);
  bool get isSignedIn => _firebaseUser != null;

  /// An active staff member with no phone number on file. Every staff member
  /// has one, so this shows the one-time prompt to add it. Tutors give theirs
  /// when they register.
  bool get needsPhone =>
      isUsableStaffSession && !(_staffAccount?.hasPhone ?? true);

  /// Saves the signed-in staff member's own phone number. The live copy of
  /// their record then clears the prompt.
  Future<void> saveOwnPhone(String phone) =>
      _staffRepository.updateOwnPhone(phone);

  /// Registrar or assistant; mirrors isRegistrarDuty().
  bool get hasRegistrarDuty =>
      _resolvedRole == UserRole.registrar ||
      (_staffAccount?.hasRole(StaffRole.registrarAssistant) ?? false);

  /// The built-in Bursar, or a Bursar assistant. Mirrors `isBursarDuty()`.
  bool get hasBursarDuty =>
      _resolvedRole == UserRole.bursar ||
      (_staffAccount?.hasRole(StaffRole.bursarAssistant) ?? false);

  /// Active staff and tutors; mirrors canPost().
  bool get canPostPublicly =>
      (isUsableStaffSession && _resolvedRole != UserRole.director) ||
      isUsableTutorSession;
  bool get isResolving => _isResolving;
  AppFailure? get lastError => _lastError;

  /// Resolved and active staff.
  bool get isUsableStaffSession =>
      _resolvedRole != null &&
      _resolvedRole!.isStaff &&
      _staffAccount != null &&
      _staffAccount!.isActive;

  /// Resolved and active tutor.
  bool get isUsableTutorSession =>
      _resolvedRole == UserRole.tutor &&
      _tutorAccount != null &&
      _tutorAccount!.isActive;

  /// Creates the sign-in and a pending tutor record, then resolves the role.
  Future<void> registerTutor({
    required String name,
    required String email,
    required String phone,
    required String password,
  }) async {
    _lastError = null;
    _selectedDoor = null;
    // Like registerApplicant: hold the auth listener until the record exists,
    // or it would find nothing and sign the new person out.
    _registering = true;
    try {
      await _accountLock.check('staff');
      await _tutorRepository.registerTutor(
        beforeRecord: () => _accountLock.record('staff', mustSucceed: true),
        name: name,
        email: email,
        phone: phone,
        password: password,
      );
    } on AppFailure catch (e) {
      _registering = false;
      if (_authService.currentUser != null) await _undoRegistration();
      _lastError = e;
      notifyListeners();
      rethrow;
    } catch (_) {
      _registering = false;
      if (_authService.currentUser != null) await _undoRegistration();
      const failure = UnknownFailure(
        'Could not send your registration. Check your internet and try again.',
      );
      _lastError = failure;
      notifyListeners();
      throw failure;
    }
    _registering = false;
    await _onAuthStateChanged(_firebaseUser);
  }

  /// Creates the sign-in and the application, then emails a verification
  /// link. The auth listener waits until the application exists.
  Future<void> registerApplicant({
    required String name,
    required String email,
    required String phone,
    required String password,
    required String position,
    required String description,
    required bool isOther,
  }) async {
    _lastError = null;
    _selectedDoor = null;
    if (StaffApplication.isSeniorTitle(position)) {
      const failure = UnknownFailure(
        'That position cannot be applied for. The Principal adds it.',
      );
      _lastError = failure;
      notifyListeners();
      throw failure;
    }
    _registering = true;
    var created = false;
    try {
      await _accountLock.check('staff');
      final user = await _authService.registerWithEmail(
        email: email.trim(),
        password: password,
      );
      created = true;
      await _accountLock.record('staff', mustSucceed: true);
      await _applicationRepository.create(
        user.uid,
        StaffApplication.toNewRecord(
          name: name,
          email: email,
          phone: phone,
          position: position,
          description: description,
          isOther: isOther,
        ),
      );
      try {
        await _authService.sendEmailVerification();
      } catch (_) {
        // The waiting screen has a Resend button.
      }
    } on AppFailure catch (e) {
      if (created) await _undoRegistration();
      _lastError = e;
      notifyListeners();
      rethrow;
    } catch (_) {
      if (created) await _undoRegistration();
      const failure = UnknownFailure(
        'Could not send your application. Check your internet and try again.',
      );
      _lastError = failure;
      notifyListeners();
      throw failure;
    } finally {
      _registering = false;
    }
    await _onAuthStateChanged(_firebaseUser);
  }

  /// A Google sign-in with no account finishes Create account here: no
  /// password, and the email is the one Google gave. Staff positions become an
  /// application; Tutor becomes a pending tutor record.
  Future<void> completeGoogleRegistration({
    required String name,
    required String phone,
    required String position,
    required String description,
    required bool isOther,
    required bool asTutor,
  }) async {
    final user = _firebaseUser;
    final email = user?.email;
    if (user == null || email == null || !_awaitingRegistration) {
      throw const UnknownFailure('Please sign in with Google again.');
    }
    if (!asTutor && StaffApplication.isSeniorTitle(position)) {
      throw const UnknownFailure(
        'That position cannot be applied for. The Principal adds it.',
      );
    }
    _lastError = null;
    _registering = true;
    try {
      await _accountLock.record('staff', mustSucceed: true);
      if (asTutor) {
        await _tutorRepository.createPendingTutor(
          uid: user.uid,
          name: name,
          email: email,
          phone: phone,
        );
      } else {
        await _applicationRepository.create(
          user.uid,
          StaffApplication.toNewRecord(
            name: name,
            email: email,
            phone: phone,
            position: position,
            description: description,
            isOther: isOther,
          ),
        );
        // Google has already confirmed this email, so skip the email step on
        // the waiting screen. If it cannot be marked now, the screen offers it.
        try {
          await checkEmailVerified();
        } catch (_) {}
      }
    } on AppFailure {
      rethrow;
    } catch (_) {
      // The login stays, so they can try again or cancel.
      throw const UnknownFailure(
        'Could not send your registration. Check your internet and try again.',
      );
    } finally {
      _registering = false;
    }
    _awaitingRegistration = false;
    await _onAuthStateChanged(_firebaseUser);
  }

  Future<void> _undoRegistration() async {
    await _authService.deleteCurrentUser();
    await _authService.signOut();
  }

  /// Waiting screen: true once the email is confirmed and recorded.
  Future<bool> checkEmailVerified() async {
    final uid = _firebaseUser?.uid;
    if (uid == null) return false;
    if (_application?.verified == true) return true;
    if (!await _authService.refreshEmailVerified()) return false;
    await _applicationRepository.markVerified(uid);
    return true;
  }

  /// A rejected applicant corrects their details and applies again.
  Future<void> reapply({
    required String name,
    required String phone,
    required String position,
    required String description,
  }) async {
    final uid = _firebaseUser?.uid;
    if (uid == null) return;
    await _applicationRepository.reapply(
      uid,
      name: name,
      phone: phone,
      position: position,
      description: description,
      isOther: _application?.isOther ?? false,
    );
  }

  Future<void> resendVerification() => _authService.sendEmailVerification();

  /// Sends a password reset email; works signed in or out.
  Future<void> sendPasswordReset(String email) =>
      _authService.sendPasswordReset(email.trim());

  /// [door]: login used.
  Future<void> signIn({
    required String email,
    required String password,
    LoginDoor? door,
  }) async {
    _lastError = null;
    _errorAfterSignOut = null;
    _selectedDoor = door;
    _viaGoogle = false;
    try {
      await _authService.signInWithEmail(email: email, password: password);
    } on AppFailure catch (e) {
      // The sign-in never happened, so nothing will consume these.
      _selectedDoor = null;
      _lastError = e;
      notifyListeners();
      rethrow;
    }
  }

  /// A student's new email sign-in, with a verification link. Nothing is
  /// linked to a student number yet: the student steps follow. A failed
  /// verification email is not fatal; the verify screen can send it again.
  Future<void> registerStudentAccount({
    required String email,
    required String password,
  }) async {
    _lastError = null;
    _errorAfterSignOut = null;
    _selectedDoor = LoginDoor.student;
    _viaGoogle = false;
    try {
      await _accountLock.check('student');
      await _authService.registerWithEmail(email: email, password: password);
    } on AppFailure catch (e) {
      _selectedDoor = null;
      _lastError = e;
      notifyListeners();
      rethrow;
    }
    try {
      await _authService.sendEmailVerification();
    } catch (_) {}
  }

  /// Same door as [signIn]. Closing the Google picker is not an error.
  Future<void> signInWithGoogle({
    LoginDoor? door,
  }) async {
    _lastError = null;
    _errorAfterSignOut = null;
    _selectedDoor = door;
    _viaGoogle = true;
    try {
      final user = await _authService.signInWithGoogle();
      if (user == null) {
        _selectedDoor = null;
        _viaGoogle = false;
      }
    } on AppFailure catch (e) {
      _selectedDoor = null;
      _viaGoogle = false;
      _lastError = e;
      notifyListeners();
      rethrow;
    }
  }

  /// For first-run setup: choose an account first, register, then sign in.
  Future<AuthCredential?> pickGoogleCredential() =>
      _authService.pickGoogleCredential();

  Future<void> signInWithCredential(
    AuthCredential credential, {
    LoginDoor? door,
  }) async {
    _lastError = null;
    _errorAfterSignOut = null;
    _selectedDoor = door;
    try {
      await _authService.signInWithCredential(credential);
    } on AppFailure catch (e) {
      _selectedDoor = null;
      _lastError = e;
      notifyListeners();
      rethrow;
    }
  }

  Future<void> signOut() async {
    _lastError = null;
    _errorAfterSignOut = null;
    _selectedDoor = null;
    _viaGoogle = false;
    notifyListeners();
    try {
      await StudentTopics.clear().timeout(const Duration(seconds: 5));
    } catch (_) {
      // Sign-out must still succeed.
    }
    try {
      // Offline, this must not hold the sign-out.
      await NotificationService()
          .unregisterDevice()
          .timeout(const Duration(seconds: 5));
    } catch (_) {
      // Sign-out must still succeed if push-token cleanup is unavailable.
    }
    // Changes saved offline belong to this person's queue: send them before
    // signing out, or keep the saved records if they cannot be sent now.
    final uid = _firebaseUser?.uid;
    final sent = await LocalDataCleaner.pendingWritesSent();
    await _authService.signOut();
    await LocalDataCleaner.afterSignOut(uid: uid, keepRecords: !sent);
  }

  /// Clear old errors on user navigation to login only, not in initState
  /// (redirects need the error).
  void clearError() {
    _lastError = null;
    _errorAfterSignOut = null;
    notifyListeners();
  }
}
