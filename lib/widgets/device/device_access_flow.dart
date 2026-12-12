import 'package:firebase_auth/firebase_auth.dart' hide AuthProvider;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/errors/app_failure.dart';
import '../../data/repositories/registration_repository.dart';
import '../../data/services/device_access_api.dart';
import '../../providers/auth_provider.dart';

/// Whether a sign-in on this phone needs the access code first.
enum DeviceGate {
  /// A phone this person already uses, or registration is open.
  none,

  /// A new phone and registration is closed: the code is required.
  askCode,

  /// Registration could not be read; try again at the next opening.
  tryLater,
}

/// What staff, directors and tutors see after signing in: their personal access
/// code (until they confirm saving it) and the "Remember this device?" question.
class DeviceAccessFlow {
  DeviceAccessFlow._();

  static String? _doneFor;
  static bool _running = false;

  /// A phone this person already uses never asks for the code. A new phone asks
  /// only once registration is closed.
  static DeviceGate decideGate({
    required bool deviceKnown,
    required bool? registrationOpen,
  }) {
    if (deviceKnown) return DeviceGate.none;
    if (registrationOpen == null) return DeviceGate.tryLater;
    return registrationOpen ? DeviceGate.none : DeviceGate.askCode;
  }

  static String _rememberKey(String uid) => 'device_remember_$uid';

  /// Runs once per sign-in, a moment after the home screen first shows. Any
  /// failure (offline, server down) is skipped quietly and tried again the
  /// next time a home screen opens.
  static void runOnce(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null || _doneFor == uid || _running || !context.mounted) return;
      _running = true;
      final api = DeviceAccessApi();
      try {
        if (!await _passGate(context, api, uid)) return;
        if (!context.mounted) return;
        await _ensureCode(context, api);
        if (!context.mounted) return;
        await _ensureDevice(context, api, uid);
        _doneFor = uid;
      } catch (_) {
        // Try again at the next opening.
      } finally {
        _running = false;
        api.close();
      }
    });
  }

  /// On a new phone, once registration is closed, nobody gets in without their
  /// access code: the person is signed out if they cancel or are locked out.
  /// Using the code also remembers the phone and shows the replacement code.
  /// Returns false when the person was signed out. Any other trouble (offline,
  /// server down) throws, so [runOnce] asks again at the next opening.
  static Future<bool> _passGate(
    BuildContext context,
    DeviceAccessApi api,
    String uid,
  ) async {
    final known = (await api.devices()).any((d) => d.current);
    final open = known ? true : await RegistrationRepository().fetchOpenOrNull();
    switch (decideGate(deviceKnown: known, registrationOpen: open)) {
      case DeviceGate.none:
        return true;
      case DeviceGate.tryLater:
        throw StateError('Registration could not be read.');
      case DeviceGate.askCode:
        break;
    }
    if (!context.mounted) return false;
    final messenger = ScaffoldMessenger.of(context);
    final auth = context.read<AuthProvider>();
    var message = 'An access code is needed to use a new device.';
    var remembered = false;
    try {
      remembered = await rememberThisDevice(context, api);
    } on DeviceAccessFailure catch (e) {
      if (e.status != 429) rethrow;
      message = e.message;
    }
    if (remembered) {
      // The code already remembered this phone, so do not ask again.
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_rememberKey(uid), 'yes');
      return true;
    }
    messenger.showSnackBar(SnackBar(content: Text(message)));
    await auth.signOut();
    return false;
  }

  // The code is never kept on the server in readable form, so a code that was
  // issued but not confirmed (app closed first) is replaced by a fresh one.
  static Future<void> _ensureCode(BuildContext context, DeviceAccessApi api) async {
    final status = await api.codeStatus();
    if (status.exists && status.confirmed) return;
    final code = await api.createCode();
    if (!context.mounted) return;
    await showCodeDialog(context, code);
    await api.confirmCode();
  }

  static Future<void> _ensureDevice(
    BuildContext context,
    DeviceAccessApi api,
    String uid,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final answer = prefs.getString(_rememberKey(uid));
    if (answer == 'no') return;
    if (answer == null) {
      final yes = await askRemember(context);
      await prefs.setString(_rememberKey(uid), yes ? 'yes' : 'no');
      if (!yes || !context.mounted) return;
    }
    if (!context.mounted) return;
    await rememberThisDevice(context, api);
  }

  /// Asks "Remember this device?". Returns true for yes.
  static Future<bool> askRemember(BuildContext context) async {
    final yes = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Remember this device?'),
        content: const Text(
          'Only remembered devices show the Staff entry once registration is '
          'closed. Choose Yes only on your own phone or computer.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Not now'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Yes, remember'),
          ),
        ],
      ),
    );
    return yes == true;
  }

  /// Registers this device. If the school has closed registration the access
  /// code is asked for; using it gives a new code, which is shown and saved.
  /// Returns true when the device is remembered.
  static Future<bool> rememberThisDevice(
    BuildContext context,
    DeviceAccessApi api,
  ) async {
    String? code;
    while (true) {
      try {
        final result = await api.registerDevice(code: code);
        if (result.newCode != null && context.mounted) {
          await showCodeDialog(context, result.newCode!, afterUse: true);
          await api.confirmCode();
        }
        return true;
      } on DeviceAccessFailure catch (e) {
        if (e.status != 403 || !context.mounted) rethrow;
        // Registration is closed, or the code was wrong: ask for the code.
        final typed = await askForCode(context, error: code == null ? null : e.message);
        if (typed == null) return false;
        code = typed;
      }
    }
  }

  /// Shows a code once and does not close until the person says they saved it.
  static Future<void> showCodeDialog(
    BuildContext context,
    String code, {
    bool afterUse = false,
  }) {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => PopScope(
        canPop: false,
        child: AlertDialog(
          title: Text(afterUse ? 'Your new access code' : 'Your access code'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                afterUse
                    ? 'The code you used no longer works. Save this new one.'
                    : 'You need this code to get into the Staff area on a new '
                        'phone or computer. It is shown only once.',
              ),
              const SizedBox(height: 16),
              Center(
                child: SelectableText(
                  grouped(code),
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 2,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              const Text('Write it down or keep it in a safe place.'),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Clipboard.setData(ClipboardData(text: code)),
              child: const Text('Copy'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('I have saved it'),
            ),
          ],
        ),
      ),
    );
  }

  /// "ABCD EFGH JKLM": easier to read and to copy down.
  static String grouped(String code) => [
        for (var i = 0; i < code.length; i += 4)
          code.substring(i, i + 4 > code.length ? code.length : i + 4),
      ].join(' ');

  /// Asks for the access code. Null if cancelled.
  static Future<String?> askForCode(BuildContext context, {String? error}) {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Access code'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Enter your personal access code to use this device.'),
            if (error != null) ...[
              const SizedBox(height: 8),
              Text(error, style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
            ],
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              autofocus: true,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(labelText: 'Access code'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Continue'),
          ),
        ],
      ),
    ).whenComplete(controller.dispose);
  }

  /// A message for the person; failures here are always plain sentences.
  static String messageFor(Object error) =>
      error is AppFailure ? error.message : 'Something went wrong. Please try again.';
}
