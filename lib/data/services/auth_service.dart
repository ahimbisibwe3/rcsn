import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../../core/errors/app_failure.dart';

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

  /// Emails the signed-in person a link to confirm their address.
  Future<void> sendEmailVerification() async {
    try {
      await _auth.currentUser?.sendEmailVerification();
    } on FirebaseAuthException catch (e) {
      if (e.code == 'too-many-requests') {
        throw const AuthFailure(
          'Too many emails sent. Wait a few minutes and try again.',
        );
      }
      throw _mapFirebaseAuthException(e);
    }
  }

  /// True once the signed-in person has used the emailed link. Refreshes the
  /// sign-in token too, so the database rules see the change.
  Future<bool> refreshEmailVerified() async {
    final user = _auth.currentUser;
    if (user == null) return false;
    try {
      await user.reload();
      final fresh = _auth.currentUser;
      if (fresh == null || !fresh.emailVerified) return false;
      await fresh.getIdToken(true);
      return true;
    } on FirebaseAuthException catch (e) {
      throw _mapFirebaseAuthException(e);
    }
  }

  /// True when the signed-in account uses a password (not Google), so a
  /// recent sign-in is proved by typing it.
  bool get signedInWithPassword =>
      _auth.currentUser?.providerData.any((p) => p.providerId == 'password') ??
      false;

  /// Proves the signed-in person is here now: their password, or the Google
  /// picker. The new sign-in token then carries a fresh `auth_time`, which the
  /// Worker asks for before a PIN change. False if the Google picker was
  /// closed without choosing.
  Future<bool> reauthenticate({String? password}) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw const AuthFailure('Please sign in again.');
    }
    try {
      final AuthCredential credential;
      if (signedInWithPassword) {
        if (password == null || password.isEmpty || user.email == null) {
          throw const InvalidCredentialsFailure();
        }
        credential = EmailAuthProvider.credential(
          email: user.email!,
          password: password,
        );
      } else {
        final picked = await pickGoogleCredential();
        if (picked == null) return false;
        credential = picked;
      }
      await user.reauthenticateWithCredential(credential);
      await user.getIdToken(true);
      return true;
    } on FirebaseAuthException catch (e) {
      throw _mapFirebaseAuthException(e);
    }
  }

  /// Removes the sign-in just made, when registration could not finish.
  Future<void> deleteCurrentUser() async {
    try {
      await _auth.currentUser?.delete();
    } catch (_) {
      // Best effort; the caller signs out next.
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
