import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/router/app_routes.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/tutor_provider.dart';
import '../../../widgets/staff/notice_drawer_widgets.dart' show DrawerMenuButton;
import '../../../widgets/device/device_access_tiles.dart';
import '../../../widgets/tutor/tutor_drawer.dart';
import '../../../widgets/profile/profile_avatar.dart';

/// Tutor settings: account details, log out, and resigning.
class TutorSettingsScreen extends StatefulWidget {
  const TutorSettingsScreen({super.key});

  @override
  State<TutorSettingsScreen> createState() => _TutorSettingsScreenState();
}

class _TutorSettingsScreenState extends State<TutorSettingsScreen> {
  final _tutorProvider = TutorProvider();

  @override
  void dispose() {
    _tutorProvider.dispose();
    super.dispose();
  }

  void _say(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _logOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Log out?'),
        content: const Text('You will need to sign in again to continue.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Log out'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await context.read<AuthProvider>().signOut();
    // go, not push: nobody can go back into the app after logging out.
    if (mounted) context.go(AppRoutes.roleSelect);
  }

  Future<void> _resign(String tutorId) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Terminate your account?'),
        content: const Text(
          'This records that you have resigned. You lose access as a tutor '
          'and your files pass to the school. Your work stays on record for '
          'the Registrar to review. Only the Principal or Deputy Principal '
          'can reinstate you.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(c).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(c).pop(true),
            child: const Text('Terminate'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await _tutorProvider.selfTerminate(tutorId);
      // The router redirects.
    } on AppFailure catch (e) {
      _say(e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final tutor = auth.tutorAccount;
    final tutorId = auth.firebaseUser?.uid;

    return Scaffold(
      appBar: AppBar(
        leading: const DrawerMenuButton(),
        title: const Text('Settings'),
      ),
      drawer: const TutorDrawer(current: TutorDrawerPage.settings),
      body: ListView(
        children: [
          if (tutor != null)
            ListTile(
              leading: ProfileAvatar(uid: tutor.id, name: tutor.name),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push(AppRoutes.tutorProfile),
              title: Text(tutor.name),
              subtitle: Text('Tutor\n${tutor.email}'),
              isThreeLine: true,
            ),
          const Divider(),
          const DeviceAccessTiles(),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.logout),
            title: const Text('Log out'),
            onTap: _logOut,
          ),
          const Divider(),
          if (tutorId != null)
            ListTile(
              leading: const Icon(Icons.exit_to_app, color: Colors.red),
              title: const Text(
                'Terminate my account',
                style: TextStyle(color: Colors.red),
              ),
              subtitle: const Text('Resign. Your files pass to the school.'),
              onTap: () => _resign(tutorId),
            ),
        ],
      ),
    );
  }
}
