// ignore_for_file: invalid_use_of_protected_member
part of 'student_claims_screen.dart';

extension _StudentClaimsScreenStateDecide on _StudentClaimsScreenState {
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
}
