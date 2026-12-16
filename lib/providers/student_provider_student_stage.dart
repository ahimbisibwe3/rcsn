part of 'student_provider.dart';

/// Where a student is in the sign-in steps. The account decides it, never a
/// saved student number.
enum StudentStage {
  /// Not signed in as a student.
  signedOut,

  /// Asking the server where this account stands.
  checking,

  /// Email sign-in whose address is not verified yet.
  verifyEmail,

  /// Signed in, no student number linked: "Welcome to rcsn".
  welcome,

  /// The form: student number, full names, date of birth.
  claim,

  /// The matched record, to accept or cancel.
  confirm,

  /// The details did not match and the Registrar was asked to check them.
  awaitingRegistrar,

  /// Linked, no PIN yet.
  setPin,

  /// Linked with a PIN, and the PIN has not been entered for this session.
  enterPin,

  /// Forgotten PIN: the five details.
  resetPin,

  /// Linked, PIN checked: the dashboard.
  active,

  /// The server could not be reached or the record is missing; Retry.
  error,
}
