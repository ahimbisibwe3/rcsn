import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../providers/student_provider.dart';
import '../../../widgets/common/auth_scaffold.dart';
import 'student_start_widgets.dart';

/// Signed in, no student number yet. Students get their number from the
/// Registrar; until it is linked nothing else is open.
class StudentWelcomeView extends StatelessWidget {
  const StudentWelcomeView({super.key});

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      title: 'RCSN Student Access',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const StartHeading('Welcome to rcsn'),
          const SizedBox(height: 8),
          const Text(
            'To use the app you need a student number. Contact the Registrar '
            'to get yours. If you already have it, enter it below.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          ElevatedButton(
            onPressed: context.read<StudentProvider>().startClaim,
            child: const Text('I have my student number'),
          ),
          const StudentSignOutButton(),
        ],
      ),
    );
  }
}
