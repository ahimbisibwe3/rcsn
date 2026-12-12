import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

bool get _isDesktop =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.linux ||
        defaultTargetPlatform == TargetPlatform.macOS);

/// Save [bytes] where the user picks. Desktop picker only returns a path, so
/// write it here.
Future<void> saveToPhone(
  BuildContext context,
  String fileName,
  Uint8List bytes,
) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    var path = await FilePicker.platform
        .saveFile(fileName: fileName, bytes: bytes);
    if (path != null) {
      if (_isDesktop) {
        // Keep the extension if the user typed a name without one.
        final dot = fileName.lastIndexOf('.');
        if (dot != -1 && !path.toLowerCase().endsWith(
            fileName.substring(dot).toLowerCase())) {
          path = '$path${fileName.substring(dot)}';
        }
        await File(path).writeAsBytes(bytes, flush: true);
      }
      messenger.showSnackBar(SnackBar(content: Text('Saved $fileName')));
    }
  } catch (_) {
    messenger.showSnackBar(
      const SnackBar(content: Text('Could not save the file.')),
    );
  }
}
