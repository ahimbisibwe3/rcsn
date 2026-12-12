import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../../core/constants/academic_structure.dart';
import '../../../core/constants/user_role.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/utils/money.dart';
import '../../../core/utils/student_number.dart';
import '../../../data/models/attendance.dart';
import '../../../data/models/coursework.dart';
import '../../../data/models/student_record.dart';
import '../../../data/models/subject.dart';
import '../../../data/models/timetable.dart';
import '../../../data/repositories/attendance_repository.dart';
import '../../../data/repositories/coursework_repository.dart';
import '../../../data/repositories/fee_repository.dart';
import '../../../data/repositories/structure_repository.dart';
import '../../../data/repositories/student_bio_repository.dart';
import '../../../data/repositories/timetable_repository.dart';
import '../../../data/repositories/tutor_repository.dart';
import '../../../core/utils/staff_access.dart';
import '../../../data/models/intake.dart';
import '../../../data/repositories/student_repository.dart';
import '../../../providers/auth_provider.dart';
import '../../../widgets/attendance/attendance_list.dart';
import '../../../widgets/coursework/coursework_list.dart';
import '../../../data/repositories/student_photo_repository.dart';
import '../../../widgets/profile/student_avatar.dart';
import '../../registrar/bio/official_photo.dart';
import 'student_account_section.dart';
import 'student_set_dialog.dart';

part 'student_detail_views.dart';
part 'student_detail_actions.dart';
part 'student_detail_sections.dart';

/// Read-only student detail. Tuition: Principal level only.
class StudentDetailScreen extends StatefulWidget {
  final StudentRecord student;
  const StudentDetailScreen({super.key, required this.student});

  @override
  State<StudentDetailScreen> createState() => _StudentDetailScreenState();
}

class _StudentDetailScreenState extends State<StudentDetailScreen> {
  /// The set and UHPAB NSIN after an edit here (the record itself is fixed).
  bool _setEdited = false;
  num? _editedSet;
  String? _editedNsin;

  late final bool _showFees =
      context.read<AuthProvider>().resolvedRole?.isPrincipalLevel ?? false;
  late Future<Map<String, String>> _bio = _loadBio();
  late final _subjects = _loadSubjects();
  late final _timetables = _loadTimetables();
  late final _coursework = CourseworkRepository().forStudent(_student.studentNumber);
  late final _attendance = AttendanceRepository().watch(_student.studentNumber).first;
  late final _fees =
      _showFees ? FeeRepository().recordsForStudent(_student.studentNumber) : null;

  @override
  Widget build(BuildContext context) {
    final status = _student.status.label;
    return Scaffold(
      appBar: AppBar(title: const Text('Student')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Row(
            children: [
              StudentAvatar(
                studentKey: _bioKey,
                name: _student.name,
                radius: 36,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  _student.name,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ),
            ],
          ),
          if (StaffAccess.of(context).isRegistrar ||
              StaffAccess.of(context).isPrincipalLevel)
            RemoveStudentPhotoButton(
              studentKey: _bioKey,
              onPressed: _removePhoto,
            ),
          _heading('Admission'),
          _row('Student number', _student.studentNumber),
          _row(
            'Programme',
            kTrackDefinitions[_student.programType]?.label ??
                _student.programType.name,
          ),
          _row('Class', 'Year ${_student.year}, Semester ${_student.semester}'),
          _row('Status', status[0].toUpperCase() + status.substring(1)),
          _row('Intake', _student.intake ?? ''),
          _row('Set', _currentSet == null ? '' : Intake.formatSet(_currentSet!)),
          _row('UHPAB NSIN', _currentNsin ?? ''),
          if (StaffAccess.of(context).isRegistrarDuty)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _editSetAndNsin,
                icon: const Icon(Icons.edit),
                label: const Text('Edit set and UHPAB NSIN'),
              ),
            ),
          _row('Admitted', DateFormat('d MMM y').format(_student.admittedAt)),
          if (context.read<AuthProvider>().resolvedRole
              case final role?
              when role == UserRole.registrar || role.isPrincipalLevel) ...[
            _heading('Student account'),
            StudentAccountSection(studentNumber: _student.studentNumber),
          ],
          _heading('Bio data'),
          _section<Map<String, String>>(
            _bio,
            (bio) => [
              _row('Date of birth', bio['dateOfBirth'] ?? ''),
              _row('Home district', bio['district'] ?? ''),
              _row('Village', bio['village'] ?? ''),
              _row('Primary school', bio['primarySchool'] ?? ''),
              _row('Secondary school', bio['secondarySchool'] ?? ''),
              OutlinedButton.icon(
                onPressed: _editBio,
                icon: const Icon(Icons.edit),
                label: const Text('Edit bio data'),
              ),
            ],
          ),
          // Tutors never reach this screen; the rules guard the photo anyway.
          if (StaffAccess.of(context).canSeeStudentBio) ...[
            const SizedBox(height: 12),
            OfficialPhoto(
              key: ValueKey(_bio),
              bioKey: _bioKey,
              name: _student.name,
              canEdit: StaffAccess.of(context).canEditStudentBio,
            ),
          ],
          _heading('Subjects this semester'),
          _section<List<(Subject, String)>>(
            _subjects,
            (subjects) => [
              if (subjects.isEmpty) const Text('No subjects set up.'),
              for (final (subject, tutors) in subjects)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(subject.name),
                  subtitle: Text(
                    tutors.isEmpty ? 'No tutor assigned' : 'Tutor: $tutors',
                  ),
                ),
            ],
          ),
          _heading('Coursework'),
          _section<List<CourseworkEntry>>(
            _coursework,
            (entries) => [
              if (entries.isEmpty)
                const Text('No coursework recorded.')
              else
                CourseworkList(entries: entries, showStatus: true),
            ],
          ),
          // The Registrar and his assistants prepare documents.
          if (StaffAccess.of(context).canPrepareDocuments) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => context.push(
                AppRoutes.registrarDocuments,
                extra: _student,
              ),
              icon: const Icon(Icons.picture_as_pdf),
              label: const Text('Result slip or transcript'),
            ),
          ],
          _heading('Attendance'),
          _section<List<Attendance>>(
            _attendance,
            (items) => [
              if (items.isEmpty)
                const Text('No attendance recorded.')
              else
                AttendanceList(items: items),
            ],
          ),
          _heading('UHPAB results'),
          OutlinedButton.icon(
            onPressed: () => context.push(
              AppRoutes.registrarUhpab,
              extra: _student,
            ),
            icon: const Icon(Icons.workspace_premium),
            label: const Text('Open UHPAB results'),
          ),
          OutlinedButton.icon(
            onPressed: () => context.push(
              AppRoutes.registrarUhpabSittings,
              extra: _student,
            ),
            icon: const Icon(Icons.fact_check),
            label: const Text('Open UHPAB sittings and registration'),
          ),
          _heading('Movement history'),
          OutlinedButton.icon(
            onPressed: () => context.push(
              AppRoutes.registrarStudentHistory,
              extra: _student,
            ),
            icon: const Icon(Icons.history),
            label: const Text('Open movement history'),
          ),
          _heading('Clinical placements'),
          OutlinedButton.icon(
            onPressed: () => context.push(
              AppRoutes.registrarPlacements,
              extra: _student,
            ),
            icon: const Icon(Icons.local_hospital),
            label: const Text('Open clinical placements'),
          ),
          _heading('Discipline'),
          OutlinedButton.icon(
            onPressed: () => context.push(
              AppRoutes.registrarDiscipline,
              extra: _student,
            ),
            icon: const Icon(Icons.gavel),
            label: const Text('Open disciplinary cases'),
          ),
          _heading('Timetables'),
          _section<List<Timetable>>(
            _timetables,
            (timetables) => [
              if (timetables.isEmpty) const Text('No timetables for this class.'),
              for (final t in timetables)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(t.type.icon),
                  title: Text(t.title),
                  subtitle: Text(
                    t.isPublished ? t.type.label : '${t.type.label} · Draft',
                  ),
                  onTap: () => context.push(AppRoutes.timetableView(t.id)),
                ),
            ],
          ),
          if (_fees case final fees?) ...[
            _heading('Tuition'),
            _section(
              fees,
              (records) => [
                if (records.isEmpty) const Text('No fee records.'),
                for (final fee in records)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('Year ${fee.year}, Semester ${fee.semester}'),
                    subtitle: Text(
                      'Paid ${formatUgx(fee.paid)} of ${formatUgx(fee.tuition)}'
                      ' · ${fee.status.label}',
                    ),
                    onTap: () => context.push(
                      AppRoutes.principalFeeRecord,
                      extra: fee.id,
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
