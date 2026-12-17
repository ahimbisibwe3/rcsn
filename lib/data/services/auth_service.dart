import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../../core/errors/app_failure.dart';

part 'auth_service_session.dart';

/// Firebase Auth wrapper for staff, tutors and students.
class AuthService {
  final FirebaseAuth _auth;
  final GoogleSignIn? _googleOverride;

  AuthService({FirebaseAuth? auth, GoogleSignIn? google})
      : _auth = auth ?? FirebaseAuth.instance,
        _googleOverride = google;

  // Created on first use, so phones and tests that never use Google don't
  // touch the plugin.
  GoogleSignIn? _googleCache;
  GoogleSignIn get _google =>
      _googleCache ??= _googleOverride ?? GoogleSignIn();

  /// Google sign-in is offered on Android and iOS only.
  static bool get googleSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  User? get currentUser => _auth.currentUser;

  Stream<User?> get authStateChanges => _auth.authStateChanges();

  Future<User> registerWithEmail({
    required String email,
    required String password,
  }) async {
    try {
      final credential = await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      return credential.user!;
    } on FirebaseAuthException catch (e) {
      throw _mapFirebaseAuthException(e);
    }
  }

  Future<User> signInWithEmail({
    required String email,
    required String password,
  }) async {
    try {
      final credential = await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      return credential.user!;
    } on FirebaseAuthException catch (e) {
      // Windows reports a refused password only as an internal error.
      if (defaultTargetPlatform == TargetPlatform.windows &&
          const {'internal-error', 'unknown-error', 'unknown'}.contains(e.code)) {
        throw const AuthFailure(
          'Incorrect email or password. If both are right, check your '
          'internet connection.',
        );
      }
      throw _mapFirebaseAuthException(e);
    }
  }

  /// Null if the person closed the Google picker without choosing.
  Future<User?> signInWithGoogle() async {
    final credential = await pickGoogleCredential();
    return credential == null ? null : signInWithCredential(credential);
  }

  /// Shows the account chooser without signing in to Firebase.
  Future<AuthCredential?> pickGoogleCredential() async {
    try {
      // Forget the last pick so the account chooser always shows.
      try {
        await _google.signOut();
      } catch (_) {}
      final account = await _google.signIn();
      if (account == null) return null;
      final tokens = await account.authentication;
      return GoogleAuthProvider.credential(
        accessToken: tokens.accessToken,
        idToken: tokens.idToken,
      );
    } catch (_) {
      throw const AuthFailure(
        'Google sign-in could not start. Check your internet and try again.',
      );
    }
  }

  Future<User?> signInWithCredential(AuthCredential credential) async {
    try {
      final result = await _auth.signInWithCredential(credential);
      return result.user;
    } on FirebaseAuthException catch (e) {
      throw _mapFirebaseAuthException(e);
    }
  }

  /// Emails a reset link. An unknown email looks like success, so the form
  /// cannot be used to find out who has an account.
  Future<void> sendPasswordReset(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email);
    } on FirebaseAuthException catch (e) {
      if (e.code == 'user-not-found') return;
      if (e.code == 'invalid-email') {
        throw const AuthFailure('Enter a valid email address.');
      }
      throw _mapFirebaseAuthException(e);
    }
  }

  Future<void> signOut() async {
    if (googleSupported) {
      try {
        await _google.signOut();
      } catch (_) {
        // Not signed in with Google.
      }
    }
    await _auth.signOut();
  }

  AppFailure _mapFirebaseAuthException(FirebaseAuthException e) {
    switch (e.code) {
      case 'wrong-password':
      case 'user-not-found':
      case 'invalid-credential':
      case 'invalid-login-credentials':
      case 'INVALID_LOGIN_CREDENTIALS':
        return const InvalidCredentialsFailure();
      case 'account-exists-with-different-credential':
        return const AuthFailure(
          'This email already has a password. Sign in with your password '
          'first, or use "Forgot password".',
        );
      case 'network-request-failed':
        return const AuthFailure(
          'No internet connection. Connect and try again.',
        );
      default:
        return AuthFailure(e.message ?? 'Authentication failed.');
    }
  }
}
