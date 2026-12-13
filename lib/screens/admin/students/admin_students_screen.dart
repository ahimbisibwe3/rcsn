import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import '../../../widgets/staff/section_drawers.dart';
import '../../../widgets/staff/staff_drawer.dart';
import '../../../core/constants/academic_structure.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/utils/student_number.dart';
import '../../../core/utils/student_number_suggester.dart';
import '../../../data/models/intake.dart';
import '../../../data/repositories/intake_repository.dart';
import '../../../data/models/student_fee.dart';
import '../../../data/models/reentry.dart';
import '../../../data/repositories/student_reentry_repository.dart';
import '../../../data/models/student_record.dart';
import '../../../data/models/student_status.dart';
import '../../../core/utils/staff_access.dart';
import '../../../data/repositories/student_number_repository.dart';
import '../../../data/repositories/student_repository.dart';
import '../../../widgets/common/app_empty_state.dart';
import '../../../widgets/profile/student_avatar.dart';
import '../../../widgets/common/app_error_display.dart';
import '../../../widgets/common/app_loading_indicator.dart';
import '../../../widgets/forms/academic_structure_picker.dart';
import '../../../widgets/forms/app_text_field.dart';
import 'student_status_dialog.dart';
import 'student_claims_screen.dart';

part 'student_register_drawer.dart';
part 'student_admission_fields.dart';
part 'student_list.dart';
part 'admin_students_actions.dart';

/// Registrar admits students; the only way records are created.
class AdminStudentsScreen extends StatefulWidget {
  const AdminStudentsScreen({super.key});

  @override
  State<AdminStudentsScreen> createState() => _AdminStudentsScreenState();
}

class _AdminStudentsScreenState extends State<AdminStudentsScreen> {
  final _repository = StudentRepository();
  final _studentNumberController = TextEditingController();
  final _nameController = TextEditingController();
  final _prefixController = TextEditingController();
  final _setController = TextEditingController();
  final _searchController = TextEditingController();
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  late final _students = _repository.watchAllStudents();
  late final _intakes = IntakeRepository().watchAll();

  /// Intakes open for admission, as last shown on the form.
  List<Intake> _openIntakes = const [];
  String? _selectedIntakeId;

  bool _showArchived = false;
  ProgramType? _selectedTrack;
  int? _selectedYear;
  int? _selectedSemester;

  bool _isSubmitting = false;
  AppFailure? _error;

  @override
  void dispose() {
    _studentNumberController.dispose();
    _nameController.dispose();
    _prefixController.dispose();
    _setController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _openBio(String bioKey, String label) => context.push(
        AppRoutes.registrarStudentBio,
        extra: (bioKey: bioKey, label: label),
      );

  @override
  void initState() {
    super.initState();
    // "Register student" picked from another screen's drawer.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (DrawerActions.take('registerStudent')) {
        _scaffoldKey.currentState?.openEndDrawer();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final canRegisterStudents = StaffAccess.of(context).canRegisterStudents;

    return Scaffold(
      key: _scaffoldKey,
      appBar: AppBar(
        leading: const DrawerMenuButton(),
        title: const Text('Students'),
        actions: [
          if (StaffAccess.of(context).isRegistrar ||
              StaffAccess.of(context).isPrincipalLevel)
            IconButton(
              tooltip: 'Accounts to verify',
              icon: const Icon(Icons.how_to_reg_outlined),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const StudentClaimsScreen(),
                ),
              ),
            ),
        ],
      ),
      drawer: studentsDrawer(
        context,
        // Open the end drawer after the menu closes.
        onRegister: canRegisterStudents
            ? () => WidgetsBinding.instance.addPostFrameCallback(
                  (_) => _scaffoldKey.currentState?.openEndDrawer(),
                )
            : null,
      ),
      // Swiping is left to the system's back gesture.
      endDrawerEnableOpenDragGesture: false,
      endDrawer: canRegisterStudents ? _buildRegisterDrawer() : null,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                labelText: 'Search name, student number or payment code',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchController.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close),
                        tooltip: 'Clear search',
                        onPressed: () =>
                            setState(_searchController.clear),
                      ),
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FilterChip(
                label: const Text('Show archived'),
                selected: _showArchived,
                onSelected: (on) => setState(() => _showArchived = on),
              ),
            ),
          ),
          const Divider(height: 1),
          Expanded(child: _buildStudentList()),
        ],
      ),
    );
  }

  String _statusLabel(StudentStatus status) => status.label;
}
