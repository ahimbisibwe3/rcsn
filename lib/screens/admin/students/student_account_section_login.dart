part of 'student_account_section.dart';

extension StudentAccountSectionLogin on StudentAccountSection {
  /// Issues a code. A student who already has an account gets a 409, and then
  /// the Registrar must confirm a reset (which cuts the old account off).
  Future<void> _issueCode(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final api = StudentAccountApi();
    try {
      ({String code, DateTime expiresAt}) issued;
      try {
        issued = await api.issueActivationCode(studentNumber);
      } on StudentAccountFailure catch (e) {
        if (e.status != 409) rethrow;
        if (!context.mounted || !await _confirmReset(context)) return;
        issued = await api.issueActivationCode(studentNumber, reset: true);
      }
      if (context.mounted) await _showCode(context, issued);
    } on AppFailure catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      api.close();
    }
  }

  Future<bool> _confirmReset(BuildContext context) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset this account?'),
        content: const Text(
          'This student already has an account. Resetting signs them out '
          'everywhere, stops any parent or guardian session, and issues a new '
          'code. The student activates again with it.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
    return sure == true;
  }

  Future<void> _block(BuildContext context) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Block this account?'),
        content: const Text(
          'The student and any parent or guardian are signed out and cannot '
          'sign in. Issue a new activation code to let the student back in.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Block'),
          ),
        ],
      ),
    );
    if (sure != true || !context.mounted) return;
    await _run(
      context,
      'Account blocked.',
      (api) => api.blockAccount(studentNumber),
    );
  }

  /// The code is shown once, for the admission form.
  Future<void> _showCode(
    BuildContext context,
    ({String code, DateTime expiresAt}) issued,
  ) {
    final code = issued.code;
    final grouped = '${code.substring(0, 4)}-${code.substring(4)}';
    final until = issued.expiresAt.toLocal();
    final time = TimeOfDay.fromDateTime(until).format(context);
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => PopScope(
        canPop: false,
        child: AlertDialog(
          title: const Text('Activation code'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Admission number: $studentNumber'),
              const SizedBox(height: 12),
              Center(
                child: SelectableText(
                  grouped,
                  style: const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 3,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Shown once. It works once and expires on '
                '${until.day}/${until.month}/${until.year} at $time. Put it on '
                'the student\u2019s admission form.',
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Clipboard.setData(ClipboardData(text: code)),
              child: const Text('Copy'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Done'),
            ),
          ],
        ),
      ),
    );
  }
}
