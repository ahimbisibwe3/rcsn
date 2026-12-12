import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:google_mlkit_document_scanner/google_mlkit_document_scanner.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/utils/photo_shrink.dart';
import '../../data/models/school_bio.dart';
import 'photo_crop_screen.dart';

enum _Source { gallery, camera, scan }

/// The one way a photo is chosen: storage everywhere, camera and printed
/// passport scanning on Android, then a crop and shrink. Null when cancelled
/// or unusable.
Future<Uint8List?> pickPhoto(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);
  void failed() => messenger.showSnackBar(const SnackBar(
        content: Text('That picture could not be used. Choose another.'),
      ));

  var source = _Source.gallery;
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    final chosen = await showModalBottomSheet<_Source>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (value, icon, label) in const [
              (_Source.gallery, Icons.photo_library, 'Choose from phone'),
              (_Source.camera, Icons.photo_camera, 'Take a photo'),
              (_Source.scan, Icons.document_scanner, 'Scan a passport photo'),
            ])
              ListTile(
                leading: Icon(icon),
                title: Text(label),
                onTap: () => Navigator.of(ctx).pop(value),
              ),
          ],
        ),
      ),
    );
    if (chosen == null) return null;
    source = chosen;
  }

  Uint8List? data;
  try {
    data = await _read(source);
  } catch (_) {
    failed();
    return null;
  }
  if (data == null) return null;

  final cropped = await navigator.push<Uint8List>(
    MaterialPageRoute(builder: (_) => PhotoCropScreen(bytes: data!)),
  );
  if (cropped == null) return null;
  final small = await compute(shrinkPhoto, cropped);
  if (small == null || small.length > maxImageBytes) {
    failed();
    return null;
  }
  return small;
}

Future<Uint8List?> _read(_Source source) async {
  switch (source) {
    case _Source.gallery:
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['jpg', 'jpeg', 'png'],
        withData: true,
      );
      return result?.files.single.bytes;
    case _Source.camera:
      final file = await ImagePicker().pickImage(
        source: ImageSource.camera,
        maxWidth: 1600,
        maxHeight: 1600,
      );
      return file?.readAsBytes();
    case _Source.scan:
      // Finds the edges of the printed photo and crops to them.
      final scanner = DocumentScanner(
        options: DocumentScannerOptions(
          documentFormat: DocumentFormat.jpeg,
          mode: ScannerMode.full,
          pageLimit: 1,
          isGalleryImport: true,
        ),
      );
      try {
        final images = (await scanner.scanDocument()).images;
        return images.isEmpty ? null : await XFile(images.first).readAsBytes();
      } finally {
        await scanner.close();
      }
  }
}
