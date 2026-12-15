import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';

/// Opens the system print dialog for [bytes], a PDF, like the website's Print
/// button. If printing is not available, the PDF can still be saved and printed.
Future<void> printPdf(
  BuildContext context,
  String name,
  Uint8List bytes,
) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await Printing.layoutPdf(name: name, onLayout: (_) async => bytes);
  } catch (_) {
    messenger.showSnackBar(
      const SnackBar(
        content: Text('Could not open printing. Save the PDF and print it.'),
      ),
    );
  }
}
