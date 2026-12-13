import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_failure.dart';
import '../../../data/models/student_claim_request.dart';
import '../../../data/services/student_account_api.dart';
import '../../../widgets/common/app_empty_state.dart';
import '../../../widgets/common/app_error_display.dart';
import '../../../widgets/common/app_loading_indicator.dart';
import 'student_request_card.dart';

/// Registrar and Principal level: students whose details did not match and who
/// asked for their account to be checked. Approving links the account without
/// the date of birth matching, so the person's identity must be confirmed
/// outside the app first.
class StudentRequestsScreen extends StatefulWidget {
  const StudentRequestsScreen({super.key});

  @override
  State<StudentRequestsScreen> createState() => _StudentRequestsScreenState();
}

class _StudentRequestsScreenState extends State<StudentRequestsScreen> {
  final _api = StudentAccountApi();
  late Future<List<StudentClaimRequest>> _requests = _api.waitingRequests();
  bool _busy = false;

  @override
  void dispose() {
    _api.close();
    super.dispose();
  }

  void _reload() => setState(() => _requests = _api.waitingRequests());

  Future<void> _decide(
    StudentClaimRequest request, {
    required bool approve,
  }) async {
    final reason = approve ? '' : await _askReason();
    if (!approve && reason == null) return;
    if (approve && !await _confirmApprove(request)) return;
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

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Account requests')),
        body: FutureBuilder<List<StudentClaimRequest>>(
          future: _requests,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              final error = snapshot.error;
              return AppErrorDisplay(
                failure: error is AppFailure
                    ? error
                    : UnknownFailure(error.toString()),
                onRetry: _reload,
              );
            }
            final list = snapshot.data;
            if (list == null) return const AppLoadingIndicator();
            if (list.isEmpty) {
              return const AppEmptyState(
                icon: Icons.how_to_reg,
                title: 'No requests',
                message: 'Students whose details did not match, and who '
                    'asked you to check them, appear here.',
              );
            }
            return RefreshIndicator(
              onRefresh: () async => _reload(),
              child: ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  for (final request in list)
                    StudentRequestCard(
                      request: request,
                      busy: _busy,
                      onApprove: () => _decide(request, approve: true),
                      onReject: () => _decide(request, approve: false),
                    ),
                ],
              ),
            );
          },
        ),
      );
}
