import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_failure.dart';
import '../../../data/services/student_account_api.dart';

part 'student_claims_screen_decide.dart';

/// Student accounts waiting to be verified.
class StudentClaimsScreen extends StatefulWidget {
  const StudentClaimsScreen({super.key});

  @override
  State<StudentClaimsScreen> createState() => _StudentClaimsScreenState();
}

class _StudentClaimsScreenState extends State<StudentClaimsScreen> {
  final _api = StudentAccountApi();
  late Future<List<PendingClaim>> _claims = _api.pendingClaims();
  bool _busy = false;

  @override
  void dispose() {
    _api.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Accounts to verify')),
      body: FutureBuilder<List<PendingClaim>>(
        future: _claims,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return const Center(child: Text('Could not load. Go back and retry.'));
          }
          final claims = snapshot.data ?? const <PendingClaim>[];
          if (claims.isEmpty) {
            return const Center(child: Text('No accounts are waiting.'));
          }
          return ListView(
            children: [
              for (final claim in claims)
                ListTile(
                  title: Text(claim.name),
                  subtitle: Text(claim.studentNumber),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Reject',
                        icon: const Icon(Icons.close),
                        onPressed: _busy ? null : () => _decide(claim, false),
                      ),
                      IconButton(
                        tooltip: 'Verify',
                        icon: const Icon(Icons.check),
                        onPressed: _busy ? null : () => _decide(claim, true),
                      ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
