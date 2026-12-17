// ignore_for_file: invalid_use_of_protected_member
part of 'student_requests_screen.dart';

extension _StudentRequestsScreenStateReload on _StudentRequestsScreenState {
  void _reload() => setState(() => _requests = _api.waitingRequests());

  Future<void> _decide(
    StudentClaimRequest request, {
    required bool approve,
  }) async {
    final reason = approve ? '' : await _askReason();
    if (!approve && reason == null) return;
    if (approve && !await _confirmApprove(request)) return;
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    var message = approve ? 'Account linked.' : 'Request rejected.';
    try {
      await _api.decideRequest(
        id: request.id,
        approve: approve,
        reason: reason ?? '',
      );
    } on AppFailure catch (e) {
      message = e.message;
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        _reload();
      }
    }
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<bool> _confirmApprove(StudentClaimRequest request) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Approve this account?'),
        content: Text(
          'Only approve after you have confirmed, in person or by phone, '
          'that this is ${request.recordName.isEmpty ? 'the student' : request.recordName}. '
          'The date of birth ${request.dobMatches ? 'matches' : 'does not match'} '
          'the record.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Approve'),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<String?> _askReason() async {
    final controller = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reject this request'),
        content: TextField(
          controller: controller,
          maxLength: 200,
          decoration: const InputDecoration(
            labelText: 'Reason (the student sees it)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Reject'),
          ),
        ],
      ),
    );
    controller.dispose();
    return reason;
  }
}
