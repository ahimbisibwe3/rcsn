import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_typography.dart';
import '../../data/models/student_question.dart';

/// One question and its answer, with room for a role's own actions.
class QuestionCard extends StatelessWidget {
  final StudentQuestion question;
  final Widget? leading;
  final String? title;
  final List<Widget> actions;

  const QuestionCard({
    super.key,
    required this.question,
    this.leading,
    this.title,
    this.actions = const [],
  });

  @override
  Widget build(BuildContext context) {
    final q = question;
    final when = DateFormat.yMMMd().add_jm().format(q.createdAt);
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (leading != null) ...[leading!, const SizedBox(width: 12)],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title ?? q.itemName,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      Text(
                        [if (title != null) q.itemName, when].join(' · '),
                        style: AppTypography.caption(context),
                      ),
                    ],
                  ),
                ),
                if (q.removed) const Chip(label: Text('Removed')),
              ],
            ),
            const SizedBox(height: 8),
            Text(q.text),
            const SizedBox(height: 8),
            if (q.answer case final answer?)
              Text('${q.tutorName ?? 'Tutor'}: $answer')
            else
              Text('Not answered yet', style: AppTypography.caption(context)),
            if (actions.isNotEmpty) Wrap(spacing: 8, children: actions),
          ],
        ),
      ),
    );
  }
}

/// A list of questions from a live query.
class QuestionList extends StatelessWidget {
  final Stream<List<StudentQuestion>> stream;
  final String empty;
  final Widget Function(StudentQuestion) itemBuilder;

  const QuestionList({
    super.key,
    required this.stream,
    required this.empty,
    required this.itemBuilder,
  });

  @override
  Widget build(BuildContext context) => StreamBuilder<List<StudentQuestion>>(
        stream: stream,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(child: Text('Could not load the questions.'));
          }
          final questions = snapshot.data;
          if (questions == null) {
            return const Center(child: CircularProgressIndicator());
          }
          if (questions.isEmpty) return Center(child: Text(empty));
          return ListView(
            padding: const EdgeInsets.symmetric(vertical: 8),
            children: [for (final q in questions) itemBuilder(q)],
          );
        },
      );
}
