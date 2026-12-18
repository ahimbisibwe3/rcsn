import 'package:material_ui/material_ui.dart';
import '../../../data/models/circular_view.dart';
import 'circular_pay_sections.dart';
import 'circular_sections.dart';

/// One student's circular for the coming semester: the fees, how to pay, what
/// to bring and when to report. Read only; nothing is saved.
class CircularScreen extends StatelessWidget {
  final CircularView view;

  const CircularScreen(this.view, {super.key});

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Semester circular')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(view.title, style: style.headlineSmall),
              const SizedBox(height: 4),
              Text('${view.studentName} · ${view.classLabel}'),
              if (view.intro.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(view.intro),
              ],
              if (view.balance != null) CircularBalanceSection(view.balance!),
              CircularFeeTable(view),
              CircularPlanSection(view.plan),
              if (view.requirements.isNotEmpty)
                CircularRequirementsSection(view.requirements),
              CircularPaySection(view.payment),
              if (view.reporting != null)
                CircularReportingSection(view.reporting!),
              if (view.closing.isNotEmpty) ...[
                const SizedBox(height: 20),
                Text(view.closing),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
