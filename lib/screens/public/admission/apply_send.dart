// ignore_for_file: invalid_use_of_protected_member

part of 'apply_screen.dart';

/// Sends the application: the form, then each file, then submit. A retry after
/// a failure carries on with the same draft if the form has not changed.
extension _ApplySend on _ApplyScreenState {
  Future<void> _send() async {
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final form = _form.toJson();
      final encoded = jsonEncode(form);
      if (_draft == null || encoded != _draftForm) {
        _draft = await _api.start(form);
        _draftForm = encoded;
        _uploaded.clear();
      }
      final draft = _draft!;
      await _api.uploadPhoto(draft, _form.photo!);
      // Take away what was removed since the last try.
      for (final old in _uploaded.keys.toList()) {
        if (!_form.documents.contains(old)) {
          await _api.removeDocument(draft, _uploaded[old]!);
          _uploaded.remove(old);
        }
      }
      for (final document in _form.documents) {
        _uploaded[document] ??=
            await _api.uploadDocument(draft, document.name, document.bytes);
      }
      final proof = _form.paymentProof;
      if (_form.payMethod != 'school' && proof != null) {
        await _api.uploadPaymentProof(draft, proof.name, proof.bytes);
      }
      final reference = await _api.submit(draft, _form.payment);
      // Sent, so the saved copy is no longer needed.
      await AdmissionDraftStore.clear();
      // Kept so the status screen can fill itself in. Not essential.
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(admissionReferenceKey, reference);
      } catch (_) {}
      if (mounted) setState(() => _reference = reference);
    } on AdmissionFailure catch (e) {
      // The draft is gone (left too long): the next try starts a new one.
      if (e.status == 404) _draft = null;
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Widget _done() => ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const Icon(Icons.check_circle, size: 56, color: AppColors.success),
          const SizedBox(height: 12),
          const Text('Application submitted', textAlign: TextAlign.center),
          const SizedBox(height: 12),
          SelectableText(
            _reference!,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 8),
          Text(
            'Write this number down. You need it, with your phone number, to '
            'check your application.\n\n'
            '${_form.payMethod == 'school' ? 'Pay the application fee at the school.' : 'The school will check your payment. Your receipt is available once it is confirmed.'}',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: () => saveToPhone(
              context,
              'Application $_reference.pdf',
              buildAdmissionPdf(
                title: 'Application for admission',
                rows: _form.pdfRows(_reference!),
                photo: _form.photo,
              ),
            ),
            icon: const Icon(Icons.download),
            label: const Text('Download application (PDF)'),
          ),
          OutlinedButton.icon(
            onPressed: () => printPdf(
              context,
              'Application $_reference',
              buildAdmissionPdf(
                title: 'Application for admission',
                rows: _form.pdfRows(_reference!),
                photo: _form.photo,
              ),
            ),
            icon: const Icon(Icons.print),
            label: const Text('Print application'),
          ),
          TextButton(
            onPressed: () =>
                context.pushReplacement(AppRoutes.publicApplicationStatus),
            child: const Text('Check application status'),
          ),
        ],
      );
}
