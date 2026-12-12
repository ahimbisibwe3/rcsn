import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/router/app_routes.dart';
import '../../../data/models/intake.dart';
import '../../../data/models/reentry.dart';
import '../../../data/models/student_record.dart';
import '../../../data/repositories/intake_repository.dart';
import '../../../data/repositories/student_reentry_repository.dart';
import '../../../widgets/common/app_error_display.dart';
import '../../../widgets/common/app_loading_indicator.dart';
import '../../../widgets/staff/section_drawers.dart';

/// Students waiting to be re-entered: pushed back (after publishing) or on
/// leave. A pushed-back student can join only once the junior set exists, so
/// the others sit here as pending until the Registrar types that set.
class ReentryListScreen extends StatefulWidget {
  const ReentryListScreen({super.key});

  @override
  State<ReentryListScreen> createState() => _ReentryListScreenState();
}

class _ReentryListScreenState extends State<ReentryListScreen> {
  final _repository = StudentReentryRepository();
  StreamSubscription<List<Intake>>? _intakeSubscription;
  List<StudentRecord>? _students;
  List<Intake>? _intakes;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    // Intakes are few and may change while the list is open; the students
    // waiting are read once, and again on a pull or after a re-entry.
    _intakeSubscription = IntakeRepository().watchAll().listen(
      (v) {
        if (mounted) setState(() => _intakes = v);
      },
      onError: (_) {
        if (mounted) setState(() => _failed = true);
      },
    );
    _load();
  }

  @override
  void dispose() {
    _intakeSubscription?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final held = await _repository.held();
      if (mounted) {
        setState(() {
          _students = held;
          _failed = false;
        });
      }
    } on AppFailure {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _open(StudentRecord student, ReentryStatus status) async {
    if (!status.canReenter) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(status.note)));
      return;
    }
    await context.push(AppRoutes.registrarReentryStudent, extra: student);
    // The student may have been placed.
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final students = _students;
    final intakes = _intakes;
    return Scaffold(
      appBar: AppBar(title: const Text('Re-entry')),
      drawer: appDrawer(context, current: 'reentry'),
      body: _failed
          ? const AppErrorDisplay(
              failure: UnknownFailure('Could not load the students.'),
            )
          : students == null || intakes == null
              ? const AppLoadingIndicator()
              : RefreshIndicator(
                  onRefresh: _load,
                  child: _list(students, intakes),
                ),
    );
  }

  Widget _list(List<StudentRecord> students, List<Intake> intakes) {
    final held = [
      for (final s in students)
        if (ReentryKind.forStatus(s.status) != null) s,
    ]..sort((a, b) => a.name.compareTo(b.name));
    if (held.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: const [
          Text(
            'Nobody is waiting for re-entry. Students pushed back when '
            'results are published, and students on leave, appear here.',
          ),
        ],
      );
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          '${held.length} waiting. A pushed-back student joins the next '
          'junior set once it has been entered under Intakes.',
        ),
        const SizedBox(height: 8),
        for (final s in held) _tile(s, ReentryRules.statusOf(s, intakes)),
      ],
    );
  }

  Widget _tile(StudentRecord s, ReentryStatus status) => Card(
        child: ListTile(
          title: Text('${s.name} · ${s.studentNumber}'),
          subtitle: Text(
            '${s.status.label}'
            '${s.setNumber == null ? '' : ' · Set ${Intake.formatSet(s.setNumber!)}'}'
            '\n${status.note}',
          ),
          isThreeLine: true,
          trailing: Icon(
            status.canReenter ? Icons.chevron_right : Icons.hourglass_empty,
          ),
          onTap: () => _open(s, status),
        ),
      );
}
