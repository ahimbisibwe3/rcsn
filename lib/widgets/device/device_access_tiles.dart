import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../../data/services/auth_service.dart';
import '../../data/services/device_access_api.dart';
import 'device_access_flow.dart';

/// Settings entries for staff, directors and tutors: change the access code
/// and see or remove remembered devices.
class DeviceAccessTiles extends StatelessWidget {
  const DeviceAccessTiles({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        ListTile(
          leading: const Icon(Icons.password),
          title: const Text('Change access code'),
          subtitle: const Text('Needs your password or Google again'),
          onTap: () => _changeCode(context),
        ),
        ListTile(
          leading: const Icon(Icons.devices),
          title: const Text('My devices'),
          subtitle: const Text('Devices remembered for your account'),
          onTap: () => showModalBottomSheet<void>(
            context: context,
            isScrollControlled: true,
            builder: (_) => const _DevicesSheet(),
          ),
        ),
      ],
    );
  }

  Future<void> _changeCode(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final api = DeviceAccessApi();
    try {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Change access code?'),
          content: const Text(
            'Your old code stops working at once. You will get a new one to save.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Continue'),
            ),
          ],
        ),
      );
      if (ok != true || !context.mounted) return;
      if (!await _signInAgain(context)) return;
      await api.refreshSignIn();
      final code = await api.createCode();
      if (!context.mounted) return;
      await DeviceAccessFlow.showCodeDialog(context, code);
      await api.confirmCode();
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(DeviceAccessFlow.messageFor(e))));
    } finally {
      api.close();
    }
  }

  /// Asks for the password again, or shows the Google chooser for Google
  /// accounts. False if cancelled.
  Future<bool> _signInAgain(BuildContext context) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return false;
    final viaGoogle = user.providerData.any((p) => p.providerId == 'google.com') &&
        !user.providerData.any((p) => p.providerId == 'password');
    AuthCredential? credential;
    if (viaGoogle) {
      credential = await AuthService().pickGoogleCredential();
    } else {
      final password = await _askPassword(context);
      if (password == null || user.email == null) return false;
      credential = EmailAuthProvider.credential(
        email: user.email!,
        password: password,
      );
    }
    if (credential == null) return false;
    try {
      await user.reauthenticateWithCredential(credential);
      return true;
    } on FirebaseAuthException {
      throw const DeviceAccessFailure(
        'That password or account was not accepted.',
        401,
      );
    }
  }

  Future<String?> _askPassword(BuildContext context) {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Enter your password'),
        content: TextField(
          controller: controller,
          obscureText: true,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Password'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, controller.text),
            child: const Text('Continue'),
          ),
        ],
      ),
    ).whenComplete(controller.dispose);
  }
}

class _DevicesSheet extends StatefulWidget {
  const _DevicesSheet();

  @override
  State<_DevicesSheet> createState() => _DevicesSheetState();
}

class _DevicesSheetState extends State<_DevicesSheet> {
  final _api = DeviceAccessApi();
  late Future<List<RememberedDevice>> _devices = _api.devices();

  @override
  void dispose() {
    _api.close();
    super.dispose();
  }

  void _reload() => setState(() => _devices = _api.devices());

  Future<void> _remove(RememberedDevice device) async {
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove this device?'),
        content: Text(
          device.current
              ? 'This is the device you are using. After removing it you will '
                  'need your access code to use it again once registration is closed.'
              : 'It will need your access code to be used again once registration is closed.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _api.removeDevice(device.id);
      if (mounted) _reload();
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(DeviceAccessFlow.messageFor(e))));
    }
  }

  Future<void> _rememberThis() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await DeviceAccessFlow.rememberThisDevice(context, _api);
      if (mounted) _reload();
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(DeviceAccessFlow.messageFor(e))));
    }
  }

  String _when(DateTime? date) =>
      date == null ? '' : DateFormat('d MMM yyyy').format(date.toLocal());

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.7),
        child: FutureBuilder<List<RememberedDevice>>(
          future: _devices,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Padding(
                padding: const EdgeInsets.all(24),
                child: Text(DeviceAccessFlow.messageFor(snapshot.error!)),
              );
            }
            if (!snapshot.hasData) {
              return const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            final devices = snapshot.data!;
            return ListView(
              shrinkWrap: true,
              children: [
                const ListTile(title: Text('My devices')),
                if (devices.isEmpty)
                  const ListTile(title: Text('No devices are remembered yet.')),
                for (final device in devices)
                  ListTile(
                    leading: const Icon(Icons.smartphone),
                    title: Text(device.current ? '${device.name} (this device)' : device.name),
                    subtitle: Text('Added ${_when(device.createdAt)}'),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline),
                      tooltip: 'Remove',
                      onPressed: () => _remove(device),
                    ),
                  ),
                if (!devices.any((d) => d.current))
                  ListTile(
                    leading: const Icon(Icons.add),
                    title: const Text('Remember this device'),
                    onTap: _rememberThis,
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
