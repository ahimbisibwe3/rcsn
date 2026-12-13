import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_failure.dart';
import '../../../data/services/student_account_api.dart';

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

  Future<void> _decide(PendingClaim claim, bool approve) async {
    var reason = '';
    if (!approve) {
      final given = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Why is it rejected?'),
          content: TextField(
            autofocus: true,
            maxLength: 200,
            onChanged: (value) => reason = value,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(reason),
              child: const Text('Reject'),
            ),
          ],
        ),
      );
      if (given == null) return;
      reason = given;
    }
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    var message = approve ? 'Account verified.' : 'Account rejected.';
    try {
      await _api.decideClaim(claim.uid, approve: approve, reason: reason);
    } on AppFailure catch (e) {
      message = e.message;
    }
    messenger.showSnackBar(SnackBar(content: Text(message)));
    if (!mounted) return;
    setState(() {
      _busy = false;
      _claims = _api.pendingClaims();
    });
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
