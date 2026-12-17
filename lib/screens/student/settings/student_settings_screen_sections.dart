part of 'student_settings_screen.dart';

extension _SettingsSections on StudentSettingsScreen {
  List<Widget> _securitySection(BuildContext context) {
    return [
      // PIN: changing it needs a sign-in just now.
      SettingsSectionLabel(text: 'Security'),
      const SizedBox(height: 8),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'PIN',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              Text(
                'You enter your PIN each time you sign in. To change it '
                'you sign in again first.',
                style: AppTypography.caption(context),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                icon: const Icon(Icons.pin, size: 18),
                label: const Text('Change PIN'),
                onPressed: () => _changePin(context),
              ),
            ],
          ),
        ),
      ),
    ];
  }

  List<Widget> _sessionSection(BuildContext context) {
    return [
      // Sign out — the borrowed-phone solution
      SettingsSectionLabel(text: 'Session'),
      const SizedBox(height: 8),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Sign out',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              Text(
                'Signs you out and removes downloaded files from this device. '
                'Use it on a shared device.',
                style: AppTypography.caption(context),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.error,
                  side: const BorderSide(color: AppColors.error),
                ),
                icon: const Icon(Icons.exit_to_app, size: 18),
                label: const Text('Sign out'),
                onPressed: () => _confirmSignOut(context),
              ),
            ],
          ),
        ),
      ),
    ];
  }
}
