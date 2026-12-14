import 'package:go_router/go_router.dart';
import '../app_routes.dart';
import '../../../screens/staff/home/staff_home_screen.dart';
import '../../../screens/registrar/bio/student_bio_screen.dart';
import '../../../screens/admin/students/student_detail_screen.dart';
import '../../../screens/registrar/coursework/coursework_screen.dart';
import '../../../screens/registrar/uhpab/uhpab_screen.dart';
import '../../../screens/registrar/uhpab/uhpab_sittings_screen.dart';
import '../../../screens/registrar/uhpab/uhpab_publish_screen.dart';
import '../../../screens/registrar/reentry/reentry_list_screen.dart';
import '../../../screens/registrar/student_requests/student_requests_screen.dart';
import '../../../screens/registrar/reentry/reentry_sheet_screen.dart';
import '../../../screens/registrar/reentry/student_history_screen.dart';
import '../../../screens/registrar/discipline/discipline_screen.dart';
import '../../../screens/discipline/inbox_screen.dart';
import '../../../screens/registrar/trash/trash_screen.dart';
import '../../../screens/registrar/semester/semester_calendar_screen.dart';
import '../../../screens/registrar/intakes/intakes_screen.dart';
import '../../../screens/registrar/admissions/admissions_screen.dart';
import '../../../screens/registrar/placements/placements_screen.dart';
import '../../../screens/registrar/attendance/attendance_screen.dart';
import '../../../screens/registrar/documents/result_document_screen.dart';
import '../../../screens/registrar/signed/signed_document_screen.dart';
import '../../../screens/registrar/signed/signed_documents_screen.dart';
import '../../../data/models/student_record.dart';
import '../../../screens/registrar/student_number/student_number_format_screen.dart';
import '../../../screens/admin/structure/admin_structure_screen.dart';
import '../../../screens/admin/tutors/admin_tutors_screen.dart';
import '../../../screens/registrar/departed/departed_tutors_screen.dart';
import '../../../screens/admin/students/admin_students_screen.dart';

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
