import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_failure.dart';
import '../../../data/models/publish_rules.dart';
import '../../../data/models/semester_end.dart';
import '../../../data/repositories/semester_calendar_repository.dart';
import '../../../data/repositories/uhpab_publish_repository.dart';
import '../../../widgets/common/app_loading_indicator.dart';
import '../../../widgets/staff/section_drawers.dart';
import 'publish_summary_card.dart';

/// The word the Registrar types to confirm publishing.
const String kPublishWord = 'PUBLISH';

enum _Stage { pick, loading, summary, confirm, publishing, done }

/// Publishing a semester's UHPAB results, the Registrar's alone and final:
/// pick the semester, read what the rules would do (with names), then a
/// warning, a tick that the marks were verified, and typing PUBLISH. Students
/// see results only after this.
class UhpabPublishScreen extends StatefulWidget {
  const UhpabPublishScreen({super.key});

  @override
  State<UhpabPublishScreen> createState() => _UhpabPublishScreenState();
}

class _UhpabPublishScreenState extends State<UhpabPublishScreen> {
  final _repository = UhpabPublishRepository();
  final _typed = TextEditingController();

  _Stage _stage = _Stage.pick;
  String? _semesterKey;
  PublishPlan? _plan;
  String? _error;
  bool _verified = false;
  bool _alreadyRecorded = false;
  int _done = 0;
  int _total = 0;

  @override
  void initState() {
    super.initState();
    SemesterCalendarRepository().watch().first.then((calendar) {
      if (mounted && _semesterKey == null) {
        setState(() => _semesterKey = calendar.startsOn);
      }
    }, onError: (_) {});
  }

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  bool get _canPublish =>
      _verified && _typed.text.trim() == kPublishWord && !_alreadyRecorded;

  Future<void> _pickSemester() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: SemesterEnd.parse(_semesterKey) ?? now,
      firstDate: DateTime(now.year - 3),
      lastDate: DateTime(now.year + 1),
      helpText: 'The start date of the semester being published',
    );
    if (picked != null && mounted) {
      setState(() => _semesterKey = SemesterEnd.format(picked));
    }
  }

  Future<void> _load() async {
    final key = _semesterKey;
    if (key == null) return;
    setState(() {
      _stage = _Stage.loading;
      _error = null;
    });
    try {
      final recorded = await _repository.isRecorded(key);
      final plan = await _repository.buildPlan(key);
      if (!mounted) return;
      setState(() {
        _plan = plan;
        _alreadyRecorded = recorded;
        _verified = false;
        _typed.clear();
        _stage = _Stage.summary;
      });
    } on AppFailure catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _stage = _Stage.pick;
        });
      }
    }
  }

  Future<void> _publish() async {
    final key = _semesterKey;
    final plan = _plan;
    if (key == null || plan == null || !_canPublish) return;
    setState(() {
      _stage = _Stage.publishing;
      _done = 0;
      _total = plan.work.length;
      _error = null;
    });
    try {
      await _repository.publish(
        semesterKey: key,
        plan: plan,
        onProgress: (done, total) {
          if (mounted) {
            setState(() {
              _done = done;
              _total = total;
            });
          }
        },
      );
      if (mounted) setState(() => _stage = _Stage.done);
    } on AppFailure catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _stage = _Stage.confirm;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Publish UHPAB results')),
      drawer: appDrawer(context, current: 'publish-results'),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          ..._content(context),
        ],
      ),
    );
  }

  List<Widget> _content(BuildContext context) {
    final plan = _plan;
    switch (_stage) {
      case _Stage.pick:
        final key = _semesterKey;
        return [
          const Text(
            'Publishing is final. It makes the recorded marks visible to '
            'students and applies the results rules: papers registered with no '
            'result become missed, and students are pushed back, terminated, '
            'given retakes or marked as having completed the course. Nothing '
            'is written until you confirm.',
          ),
          const SizedBox(height: 16),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Semester being published'),
            subtitle: Text(key ?? 'Not set. Pick the semester start date.'),
            trailing: TextButton(
              onPressed: _pickSemester,
              child: const Text('Change'),
            ),
          ),
          FilledButton(
            onPressed: key == null ? null : _load,
            child: const Text('Review what will change'),
          ),
        ];
      case _Stage.loading:
        return const [SizedBox(height: 120, child: AppLoadingIndicator())];
      case _Stage.summary:
        return [
          Text('Semester starting $_semesterKey'),
          const SizedBox(height: 8),
          if (_alreadyRecorded)
            const Text(
              'This semester has already been published, so nothing more can '
              'be recorded for it.',
            ),
          if (plan != null && plan.work.isEmpty)
            const Text('Nothing to publish for this semester.')
          else if (plan != null)
            PublishSummaryCard(plan: plan),
          const SizedBox(height: 16),
          Row(
            children: [
              TextButton(
                onPressed: () => setState(() => _stage = _Stage.pick),
                child: const Text('Back'),
              ),
              const Spacer(),
              FilledButton(
                onPressed: plan == null || plan.work.isEmpty || _alreadyRecorded
                    ? null
                    : () => setState(() => _stage = _Stage.confirm),
                child: const Text('Continue'),
              ),
            ],
          ),
        ];
      case _Stage.confirm:
        return [
          if (plan != null)
            Text(
              plan.headline,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          const SizedBox(height: 12),
          const Card(
            child: Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                'Warning: this cannot be undone. Students see these results '
                'straight away. Pushbacks, terminations and completed courses '
                'change the student\'s status now. A mark corrected later is '
                'flagged as corrected, never silently changed.',
              ),
            ),
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: _verified,
            onChanged: (v) => setState(() => _verified = v ?? false),
            title: const Text('I have verified the marks'),
          ),
          TextField(
            controller: _typed,
            textCapitalization: TextCapitalization.characters,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Type $kPublishWord to confirm',
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              TextButton(
                onPressed: () => setState(() => _stage = _Stage.summary),
                child: const Text('Back'),
              ),
              const Spacer(),
              FilledButton(
                onPressed: _canPublish ? _publish : null,
                child: const Text('Publish'),
              ),
            ],
          ),
        ];
      case _Stage.publishing:
        return [
          const Text('Publishing. Keep this screen open.'),
          const SizedBox(height: 12),
          LinearProgressIndicator(
            value: _total == 0 ? null : _done / _total,
          ),
          const SizedBox(height: 8),
          Text('$_done of $_total students done'),
        ];
      case _Stage.done:
        return [
          Text(
            'Published.',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          if (plan != null) Text(plan.headline),
          const SizedBox(height: 8),
          const Text(
            'Every automatic change was logged with its reason.',
          ),
        ];
    }
  }
}
