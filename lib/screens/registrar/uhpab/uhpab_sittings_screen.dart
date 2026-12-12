import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../../core/errors/app_failure.dart';
import '../../../data/models/student_record.dart';
import '../../../data/models/subject.dart';
import '../../../data/models/uhpab.dart';
import '../../../data/models/uhpab_attempt.dart';
import '../../../data/models/uhpab_registration.dart';
import '../../../data/repositories/semester_calendar_repository.dart';
import '../../../data/repositories/structure_repository.dart';
import '../../../data/repositories/uhpab_attempt_repository.dart';
import '../../../data/repositories/uhpab_repository.dart';
import '../../../providers/auth_provider.dart';
import '../../../widgets/common/app_error_display.dart';
import '../../../widgets/common/app_loading_indicator.dart';
import 'paper_history_card.dart';
import 'registration_card.dart';
import 'sitting_dialog.dart';

part 'uhpab_sittings_actions.dart';

/// A student's UHPAB sittings: which papers UHPAB registered, what each
/// sitting gave (pass, fail or missed), and what is carried as a retake. The
/// Registrar edits; assistants and the Principal view. UHPAB only.
class UhpabSittingsScreen extends StatefulWidget {
  final StudentRecord student;
  const UhpabSittingsScreen({super.key, required this.student});

  @override
  State<UhpabSittingsScreen> createState() => _UhpabSittingsScreenState();
}

class _UhpabSittingsScreenState extends State<UhpabSittingsScreen> {
  final _repository = UhpabAttemptRepository();
  final _subscriptions = <StreamSubscription<Object?>>[];
  late final bool _canEdit = context.read<AuthProvider>().hasRegistrarDuty;

  /// The Registrar, or an assistant: they type results, which stay unpublished
  /// (the rules allow an assistant only while Auto-verify is on for them).
  late final bool _canType = context.read<AuthProvider>().hasRegistrarDuty;

  List<UhpabAttempt>? _stored;
  List<UhpabUnit>? _units;
  List<Subject>? _subjects;
  bool _registrationLoaded = false;
  List<UhpabRegistration> _registrations = const [];
  bool _calendarLoaded = false;

  /// This semester's start date in the calendar; it names the registration.
  String? _semesterKey;
  bool _failed = false;
  bool _busy = false;

  String get _number => widget.student.studentNumber;
  String get _person => widget.student.personKey;
  int get _year => widget.student.year;
  int get _semester => widget.student.semester;

  @override
  void initState() {
    super.initState();
    void failed(Object _) {
      if (mounted) setState(() => _failed = true);
    }

    _subscriptions.addAll([
      _repository.watchStored(_person).listen(
            (v) => setState(() => _stored = v),
            onError: failed,
          ),
      UhpabRepository().watch(_number).listen(
            (v) => setState(() => _units = v.units),
            onError: failed,
          ),
      _repository.watchRegistrations(_number).listen(
            (v) => setState(() {
              _registrations = v;
              _registrationLoaded = true;
            }),
            onError: failed,
          ),
      SemesterCalendarRepository().watch().listen(
            (v) => setState(() {
              _semesterKey = v.startsOn;
              _calendarLoaded = true;
            }),
            onError: failed,
          ),
      StructureRepository()
          .watchSubjectsForTrack(widget.student.programType)
          .listen((v) => setState(() => _subjects = v), onError: failed),
    ]);
  }

  @override
  void dispose() {
    for (final s in _subscriptions) {
      s.cancel();
    }
    super.dispose();
  }

  void _say(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _run(Future<void> Function() action, String done) async {
    setState(() => _busy = true);
    try {
      await action();
      _say(done);
    } on AppFailure catch (e) {
      _say(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final stored = _stored;
    final units = _units;
    final subjects = _subjects;
    return Scaffold(
      appBar: AppBar(title: const Text('UHPAB sittings')),
      body: _failed
          ? const AppErrorDisplay(
              failure: CourseworkFailure(
                'Could not load the sittings. Check your connection and '
                'permissions.',
              ),
            )
          : stored == null ||
                  units == null ||
                  subjects == null ||
                  !_calendarLoaded ||
                  !_registrationLoaded
              ? const AppLoadingIndicator()
              : _body(AttemptsLedger.merge(stored: stored, units: units),
                  subjects),
    );
  }

  Widget _body(AttemptsLedger ledger, List<Subject> subjects) {
    final headings = Theme.of(context).textTheme.titleMedium;
    final key = _semesterKey;
    UhpabRegistration? registration;
    for (final r in _registrations) {
      if (r.semesterKey == key && r.isFor(_year, _semester)) registration = r;
    }
    final candidates = UhpabRegistration.candidates(
      current: [
        for (final s in subjects)
          if (s.year == _year && s.semester == _semester)
            PaperRef(
              id: s.id,
              name: s.name,
              year: s.year,
              semester: s.semester,
            ),
      ],
      ledger: ledger,
    );
    final names = <String, String>{
      for (final a in ledger.attempts) a.subjectId: a.subjectName,
    };
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          '${widget.student.name} · $_number',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const Text(
          'Only UHPAB final exams count. A missed paper is not a failure and '
          'uses no attempt; it is carried as a retake.',
        ),
        if (key == null)
          const Text(
            "This semester's dates are not set. Set them in the semester "
            'calendar before registering papers.',
          ),
        if (_busy) const LinearProgressIndicator(),
        const SizedBox(height: 16),
        RegistrationCard(
          classLabel: 'Year $_year, Semester $_semester',
          candidates: candidates,
          saved: registration,
          canEdit: _canEdit && key != null,
          busy: _busy,
          onSave: _saveRegistration,
        ),
        if (registration != null && registration.papers.isNotEmpty) ...[
          const SizedBox(height: 24),
          Text('Record the sitting', style: headings),
          for (final p in registration.papers)
            Card(
              child: ListTile(
                title: Text(p.subjectName),
                subtitle: Text(
                  ledger.recordedFor(p.subjectId, _year, _semester)
                      ? 'Recorded for this sitting'
                      : 'Registered · no result yet',
                ),
                trailing: _canType &&
                        !ledger.recordedFor(p.subjectId, _year, _semester)
                    ? TextButton(
                        onPressed: _busy ? null : () => _record(p, ledger),
                        child: const Text('Record'),
                      )
                    : null,
              ),
            ),
        ],
        const SizedBox(height: 24),
        Text('History by paper', style: headings),
        if (ledger.attempts.isEmpty) const Text('No sittings recorded.'),
        for (final id in names.keys)
          PaperHistoryCard(
            paperName: names[id]!,
            subjectId: id,
            sittings: ledger.forPaper(id),
            ledger: ledger,
            onCorrect: _canType && !_busy ? (a) => _correct(a, ledger) : null,
          ),
      ],
    );
  }
}
