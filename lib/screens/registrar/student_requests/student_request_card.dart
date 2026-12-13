import 'package:material_ui/material_ui.dart';

import '../../../data/models/student_claim_request.dart';

/// One waiting request: what the student typed beside what the record says.
class StudentRequestCard extends StatelessWidget {
  final StudentClaimRequest request;
  final bool busy;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  const StudentRequestCard({
    super.key,
    required this.request,
    required this.busy,
    required this.onApprove,
    required this.onReject,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(request.fullNames, style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text('Student number: ${request.studentNumber}'),
            if (request.email.isNotEmpty) Text('Account: ${request.email}'),
            Text('Date of birth given: ${request.dateOfBirth}'),
            const SizedBox(height: 12),
            if (!request.found)
              const _Flag(false, 'No active student has this number')
            else ...[
              _Flag(true, 'On record as ${request.recordName}'),
              _Flag(request.nameMatches, 'Names match the record'),
              _Flag(request.dobMatches, 'Date of birth matches the record'),
            ],
            if (request.alreadyLinked)
              const _Flag(
                false,
                'This number is already linked to another account. '
                'Unlink it first to approve.',
              ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: busy ? null : onReject,
                  child: const Text('Reject'),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed:
                      busy || !request.found || request.alreadyLinked
                          ? null
                          : onApprove,
                  child: const Text('Approve'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Flag extends StatelessWidget {
  final bool good;
  final String text;
  const _Flag(this.good, this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              good ? Icons.check_circle_outline : Icons.warning_amber_rounded,
              size: 18,
              color: good ? Colors.green : Colors.orange,
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(text)),
          ],
        ),
      );
}
