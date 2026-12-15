import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

typedef SavedAdmissionDraft = ({
  int step,
  DateTime savedAt,
  Map<String, dynamic> form,
});

/// A half-filled application kept on this device, so closing the app does not
/// lose it. Only what was typed or chosen is kept: not the photo, documents or
/// payment screenshot, which are picked again. Forgotten after a week.
class AdmissionDraftStore {
  const AdmissionDraftStore._();

  static const key = 'admission_form_draft';
  static const keepFor = Duration(days: 7);

  static Future<void> save(
    int step,
    Map<String, dynamic> form, {
    DateTime? now,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      key,
      jsonEncode({
        'step': step,
        'savedAt': (now ?? DateTime.now()).toIso8601String(),
        'form': form,
      }),
    );
  }

  /// The saved form, or null if there is none, it is older than a week, or it
  /// cannot be read.
  static Future<SavedAdmissionDraft?> load({DateTime? now}) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(key);
    if (raw == null) return null;
    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      final savedAt = DateTime.parse(data['savedAt'] as String);
      if ((now ?? DateTime.now()).difference(savedAt) > keepFor) {
        await clear();
        return null;
      }
      return (
        step: ((data['step'] as num).toInt()).clamp(0, 3),
        savedAt: savedAt,
        form: (data['form'] as Map).cast<String, dynamic>(),
      );
    } catch (_) {
      await clear();
      return null;
    }
  }

  static Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(key);
  }
}
