import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/errors/app_failure.dart';
import '../../../data/models/academic_report.dart';
import '../../../data/models/director_report.dart';
import '../../../data/models/discipline_figures.dart';
import '../../../data/models/financial_figures.dart';
import '../../../data/models/lifecycle_figures.dart';
import '../../../data/models/staff_figures.dart';
import '../../../data/repositories/director_report_repository.dart';
import '../../../data/repositories/discipline_report_repository.dart';
import '../../../data/repositories/discipline_repository.dart';
import '../../../data/repositories/fee_repository.dart';
import '../../../data/repositories/lifecycle_log_repository.dart';
import '../../../data/repositories/staff_repository.dart';
import '../../../data/repositories/student_repository.dart';
import '../../../data/repositories/tutor_repository.dart';
import '../../../providers/auth_provider.dart';
import '../../../widgets/common/app_loading_indicator.dart';

/// The Principal or Deputy reviews the figures of a report for a period (the
/// academic, financial, discipline or student lifecycle report), adds a note
/// and releases them to the Directors. A release never changes; releasing again
/// makes the next version.
class ReleaseReportScreen extends StatefulWidget {
  const ReleaseReportScreen({super.key});

  @override
  State<ReleaseReportScreen> createState() => _ReleaseReportScreenState();
}

class _ReleaseReportScreenState extends State<ReleaseReportScreen> {
  final _reports = DirectorReportRepository();
  final _note = TextEditingController();
  /// The reports built so far; the others come later.
  static const _types = [
    DirectorReportType.academic,
    DirectorReportType.financial,
    DirectorReportType.discipline,
    DirectorReportType.lifecycle,
    DirectorReportType.staff,
  ];

  late final _students = StudentRepository().watchAllStudents().first;
  late final _cases = DisciplineRepository().watchAllCases().first;
  late final _pending = DisciplineReportRepository().watchPending().first;
  late final _fees = FeeRepository().watchAll().first;
  late final _changes = LifecycleLogRepository().all();
  late final _staff = StaffRepository().watchAllStaff().first;
  late final _tutors = TutorRepository().watchAllTutors().first;
  late final Stream<List<DirectorReport>> _released = _reports.watchAll();
  late final List<String> _periods = ReportPeriod.options(DateTime.now());
  late String _period = ReportPeriod.of(DateTime.now());
  DirectorReportType _type = DirectorReportType.academic;
  late Future<Map<String, int>> _figures = _loadFigures();
  bool _busy = false;

  Future<Map<String, int>> _loadFigures() async {
    if (_type == DirectorReportType.financial) {
      return FinancialFigures.figures(await _fees);
    }
    if (_type == DirectorReportType.staff) {
      return StaffFigures.figures(
        staff: await _staff,
        tutors: await _tutors,
      );
    }
    final students = await _students;
    if (_type == DirectorReportType.academic) {
      return AcademicReport.figures(students);
    }
    if (_type == DirectorReportType.lifecycle) {
      return LifecycleFigures.figures(
        students: students,
        changes: await _changes,
        period: _period,
      );
    }
    return DisciplineFigures.figures(
      cases: await _cases,
      pendingReports: await _pending,
      students: students,
      period: _period,
    );
  }

  void _choose({DirectorReportType? type, String? period}) {
    setState(() {
      _type = type ?? _type;
      _period = period ?? _period;
      _figures = _loadFigures();
    });
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _release(
    Map<String, int> figures,
    List<DirectorReport> existing,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final account = context.read<AuthProvider>().staffAccount;
    if (account == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(
          'Release the ${_type.label.toLowerCase()} report for $_period to '
          'the Directors? '
          'A released report cannot be changed.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('No'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Release'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    String message = 'Released to the Directors.';
    var released = false;
    try {
      await _reports.release(
        type: _type,
        period: _period,
        title: '${_type.label} report, $_period',
        note: _note.text.trim(),
        figures: figures,
        releasedByName: account.name,
        releasedByRole: account.role.name,
        existing: existing,
      );
      _note.clear();
      released = true;
    } on AppFailure catch (e) {
      message = e.message;
    }
    messenger.showSnackBar(SnackBar(content: Text(message)));
    if (mounted) setState(() => _busy = false);
    if (released && mounted) Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Report to Directors')),
      body: SafeArea(
        child: FutureBuilder<Map<String, int>>(
          future: _figures,
          builder: (context, loaded) {
            if (loaded.hasError) {
              return const Center(
                child: Text('Could not load the school records.'),
              );
            }
            if (!loaded.hasData) return const AppLoadingIndicator();
            final figures = loaded.data!;
            return StreamBuilder<List<DirectorReport>>(
              stream: _released,
              builder: (context, released) {
                final existing = released.data ?? const <DirectorReport>[];
                final mine = [
                  for (final r in existing)
                    if (r.type == _type && r.period == _period)
                      r,
                ]..sort((a, b) => b.version.compareTo(a.version));
                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    DropdownButtonFormField<DirectorReportType>(
                      initialValue: _type,
                      decoration: const InputDecoration(labelText: 'Report'),
                      items: [
                        for (final t in _types)
                          DropdownMenuItem(value: t, child: Text(t.label)),
                      ],
                      onChanged: (t) => _choose(type: t),
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(
                      initialValue: _period,
                      decoration: const InputDecoration(labelText: 'Period'),
                      items: [
                        for (final p in _periods)
                          DropdownMenuItem(value: p, child: Text(p)),
                      ],
                      onChanged: (p) => _choose(period: p),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      switch (_type) {
                        DirectorReportType.discipline ||
                        DirectorReportType.lifecycle =>
                          '${_type.label} figures for $_period',
                        _ => '${_type.label} figures (counted now)',
                      },
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    for (final e in figures.entries)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(e.key),
                        trailing: Text(NumberFormat.decimalPattern('en_US').format(e.value)),
                      ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _note,
                      maxLength: 2000,
                      maxLines: 5,
                      decoration: const InputDecoration(
                        labelText: 'Note to the Directors',
                        alignLabelWithHint: true,
                      ),
                    ),
                    const SizedBox(height: 8),
                    FilledButton(
                      onPressed:
                          _busy ? null : () => _release(figures, existing),
                      child: Text(
                        mine.isEmpty
                            ? 'Release to Directors'
                            : 'Release version ${mine.first.version + 1}',
                      ),
                    ),
                    if (mine.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Text(
                        'Already released for $_period: '
                        'version ${mine.first.version} '
                        'by ${mine.first.releasedByName}.',
                      ),
                    ],
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }
}
