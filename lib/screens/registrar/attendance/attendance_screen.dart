import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../../core/constants/academic_structure.dart';
import '../../../core/errors/app_failure.dart';
import '../../../data/models/attendance.dart';
import '../../../data/models/subject.dart';
import '../../../data/repositories/attendance_repository.dart';
import '../../../data/repositories/structure_repository.dart';
import '../../../data/repositories/student_repository.dart';
import '../../../providers/auth_provider.dart';
import '../../../widgets/common/app_error_display.dart';
import '../../../widgets/common/app_loading_indicator.dart';
import '../../../widgets/forms/academic_structure_picker.dart';
import 'attendance_row.dart';

part 'attendance_form.dart';
part 'attendance_actions.dart';

/// Registrar enters one unit's attendance.
class AttendanceScreen extends StatefulWidget {
  const AttendanceScreen({super.key});

  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen> {
  final _repository = AttendanceRepository();

  /// Principal level may look; only the Registrar and assistants change.
  late final bool _canEdit = context.read<AuthProvider>().hasRegistrarDuty;

  ProgramType? _track;
  int? _year;
  int? _semester;
  Subject? _subject;
  Future<List<Subject>>? _subjects;
  List<AttendanceRow>? _rows;
  AppFailure? _error;
  bool _busy = false;

  /// Counts class list loads, so that a slow one cannot replace a newer one.
  int _load = 0;

  bool get _dirty => _rows?.any((r) => r.isChanged) ?? false;

  @override
  void dispose() {
    _disposeRows(_rows);
    super.dispose();
  }

  /// After the frame, once no text field is still using the controllers.
  void _disposeRows(List<AttendanceRow>? rows) {
    if (rows == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final row in rows) {
        row.field.dispose();
      }
    });
  }

  void _clearRows() {
    _load++;
    _disposeRows(_rows);
    _rows = null;
    _error = null;
  }

  void _say(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  Future<void> _save() async {
    final rows = _rows!;
    if (rows.any((r) => r.error != null)) {
      _say('Correct the values shown in red first.');
      return;
    }
    final subject = _subject!;
    final changed = {
      for (final row in rows)
        if (row.isChanged)
          row: row.percent == null
              ? null
              : Attendance(
                  subjectId: subject.id,
                  subjectName: subject.name,
                  year: subject.year,
                  semester: subject.semester,
                  percent: row.percent!,
                ),
    };
    if (changed.isEmpty) {
      _say('There is nothing new to save.');
      return;
    }
    setState(() => _busy = true);
    var saved = false;
    try {
      await _repository.save(subject.id, {
        for (final entry in changed.entries) entry.key.studentNumber: entry.value,
      });
      if (!mounted) return;
      for (final entry in changed.entries) {
        entry.key.saved = entry.value;
      }
      _say('Saved.');
      saved = true;
    } on AppFailure catch (e) {
      if (mounted) _say(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    // Leave once the screen is no longer busy, or the exit guard blocks it.
    if (saved) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).maybePop();
      });
    }
  }

  Future<void> _discardAndLeave() async {
    final navigator = Navigator.of(context);
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Discard unsaved attendance?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    if (discard == true && mounted) navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    return PopScope(
      canPop: !_dirty && !_busy,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_busy) _discardAndLeave();
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Attendance')),
        body: ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: 1 + (rows?.length ?? 0),
          itemBuilder: (context, i) =>
              i == 0 ? _buildHeader() : _buildRow(rows![i - 1]),
        ),
        bottomNavigationBar: !_canEdit || rows == null || rows.isEmpty
            ? null
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: ElevatedButton(
                    onPressed: _busy ? null : _save,
                    child: Text(
                      _dirty ? 'Save (needed to change class)' : 'Save',
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}
