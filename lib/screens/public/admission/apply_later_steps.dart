// ignore_for_file: invalid_use_of_protected_member

part of 'apply_screen.dart';

const _documentTypes = ['jpg', 'jpeg', 'png', 'heic', 'pdf'];
const _documentMax = 3 * 1024 * 1024;
const _documentsTotalMax = 6 * 1024 * 1024;
const _documentsMax = 6;
const _proofTypes = ['jpg', 'jpeg', 'png'];
const _proofMax = 3 * 1024 * 1024;

/// Steps 3 and 4: grades and documents, then the fee.
extension _ApplyLaterSteps on _ApplyScreenState {
  List<Widget> _gradesStep() => [
        _field(_form.previousSchool, 'Previous school attended'),
        _field(_form.indexNumber, 'UNEB index number'),
        _heading('Subject grades, as on your result slip'),
        for (final subject in _form.subjects)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: DropdownButtonFormField<String>(
              key: ValueKey(subject),
              initialValue: _form.grades[subject],
              decoration: InputDecoration(labelText: subject),
              items: [
                for (final g in kGrades)
                  DropdownMenuItem(value: g, child: Text(g)),
              ],
              onChanged: (g) {
                if (g != null) _form.grades[subject] = g;
              },
            ),
          ),
        Row(
          children: [
            Expanded(child: _field(_form.newSubject, 'Another subject')),
            IconButton(
              icon: const Icon(Icons.add),
              tooltip: 'Add subject',
              onPressed: _addSubject,
            ),
          ],
        ),
        _heading('Result slips and certificates (3 MB each, 6 MB in total)'),
        for (final document in _form.documents)
          ListTile(
            leading: const Icon(Icons.description),
            title: Text(document.name),
            trailing: IconButton(
              icon: const Icon(Icons.delete),
              tooltip: 'Remove',
              onPressed: () =>
                  setState(() => _form.documents.remove(document)),
            ),
          ),
        OutlinedButton.icon(
          onPressed: _pickDocument,
          icon: const Icon(Icons.attach_file),
          label: const Text('Attach a photo or PDF'),
        ),
      ];

  void _addSubject() {
    final name = _form.newSubject.text.trim();
    final taken = _form.subjects
        .any((s) => s.toLowerCase() == name.toLowerCase());
    if (name.length < 2 || taken || _form.subjects.length >= 15) return;
    setState(() {
      _form.subjects.add(name);
      _form.newSubject.clear();
    });
  }

  Future<void> _pickDocument() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: _documentTypes,
      withData: true,
    );
    final file = result?.files.single;
    final bytes = file?.bytes;
    if (file == null || bytes == null || !mounted) return;

    final total = _form.documents
        .fold<int>(bytes.length, (sum, d) => sum + d.bytes.length);
    String? problem;
    if (!_documentTypes.contains((file.extension ?? '').toLowerCase())) {
      problem = 'Attach a photo (JPG, PNG, HEIC) or a PDF.';
    } else if (bytes.isEmpty || bytes.length > _documentMax) {
      problem = '${file.name} is empty or larger than 3 MB.';
    } else if (total > _documentsTotalMax ||
        _form.documents.length >= _documentsMax) {
      problem = 'You can attach up to 6 documents, 6 MB together.';
    }
    setState(() {
      _error = problem == null ? null : UnknownFailure(problem);
      if (problem == null) {
        _form.documents.add((name: file.name, bytes: bytes));
      }
    });
  }

  Future<void> _pickProof() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: _proofTypes,
      withData: true,
    );
    final file = result?.files.single;
    final bytes = file?.bytes;
    if (file == null || bytes == null || !mounted) return;
    String? problem;
    if (!_proofTypes.contains((file.extension ?? '').toLowerCase())) {
      problem = 'The screenshot must be a JPG or PNG picture.';
    } else if (bytes.isEmpty || bytes.length > _proofMax) {
      problem = '${file.name} is empty or larger than 3 MB.';
    }
    setState(() {
      _error = problem == null ? null : UnknownFailure(problem);
      if (problem == null) _form.paymentProof = (name: file.name, bytes: bytes);
    });
  }

  List<Widget> _paymentStep() => [
        _heading('Application fee: UGX ${_payment!.amount} (not refundable)'),
        for (final to in _payment!.methods)
          Card(
            child: ListTile(
              title: Text(methodLabel(to.method)),
              subtitle: SelectableText('${to.number}\n${to.name}'),
            ),
          ),
        if (_payment!.methods.isNotEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text(
              'Send the money first, then enter the details from the message '
              'you receive.',
            ),
          ),
        Wrap(
          spacing: 8,
          children: [
            for (final method in {
              for (final to in _payment!.methods) to.method,
              'school',
            })
              ChoiceChip(
                label: Text(
                  method == 'school' ? 'Pay at the school' : methodLabel(method),
                ),
                selected: _form.payMethod == method,
                onSelected: (_) => setState(() => _form.payMethod = method),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (_form.payMethod != 'school') ...[
          _field(_form.payerPhone, 'Number you paid from',
              type: TextInputType.phone),
          _field(_form.transactionId, 'Transaction ID'),
          const SizedBox(height: 4),
          const Text(
            'Attach a screenshot of the payment message you received '
            '(JPG or PNG, 3 MB at most).',
          ),
          if (_form.paymentProof != null)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.image),
              title: Text(_form.paymentProof!.name),
              trailing: IconButton(
                icon: const Icon(Icons.delete),
                tooltip: 'Remove',
                onPressed: () => setState(() => _form.paymentProof = null),
              ),
            ),
          OutlinedButton.icon(
            onPressed: _pickProof,
            icon: const Icon(Icons.add_photo_alternate),
            label: Text(_form.paymentProof == null
                ? 'Attach payment screenshot'
                : 'Change screenshot'),
          ),
        ],
        CheckboxListTile(
          value: _form.consent,
          onChanged: (on) => setState(() => _form.consent = on == true),
          title: const Text(
            'I agree to the school keeping these details and documents to '
            'consider my application.',
          ),
        ),
      ];
}
