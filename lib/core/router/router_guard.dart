import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'app_routes.dart';
import '../../providers/auth_provider.dart';
import '../../providers/setup_provider.dart';
import '../../providers/student_provider.dart';
import '../constants/staff_roles.dart';
import '../constants/user_role.dart';
import '../utils/staff_access.dart';
import 'route_access.dart';

String? routerGuard(
  BuildContext context,
  GoRouterState state,
  AuthProvider auth,
  StudentProvider student,
  SetupProvider setup,
) {
  final path = state.matchedLocation;

  // Until the first Director registers, only setup screens (rules agree).
  switch (setup.status) {
    case SetupStatus.checking:
    case SetupStatus.error:
      return path == AppRoutes.setupCheck ? null : AppRoutes.setupCheck;
    case SetupStatus.needsSetup:
      return path == AppRoutes.setup ? null : AppRoutes.setup;
    case SetupStatus.ready:
      if (path == AppRoutes.setup || path == AppRoutes.setupCheck) {
        return AppRoutes.welcome;
      }
  }

  // Signed in with Google and no account yet: finish Create account. The Public
  // Space stays open to read.
  if (auth.needsRegistration) {
    if (path == AppRoutes.staffRegister || path.startsWith('/public')) {
      return null;
    }
    return AppRoutes.staffRegister;
  }

  // Someone whose application is waiting sees only the waiting screen. A tutor
  // who has not been approved is the same. The Public Space stays open to read.
  if (auth.isApplicant || auth.isPendingTutor) {
    if (path == AppRoutes.staffAwaiting || path.startsWith('/public')) {
      return null;
    }
    return AppRoutes.staffAwaiting;
  }
  if (path == AppRoutes.staffAwaiting) {
    return auth.isResolving ? null : AppRoutes.welcome;
  }

  final isEntryRoute = path == AppRoutes.welcome || path == AppRoutes.roleSelect;
  // The login is a "not signed in yet" screen.
  final isStaffLogin = path == AppRoutes.staffLogin;
  final isStaffHomeRoute = path == AppRoutes.staffHome;
  final isDirectorRoute = path.startsWith('/director');
  final isPrincipalRoute = path.startsWith('/principal');
  final isRegistrarRoute = path.startsWith('/registrar');
  final isBursarRoute = path.startsWith('/bursar');
  final isTutorRoute = path.startsWith('/tutor');
  final isStudentRoute = path.startsWith('/student');

  // The student sign-in steps stay open; the rest need a finished session.
  final isStudentStartRoute = path == AppRoutes.studentStart;

  if (isEntryRoute) {
    if (auth.isResolving) return null;

    if (auth.resolvedRole != null && auth.resolvedRole!.isStaff) {
      return staffHomeFor(auth.resolvedRole!);
    }

    if (auth.resolvedRole == UserRole.tutor) {
      if (auth.isUsableTutorSession) return AppRoutes.tutorDashboard;
      return AppRoutes.tutorAccountInactive;
    }

    // A restored student goes straight in; wait while restoring. One who is
    // part-way through the sign-in steps (link, PIN) goes back to them.
    if (!student.isRestoring) {
      if (student.isUsableSession) return AppRoutes.studentDashboard;
      if (student.currentStudent != null) {
        return AppRoutes.studentAccountInactive;
      }
      if (student.isStudentAccount) return AppRoutes.studentStart;
    }

    return null;
  }

  // --- Staff login ---
  if (isStaffLogin) {
    if (auth.isResolving) return null;
    if (auth.isUsableStaffSession) return staffHomeFor(auth.resolvedRole!);
    return null;
  }

  // --- Director ---
  if (isDirectorRoute) {
    if (auth.isResolving) return null;
    if (!auth.isUsableStaffSession) return AppRoutes.staffLogin;
    final role = auth.resolvedRole!;
    if (role != UserRole.director) return staffHomeFor(role);
    return null;
  }

  // --- Principal, Registrar, Bursar ---
  if (isPrincipalRoute || isRegistrarRoute || isBursarRoute) {
    if (auth.isResolving) return null;
    if (!auth.isUsableStaffSession) return AppRoutes.staffLogin;

    final role = auth.resolvedRole!;
    // Assistants reach day-to-day screens only.
    final account = auth.staffAccount;
    final bursarAssistant = account?.hasRole(StaffRole.bursarAssistant) ?? false;
    final registrarAssistant =
        account?.hasRole(StaffRole.registrarAssistant) ?? false;
    // The Deputy Principal has the Principal's screens and access.
    final allowed = isPrincipalRoute
        ? role.isPrincipalLevel
        : isBursarRoute
            ? role == UserRole.bursar ||
                (bursarAssistant && !bursarSeniorOnly(path))
            // Registrar and Principal level (view); Bursar side may read
            // student bio.
            : role == UserRole.registrar ||
                role.isPrincipalLevel ||
                (registrarAssistant && registrarAssistantMay(path)) ||
                (path == AppRoutes.registrarStudentBio &&
                    (role == UserRole.bursar || bursarAssistant));

    // Wrong section: go to own home.
    if (!allowed) return staffHomeFor(role);

    // Reviewing a departed tutor's work and handing the files on are the
    // Registrar's and his assistants' (not the Principal level's).
    if (path == AppRoutes.registrarDepartedTutors &&
        role != UserRole.registrar &&
        !registrarAssistant) {
      return staffHomeFor(role);
    }

    // Trash and the semester date are the Registrar's alone.
    if (path == AppRoutes.registrarTrash && role != UserRole.registrar) {
      return staffHomeFor(role);
    }

    // The semester calendar and publishing results: the Registrar and his
    // assistants.
    if ((path == AppRoutes.registrarSemesterCalendar ||
            path == AppRoutes.registrarPublishResults) &&
        role != UserRole.registrar &&
        !registrarAssistant) {
      return staffHomeFor(role);
    }

    // Re-entry is the Registrar's and his assistants' (the rules say so too).
    if ((path == AppRoutes.registrarReentry ||
            path == AppRoutes.registrarReentryStudent) &&
        role != UserRole.registrar &&
        !registrarAssistant) {
      return staffHomeFor(role);
    }

    // Intakes (admission, sets) and applications: the Registrar and his
    // assistants.
    if ((path == AppRoutes.registrarIntakes ||
            path == AppRoutes.registrarAdmissions) &&
        role != UserRole.registrar &&
        !registrarAssistant) {
      return staffHomeFor(role);
    }

    // The Registrar and his assistants decide discipline reports.
    if (path == AppRoutes.disciplineInbox &&
        role != UserRole.registrar &&
        !registrarAssistant) {
      return staffHomeFor(role);
    }

    // The timetable editor: the Registrar and his assistants. Others view.
    final editorPrefix = '${AppRoutes.registrarTimetables}/';
    if (path.startsWith(editorPrefix) &&
        role != UserRole.registrar &&
        !registrarAssistant) {
      return AppRoutes.timetableView(path.substring(editorPrefix.length));
    }
    return null;
  }

  // --- Notices ---
  if (path == AppRoutes.notices ||
      path == AppRoutes.notificationCompose ||
      path == AppRoutes.myReports) {
    if (auth.isResolving) return null;
    if (!auth.isUsableStaffSession && !auth.isUsableTutorSession) {
      return AppRoutes.roleSelect;
    }
    return null;
  }

  // --- Settings ---
  if (path == AppRoutes.staffSettings ||
      path == AppRoutes.staffProfile ||
      path == AppRoutes.approvals) {
    if (auth.isResolving) return null;
    if (!auth.isUsableStaffSession) return AppRoutes.staffLogin;
    return null;
  }

  // --- My assistants: the Registrar and the Bursar ---
  if (path == AppRoutes.myAssistants) {
    if (auth.isResolving) return null;
    if (!auth.isUsableStaffSession) return AppRoutes.staffLogin;
    final role = auth.resolvedRole!;
    if (!StaffAccess(role).canSuspendAssistants) return staffHomeFor(role);
    return null;
  }

  // --- Teaching progress: Principal level, Registrar and his assistants ---
  if (path == AppRoutes.teachingProgress) {
    if (auth.isResolving) return null;
    if (!auth.isUsableStaffSession) return AppRoutes.staffLogin;
    final role = auth.resolvedRole!;
    final access =
        StaffAccess(role, roles: auth.staffAccount?.roles ?? const []);
    if (!access.canSeeTeachingProgress) return staffHomeFor(role);
    return null;
  }

  // --- Custom-position home ---
  if (isStaffHomeRoute) {
    if (auth.isResolving) return null;
    if (!auth.isUsableStaffSession) return AppRoutes.staffLogin;
    final role = auth.resolvedRole!;
    if (role != UserRole.staffMember) return staffHomeFor(role);
    return null;
  }

  // --- Tutor ---
  if (isTutorRoute) {
    if (path == AppRoutes.tutorAccountInactive) return null;

    if (auth.isResolving) return null;

    // Tutors sign in at the one staff entry.
    if (auth.resolvedRole != UserRole.tutor) {
      return AppRoutes.staffLogin;
    }

    if (!auth.isUsableTutorSession) {
      return AppRoutes.tutorAccountInactive;
    }

    return null;
  }

  // --- Student ---
  if (isStudentRoute) {
    if (isStudentStartRoute) {
      // A finished student must leave the sign-in steps, or its spinner never
      // ends.
      if (student.isRestoring) return null;
      if (student.isUsableSession) return AppRoutes.studentDashboard;
      if (student.currentStudent != null) {
        // Signed in, but suspended or terminated: not usable, so explain why.
        return AppRoutes.studentAccountInactive;
      }
      return null;
    }
    if (path == AppRoutes.studentAccountInactive) return null;
    if (path == AppRoutes.studentSettings) {
      // Stays open for inactive sessions so they can be cleared.
      return null;
    }

    // Wait while the saved session is restored.
    if (student.isRestoring) return null;

    if (!student.isUsableSession) {
      // No usable session: the sign-in steps.
      return AppRoutes.studentStart;
    }

    return null;
  }

  // --- Public Space: open to read; posting needs a session ---
  if (path.startsWith('/public')) {
    if (path == AppRoutes.publicNew ||
        path == AppRoutes.publicEdit ||
        path == AppRoutes.publicHistory) {
      if (auth.isResolving) return null;
      if (!auth.canPostPublicly) return AppRoutes.publicHome;
      return null;
    }
    if (path == AppRoutes.publicLog) {
      if (auth.isResolving) return null;
      final role = auth.resolvedRole;
      final canRead = auth.isUsableStaffSession &&
          role != null &&
          role.canReadPublicLog;
      if (!canRead) return AppRoutes.publicHome;
      return null;
    }
    if (path == AppRoutes.publicReview) {
      if (auth.isResolving) return null;
      final role = auth.resolvedRole;
      final canReview =
          auth.isUsableStaffSession && role != null && role.canModeratePublic;
      if (!canReview) return AppRoutes.publicHome;
      return null;
    }
    return null;
  }

  return null; // unrecognized path: let GoRouter's own 404 handling apply
}
