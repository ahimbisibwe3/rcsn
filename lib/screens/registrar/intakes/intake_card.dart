import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_failure.dart';
import '../../../data/models/intake.dart';
import '../../../data/repositories/intake_repository.dart';
import 'intake_dialogs.dart';

/// One intake: whether admission is open, the set for each series, and the
/// buttons to close or reopen admission, edit the sets, and mark the intake
/// UHPAB-verified (which closes it for good).
class IntakeCard extends StatelessWidget {
  final IntakeRepository repository;
  final Intake intake;

  const IntakeCard({super.key, required this.repository, required this.intake});

  String get _state => intake.uhpabVerified
      ? 'UHPAB verified · admission closed for good'
      : intake.admissionOpen
          ? 'Admission open'
          : 'Admission closed';

  Future<void> _run(BuildContext context, Future<void> Function() action) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await action();
    } on AppFailure catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _editSets(BuildContext context) async {
    final sets = await askIntakeSets(context, intake);
    if (sets == null || !context.mounted) return;
    await _run(context, () => repository.setSets(intake, sets));
  }

  Future<void> _verify(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Mark ${intake.label} as verified?'),
        content: const Text(
          'Use this once UHPAB has finished verifying this intake. Admission '
          'to it closes and can never be reopened.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(c).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(c).pop(true),
            child: const Text('Mark verified'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    await _run(context, () => repository.markVerified(intake));
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(intake.label, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(_state),
            const SizedBox(height: 8),
            for (final series in SetSeries.values)
              Text(
                '${series.label}: set '
                '${intake.sets[series] == null ? 'not set' : Intake.formatSet(intake.sets[series]!)}',
              ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton(
                  onPressed: () => _editSets(context),
                  child: const Text('Edit sets'),
                ),
                if (!intake.uhpabVerified) ...[
                  OutlinedButton(
                    onPressed: () => _run(
                      context,
                      () => repository.setAdmissionOpen(
                        intake,
                        !intake.admissionOpen,
                      ),
                    ),
                    child: Text(
                      intake.admissionOpen
                          ? 'Close admission'
                          : 'Reopen admission',
                    ),
                  ),
                  OutlinedButton(
                    onPressed: () => _verify(context),
                    child: const Text('Mark UHPAB verified'),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
