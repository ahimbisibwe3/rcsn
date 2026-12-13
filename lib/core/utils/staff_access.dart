import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';
import '../../data/models/pending_action.dart';
import '../../providers/auth_provider.dart';
import '../constants/staff_roles.dart';
import '../constants/user_role.dart';
import '../router/app_routes.dart';

/// What this staff member can open. Navigation only; the rules enforce access.
class StaffAccess {
  final UserRole? role;

  /// Granted roles (custom positions only).
  final List<StaffRole> roles;

  const StaffAccess(this.role, {this.roles = const []});

  factory StaffAccess.of(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    return StaffAccess(auth.resolvedRole, roles: auth.staffAccount?.roles ?? const []);
  }

  bool get isPrincipalLevel => role?.isPrincipalLevel ?? false;
  bool get isRegistrar => role == UserRole.registrar;
  bool get isBursar => role == UserRole.bursar;

  bool get _isCustom => role == UserRole.staffMember;

  /// The senior Registrar or a Registrar assistant: the day-to-day work.
  bool get isRegistrarDuty =>
      isRegistrar || (_isCustom && roles.contains(StaffRole.registrarAssistant));

  /// The senior Bursar or a Bursar assistant: the day-to-day work.
  bool get isBursarDuty =>
      isBursar || (_isCustom && roles.contains(StaffRole.bursarAssistant));

  /// Whose approval queue this person decides; null for everyone else.
  Senior? get senior => role == UserRole.principal
      ? Senior.principal
      : isRegistrar
      ? Senior.registrar
      : isBursar
          ? Senior.bursar
          : null;

  /// Seniors who approve, and the assistants and Deputy who propose.
  bool get takesPartInApprovals =>
      isPrincipalLevel || isRegistrarDuty || isBursarDuty;

  /// True for a custom-position member who holds no role yet.
  bool get hasNoRoles => _isCustom && roles.isEmpty;

  /// "Students" opens fees for Bursar side, else the list.
  String get studentsRoute => isBursarDuty && !isRegistrarDuty
      ? AppRoutes.bursarFees
      : AppRoutes.registrarStudents;

  /// Staff accounts are managed by the Principal and Deputy Principal.
  bool get canManageStaff => isPrincipalLevel;

  /// Only the Principal adds the Deputy, Registrar and Bursar.
  bool get canAddStaff => role == UserRole.principal;

  bool get canSeeTutors => isPrincipalLevel || isRegistrarDuty;
  bool get canSeeAcademic => isPrincipalLevel || isRegistrarDuty;
  bool get canSeeStudents => isPrincipalLevel || isRegistrarDuty || isBursarDuty;
  bool get canSeeFees => isPrincipalLevel || isBursar;

  /// Principal level views academics; the Registrar and his assistants edit.
  /// Deleting moves the item to the Trash and waits for the Registrar while
  /// his Auto-verify is off.
  bool get canEditStructure => isRegistrarDuty;

  /// Admission, intakes, re-entry and the number format are the Registrar's
  /// and his assistants' (an assistant's waits for approval while the
  /// Registrar's Auto-verify is off).
  bool get canRegisterStudents => isRegistrarDuty;
  bool get canSetStudentNumberFormat => isRegistrarDuty;
  bool get canManageIntakes => isRegistrarDuty;
  bool get canReenterStudents => isRegistrarDuty;

  /// Decide a student's request to have their account verified. The Worker
  /// allows the Registrar and Principal level only, not assistants.
  bool get canVerifyStudentAccounts => isRegistrar || isPrincipalLevel;

  /// Result slips and transcripts: the Registrar and his assistants prepare
  /// them; only the Registrar signs, verifies and releases.
  bool get canPrepareDocuments => isRegistrarDuty;

  /// Deleting the number format stays with the Registrar (as in rules).
  bool get canDeleteStudentNumberFormat => isRegistrar;

  /// Coursework and attendance: Registrar only (as in rules).
  bool get canEnterCoursework => isRegistrarDuty;
  bool get canRecordAttendance => isRegistrarDuty;

  /// The Bursar decides which students may see their UHPAB results.
  bool get canManageResultAccess => isBursar;

  /// Ownership; mirrors rules. Tutor suspend: Registrar
  /// or Principal level.
  bool get canSuspendTutors => isPrincipalLevel || isRegistrarDuty;

  /// Approve or reject a new tutor registration (Principal level only).
  bool get canApproveTutors => isPrincipalLevel;

  /// Terminate, reinstate and clear accounts: Principal / Deputy only.
  /// The Registrar and the Bursar suspend or reactivate their own assistants.
  bool get canSuspendAssistants => isRegistrar || isBursar;

  /// The Archive of terminated people (hold files, clear). Terminating and
  /// reinstating are the Leading Director's alone, so not here.
  bool get canOpenArchive => isPrincipalLevel;

  /// A new access code for a tutor who lost their phone or code.
  bool get canIssueTutorCodes => isPrincipalLevel;

  /// Assign tutors to subjects: the Registrar's and his assistants' (an
  /// assistant's waits for approval while the Registrar's Auto-verify is off).
  /// Removing an assignment moves it to the Trash and waits for the
  /// Registrar while his Auto-verify is off.
  bool get canAssignTutors => isRegistrarDuty;

  /// Held files of departed tutors, for hand-over; and signing off the audit
  /// of a departed tutor's work.
  bool get canHandOverWork => isRegistrarDuty;
  bool get canReviewDepartedTutors => isRegistrarDuty;

  /// Set a student's status and edit their bio data: the Registrar's and his
  /// assistants' (an assistant's waits for approval while the Registrar's
  /// Auto-verify is off).
  bool get canSetStudentStatus => isRegistrarDuty;
  bool get canEditStudentBio => isRegistrarDuty;

  /// The Discipline inbox: assistants may verify or ignore a report. Ignoring
  /// moves it to the Trash and waits for the Registrar while his Auto-verify
  /// is off. Reading and restoring the Trash stay his.
  bool get canDecideDiscipline => isRegistrarDuty;
  bool get canIgnoreDisciplineReports => isRegistrarDuty;

  /// Bio: Registrar and Bursar sides read; Principal views.
  bool get canSeeStudentBio => isPrincipalLevel || isRegistrarDuty || isBursarDuty;

  /// Recording and changing cases; others send reports.
  bool get canEditCases => isRegistrarDuty;

  /// Placements are the Registrar's work; the Principal only views them.
  bool get canEditPlacements => isRegistrarDuty;

  /// Teaching progress: Principal level, the Registrar and his assistants.
  /// Tutors see their own; the Bursar side and other staff do not.
  bool get canSeeTeachingProgress => isPrincipalLevel || isRegistrarDuty;

  /// The home screen for this role.
  String get homeRoute {
    switch (role) {
      case UserRole.director:
        return AppRoutes.directorHome;
      case UserRole.principal:
      case UserRole.deputyPrincipal:
        return AppRoutes.principalDashboard;
      case UserRole.registrar:
        return AppRoutes.registrarDashboard;
      case UserRole.bursar:
        return AppRoutes.bursarDashboard;
      case UserRole.staffMember:
        return AppRoutes.staffHome;
      case UserRole.tutor:
      case UserRole.student:
      case null:
        return AppRoutes.roleSelect;
    }
  }
}
