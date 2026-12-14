import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import '../../core/router/app_routes.dart';
import '../../core/utils/staff_access.dart';
import '../../screens/questions/all_questions_screen.dart';
import 'staff_drawer.dart';

/// Staff drawer, filtered by StaffAccess. [current] highlights; [onHome] pushes
/// instead of replacing. Callbacks run on the owning screen, else via
/// DrawerActions.
StaffDrawer appDrawer(
  BuildContext context, {
  String? current,
  bool onHome = false,
  VoidCallback? onAddStaff,
  VoidCallback? onPositions,
  VoidCallback? onRegisterStudent,
  VoidCallback? onAddSubject,
}) {
  final access = StaffAccess.of(context);

  void go(String route, String id) {
    if (current == id) return;
    if (onHome) {
      context.push(route);
    } else {
      context.pushReplacement(route);
    }
  }

  void act(String name, String route, String id, VoidCallback? local) {
    if (local != null) {
      local();
      return;
    }
    DrawerActions.request(name);
    go(route, id);
  }

  DrawerEntry entry(IconData icon, String label, String id, String route) =>
      DrawerEntry(
        icon: icon,
        label: label,
        selected: current == id,
        onTap: () => go(route, id),
      );

  final staffEntries = <DrawerEntry>[
    entry(Icons.badge, 'All staff', 'staff', AppRoutes.principalStaff),
    if (access.canAddStaff)
      DrawerEntry(
        icon: Icons.person_add,
        label: 'Add staff',
        onTap: () => act(
          'addStaff',
          AppRoutes.principalStaff,
          'staff',
          onAddStaff,
        ),
      ),
    DrawerEntry(
      icon: Icons.list_alt,
      label: 'Positions',
      onTap: () => act(
        'positions',
        AppRoutes.principalStaff,
        'staff',
        onPositions,
      ),
    ),
  ];

  // Bursar side uses fees; others the student list.
  final bursarOnly = access.isBursarDuty && !access.isRegistrarDuty;

  // The Registrar and his assistants decide discipline reports; everyone
  // else sends them.
  final disciplineEntry = access.canDecideDiscipline
      ? entry(Icons.gavel, 'Discipline inbox', 'discipline-inbox',
          AppRoutes.disciplineInbox)
      : DrawerEntry(
          icon: Icons.gavel,
          label: 'Discipline reports',
          onTap: () => go(AppRoutes.myReports, 'reports'),
        );

  // Everything about students.
  final studentEntries = !access.canSeeStudents
      ? <DrawerEntry>[]
      : <DrawerEntry>[
          if (!bursarOnly)
            entry(Icons.people, 'All students', 'students',
                AppRoutes.registrarStudents),
          if (access.canRegisterStudents)
            DrawerEntry(
              icon: Icons.person_add,
              label: 'Register student',
              onTap: () => act(
                'registerStudent',
                AppRoutes.registrarStudents,
                'students',
                onRegisterStudent,
              ),
            ),
          if (access.canSetStudentNumberFormat)
            entry(Icons.pin, 'Student number format', 'student-number',
                AppRoutes.registrarStudentNumber),
          if (access.canManageIntakes)
            entry(Icons.groups, 'Intakes', 'intakes',
                AppRoutes.registrarIntakes),
          if (access.canManageIntakes)
            entry(Icons.assignment_ind, 'Admission applications',
                'admissions', AppRoutes.registrarAdmissions),
          if (access.isBursarDuty)
            entry(Icons.price_check, 'Application fees', 'application-fees',
                AppRoutes.bursarAdmissions),
          if (access.canReenterStudents)
            entry(Icons.login, 'Re-entry', 'reentry',
                AppRoutes.registrarReentry),
          if (access.canVerifyStudentAccounts)
            entry(Icons.how_to_reg, 'Account requests', 'student-requests',
                AppRoutes.registrarStudentRequests),
          if (access.canSeeFees && !access.isBursar)
            entry(Icons.payments, 'Student fees', 'fees',
                AppRoutes.principalFees),
          if (access.isBursarDuty) ...[
            entry(Icons.payments, 'Student fees', 'fees',
                AppRoutes.bursarFees),
            entry(Icons.note_add, 'Add fee record', 'add-fee',
                AppRoutes.bursarAdd),
          ],
          if (access.isBursar)
            entry(Icons.groups, 'Class tuition', 'class-tuition',
                AppRoutes.bursarBulk),
          if (access.canManageResultAccess)
            entry(Icons.fact_check, 'UHPAB result access', 'results-access',
                AppRoutes.bursarResultAccess),
          disciplineEntry,
          if (access.isRegistrarDuty || access.isPrincipalLevel)
            DrawerEntry(
              icon: Icons.forum,
              label: 'Student questions',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const AllQuestionsScreen(),
                ),
              ),
            ),
          if (access.canPrepareDocuments || access.isPrincipalLevel)
            entry(Icons.draw, 'Signed documents', 'signed-documents',
                AppRoutes.signedDocuments),
        ];

  // Everything about tutors.
  final tutorEntries = <DrawerEntry>[
    if (access.canSeeTutors)
      entry(Icons.school, 'All tutors', 'tutors', AppRoutes.registrarTutors),
    // Tutors who have left: the Registrar and his assistants review them.
    if (access.canReviewDepartedTutors)
      entry(Icons.person_off, 'Departed tutors', 'departed-tutors',
          AppRoutes.registrarDepartedTutors),
  ];

  // Everything about academics.
  final academicEntries = <DrawerEntry>[
    if (access.canSeeAcademic)
      entry(Icons.account_tree, 'Structure', 'structure',
          AppRoutes.registrarStructure),
    if (access.canEditStructure)
      DrawerEntry(
        icon: Icons.add_circle_outline,
        label: 'Add subject',
        onTap: () => act(
          'addSubject',
          AppRoutes.registrarStructure,
          'structure',
          onAddSubject,
        ),
      ),
    if (access.canSeeAcademic)
      entry(Icons.calendar_month, 'Timetables', 'timetables',
          AppRoutes.registrarTimetables),
    if (access.canEnterCoursework)
      entry(Icons.grading, 'Coursework', 'coursework',
          AppRoutes.registrarCoursework),
    if (access.canRecordAttendance)
      entry(Icons.event_available, 'Attendance', 'attendance',
          AppRoutes.registrarAttendance),
    if (access.isRegistrarDuty)
      entry(Icons.event, 'Semester calendar', 'semester-calendar',
          AppRoutes.registrarSemesterCalendar),
    if (access.isRegistrarDuty)
      entry(Icons.fact_check, 'Publish results', 'publish-results',
          AppRoutes.registrarPublishResults),
    if (access.canSeeTeachingProgress)
      entry(Icons.trending_up, 'Teaching progress', 'progress',
          AppRoutes.teachingProgress),
  ];

  bool holds(List<DrawerEntry> entries) => entries.any((e) => e.selected);

  final sections = <DrawerSection>[
    // The work queue comes first.
    if (access.takesPartInApprovals)
      DrawerSection(
        icon: Icons.task_alt,
        label: access.senior == null && !access.canManageStaff
            ? 'My requests'
            : 'Approvals',
        selected: current == 'approvals',
        onTap: () => go(AppRoutes.approvals, 'approvals'),
      ),
    // The Registrar and the Bursar suspend or reactivate their assistants.
    if (access.canSuspendAssistants)
      DrawerSection(
        icon: Icons.supervisor_account,
        label: 'My assistants',
        selected: current == 'assistants',
        onTap: () => go(AppRoutes.myAssistants, 'assistants'),
      ),
    if (access.canManageStaff)
      DrawerSection(
        icon: Icons.badge,
        label: 'Staff',
        entries: staffEntries,
        selected: holds(staffEntries),
      ),
    if (access.canManageStaff)
      DrawerSection(
        icon: Icons.assessment_outlined,
        label: 'Reports to Directors',
        selected: current == 'reports',
        onTap: () => go(AppRoutes.principalReports, 'reports'),
      ),
    if (studentEntries.isNotEmpty)
      DrawerSection(
        icon: Icons.people,
        label: 'Students',
        entries: studentEntries,
        selected: holds(studentEntries),
      ),
    if (tutorEntries.isNotEmpty)
      DrawerSection(
        icon: Icons.school,
        label: 'Tutors',
        entries: tutorEntries,
        selected: holds(tutorEntries),
      ),
    if (academicEntries.isNotEmpty)
      DrawerSection(
        icon: Icons.account_tree,
        label: 'Academics',
        entries: academicEntries,
        selected: holds(academicEntries),
      ),
    // Staff with no Students section still send discipline reports.
    if (!access.canSeeStudents)
      DrawerSection(
        icon: Icons.gavel,
        label: 'Discipline reports',
        onTap: () => go(AppRoutes.myReports, 'reports'),
      ),
    // Open to all staff, including those with no role yet.
    DrawerSection(
      icon: Icons.campaign,
      label: 'Public Space',
      onTap: () => go(AppRoutes.publicHome, 'public'),
    ),
    // Last: a system tool, the Registrar's alone.
    if (access.isRegistrar)
      DrawerSection(
        icon: Icons.delete_outline,
        label: 'Trash',
        selected: current == 'trash',
        onTap: () => go(AppRoutes.registrarTrash, 'trash'),
      ),
  ];

  String? open;
  for (final section in sections) {
    if (section.selected && section.entries.isNotEmpty) open = section.label;
  }

  return StaffDrawer(sections: sections, openSection: open, showHome: !onHome);
}

/// Home: the sections of the app.
StaffDrawer homeDrawer(BuildContext context) =>
    appDrawer(context, onHome: true);

/// [current]: structure, content or timetables.
StaffDrawer academicDrawer(
  BuildContext context, {
  required String current,
  VoidCallback? onAddSubject,
}) =>
    appDrawer(context, current: current, onAddSubject: onAddSubject);

/// The Students screen. [onRegister] opens the registration panel there.
StaffDrawer studentsDrawer(BuildContext context, {VoidCallback? onRegister}) =>
    appDrawer(context, current: 'students', onRegisterStudent: onRegister);

/// The student fee records.
StaffDrawer feesDrawer(BuildContext context, {required bool readOnly}) =>
    appDrawer(context, current: 'fees');

/// Screens with no section actions of their own.
StaffDrawer basicDrawer(BuildContext context, {String? title}) =>
    appDrawer(context, current: title == 'Tutors' ? 'tutors' : null);
