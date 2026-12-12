import 'package:shared_preferences/shared_preferences.dart';

import '../repositories/registration_repository.dart';
import 'device_access_api.dart';

/// What the entry screen offers. "Continue without login" (Public) is always
/// there, so it is not listed here.
class EntryOptions {
  final bool showStaff;
  final bool showStudent;

  /// A small "Staff access" link for a phone the school does not know, once
  /// registration is closed.
  final bool showStaffAccessLink;

  const EntryOptions({
    required this.showStaff,
    required this.showStudent,
    required this.showStaffAccessLink,
  });

  /// When the app cannot check (no internet, first launch).
  static const unchecked = EntryOptions(
    showStaff: false,
    showStudent: true,
    showStaffAccessLink: true,
  );

  /// DEVICE_ACCESS_PLAN.md, "Behaviour":
  ///
  /// | Device                      | Open                  | Closed                     |
  /// | Recognised staff or tutor   | Staff, Student        | Staff                      |
  /// | Any other device            | Staff, Student        | Student, "Staff access"    |
  factory EntryOptions.decide({required bool open, required bool recognised}) {
    if (recognised) {
      return EntryOptions(
        showStaff: true,
        showStudent: open,
        showStaffAccessLink: false,
      );
    }
    return EntryOptions(
      showStaff: open,
      showStudent: true,
      showStaffAccessLink: !open,
    );
  }

  /// Three characters, one per option, for [SharedPreferences].
  String encode() =>
      '${showStaff ? 1 : 0}${showStudent ? 1 : 0}${showStaffAccessLink ? 1 : 0}';

  static EntryOptions? decode(String? text) {
    if (text == null || !RegExp(r'^[01]{3}$').hasMatch(text)) return null;
    return EntryOptions(
      showStaff: text[0] == '1',
      showStudent: text[1] == '1',
      showStaffAccessLink: text[2] == '1',
    );
  }
}

/// Works out the entry screen. A recognised device remembers its last answer,
/// so it still gets its Staff entry when it cannot check; any other device that
/// cannot check gets [EntryOptions.unchecked].
class EntryAccess {
  EntryAccess._();

  static const _prefsKey = 'entry_last_options';
  static const _wait = Duration(seconds: 6);

  /// [open] and [recognised] are injectable for tests; they return null when
  /// the answer could not be had.
  static Future<EntryOptions> load({
    Future<bool?> Function()? open,
    Future<bool?> Function()? recognised,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final isOpen = await _orNull(open ?? RegistrationRepository().fetchOpenOrNull);
    final isRecognised = await _orNull(recognised ?? _askWorker);

    if (isOpen != null && isRecognised != null) {
      final options = EntryOptions.decide(open: isOpen, recognised: isRecognised);
      if (isRecognised) {
        await prefs.setString(_prefsKey, options.encode());
      } else {
        await prefs.remove(_prefsKey);
      }
      return options;
    }
    return fallback(prefs.getString(_prefsKey));
  }

  /// What to show when the check failed, given what a recognised device kept.
  static EntryOptions fallback(String? remembered) =>
      EntryOptions.decode(remembered) ?? EntryOptions.unchecked;

  static Future<bool?> _askWorker() async {
    final api = DeviceAccessApi();
    try {
      return await api.isRecognised();
    } finally {
      api.close();
    }
  }

  static Future<bool?> _orNull(Future<bool?> Function() ask) async {
    try {
      return await ask().timeout(_wait);
    } catch (_) {
      return null;
    }
  }
}
