part of 'registrar_routes.dart';

List<RouteBase> registrarRoutes() => [
  GoRoute(path: AppRoutes.registrarAdmissions, builder: (_, __) => const AdmissionsScreen()),
  // Registrar (work screens are still the original Admin screens)
  GoRoute(path: AppRoutes.registrarDashboard, builder: (_, __) => const StaffHomeScreen()),
  GoRoute(path: AppRoutes.registrarStructure, builder: (_, __) => const AdminStructureScreen()),
  GoRoute(path: AppRoutes.registrarStudentRequests, builder: (_, __) => const StudentRequestsScreen()),
  GoRoute(path: AppRoutes.registrarDepartedTutors, builder: (_, __) => const DepartedTutorsScreen()),
  GoRoute(path: AppRoutes.registrarTutors, builder: (_, __) => const AdminTutorsScreen()),
  GoRoute(path: AppRoutes.registrarStudents, builder: (_, __) => const AdminStudentsScreen()),
  GoRoute(path: AppRoutes.registrarCoursework, builder: (_, __) => const CourseworkScreen()),
  GoRoute(path: AppRoutes.registrarAttendance, builder: (_, __) => const AttendanceScreen()),

  GoRoute(
    path: AppRoutes.registrarStudentDetail,
    builder: (_, state) {
      final extra = state.extra;
      return extra is StudentRecord
          ? StudentDetailScreen(student: extra)
          : const AdminStudentsScreen();
    },
  ),
  GoRoute(
    path: AppRoutes.registrarUhpab,
    builder: (_, state) {
      final extra = state.extra;
      return extra is StudentRecord
          ? UhpabScreen(student: extra)
          : const AdminStudentsScreen();
    },
  ),
  GoRoute(
    path: AppRoutes.registrarUhpabSittings,
    builder: (_, state) {
      final extra = state.extra;
      return extra is StudentRecord
          ? UhpabSittingsScreen(student: extra)
          : const AdminStudentsScreen();
    },
  ),
  GoRoute(
    path: AppRoutes.disciplineInbox,
    builder: (_, __) => const DisciplineInboxScreen(),
  ),
  GoRoute(path: AppRoutes.registrarTrash, builder: (_, __) => const TrashScreen()),
  GoRoute(
    path: AppRoutes.registrarSemesterCalendar,
    builder: (_, __) => const SemesterCalendarScreen(),
  ),
  GoRoute(
    path: AppRoutes.registrarIntakes,
    builder: (_, __) => const IntakesScreen(),
  ),
  GoRoute(
    path: AppRoutes.registrarPublishResults,
    builder: (_, __) => const UhpabPublishScreen(),
  ),
  GoRoute(
    path: AppRoutes.registrarReentry,
    builder: (_, __) => const ReentryListScreen(),
  ),
  GoRoute(
    path: AppRoutes.registrarReentryStudent,
    builder: (_, state) {
      final extra = state.extra;
      return extra is StudentRecord
          ? ReentrySheetScreen(student: extra)
          : const ReentryListScreen();
    },
  ),
  GoRoute(
    path: AppRoutes.registrarStudentHistory,
    builder: (_, state) {
      final extra = state.extra;
      return extra is StudentRecord
          ? StudentHistoryScreen(student: extra)
          : const AdminStudentsScreen();
    },
  ),
  GoRoute(
    path: AppRoutes.registrarDiscipline,
    builder: (_, state) {
      final extra = state.extra;
      return extra is StudentRecord
          ? DisciplineScreen(student: extra)
          : const AdminStudentsScreen();
    },
  ),
  GoRoute(
    path: AppRoutes.registrarPlacements,
    builder: (_, state) {
      final extra = state.extra;
      return extra is StudentRecord
          ? PlacementsScreen(student: extra)
          : const AdminStudentsScreen();
    },
  ),
  GoRoute(
    path: AppRoutes.signedDocuments,
    builder: (_, __) => const SignedDocumentsScreen(),
  ),
  GoRoute(
    path: AppRoutes.signedDocument,
    // The document's id travels as `extra`; without it, show the list.
    builder: (_, state) {
      final extra = state.extra;
      return extra is String
          ? SignedDocumentScreen(id: extra)
          : const SignedDocumentsScreen();
    },
  ),
  GoRoute(
    path: AppRoutes.registrarDocuments,
    builder: (_, state) {
      final extra = state.extra;
      return extra is StudentRecord
          ? ResultDocumentScreen(student: extra)
          : const AdminStudentsScreen();
    },
  ),
  GoRoute(
    path: AppRoutes.registrarStudentBio,
    // The student travels as `extra`; without it, show the list.
    builder: (_, state) {
      final extra = state.extra;
      return extra is ({String bioKey, String label})
          ? StudentBioScreen(bioKey: extra.bioKey, label: extra.label)
          : const AdminStudentsScreen();
    },
  ),
  GoRoute(path: AppRoutes.registrarStudentNumber, builder: (_, __) => const StudentNumberFormatScreen()),
    ];
