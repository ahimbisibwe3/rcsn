part of 'student_account_section.dart';

/// The activation code (shown once) and the ways to send the admission-form
/// link: the phone's own SMS app with the student's number and the message
/// filled in (the Registrar taps Send), or on a PC a QR that opens the same
/// message on the Registrar's phone. The code is not in the message: it is on
/// the form behind the single-use link.
class _ActivationCodeDialog extends StatefulWidget {
  final String studentNumber;
  final ActivationIssued issued;
  const _ActivationCodeDialog(this.studentNumber, this.issued);

  @override
  State<_ActivationCodeDialog> createState() => _ActivationCodeDialogState();
}

class _ActivationCodeDialogState extends State<_ActivationCodeDialog> {
  bool _qr = false;

  String get _grouped =>
      '${widget.issued.code.substring(0, 4)}-${widget.issued.code.substring(4)}';

  String get _message =>
      'RCSN: download your admission form here: ${widget.issued.link} '
      'Valid 24 hours.';

  Uri get _sms => Uri.parse(
    'sms:${widget.issued.phone}?body=${Uri.encodeComponent(_message)}',
  );

  Future<void> _send() async {
    final messenger = ScaffoldMessenger.of(context);
    if (Platform.isWindows) {
      setState(() => _qr = true);
      return;
    }
    final opened = await launchUrl(_sms);
    if (!opened) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not open the messages app.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final issued = widget.issued;
    final until = issued.expiresAt.toLocal();
    final time = TimeOfDay.fromDateTime(until).format(context);
    final hasPhone = issued.phone.trim().isNotEmpty;
    return AlertDialog(
      title: const Text('Activation code'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Admission number: ${widget.studentNumber}'),
            const SizedBox(height: 12),
            Center(
              child: SelectableText(
                _grouped,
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
              '${until.day}/${until.month}/${until.year} at $time. The student '
              'gets it on their admission form, through the link below.',
            ),
            const SizedBox(height: 12),
            if (!hasPhone)
              const Text(
                'No phone number is on file for this student. Add it in their '
                'contacts, then issue a new code to send the link.',
              )
            else ...[
              Text('Send the link to ${issued.phone}'),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: _send,
                icon: const Icon(Icons.sms_outlined),
                label: Text(Platform.isWindows ? 'Show QR' : 'Send by SMS'),
              ),
              if (_qr) ...[
                const SizedBox(height: 12),
                Center(
                  child: QrImageView(
                    data: _sms.toString(),
                    size: 220,
                    backgroundColor: Colors.white,
                  ),
                ),
                const Text(
                  'Scan with your phone. The messages app opens with the '
                  'student\u2019s number and the message ready: tap Send.',
                ),
              ],
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Clipboard.setData(ClipboardData(text: issued.code)),
          child: const Text('Copy code'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Done'),
        ),
      ],
    );
  }
}
