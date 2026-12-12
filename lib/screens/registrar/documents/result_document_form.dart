// ignore_for_file: invalid_use_of_protected_member

part of 'result_document_screen.dart';

extension _ResultDocumentForm on _ResultDocumentScreenState {
  Widget _field(
    String label,
    String value,
    void Function(String) onChanged, {
    int? maxLength,
  }) =>
      Padding(
        padding: const EdgeInsets.only(top: 8),
        child: TextFormField(
          initialValue: value,
          decoration: InputDecoration(labelText: label),
          minLines: 1,
          maxLines: 3,
          maxLength: maxLength,
          onChanged: (text) => _change(() => onChanged(text)),
        ),
      );

  Widget _buildForm(ResultDocument document) {
    final classes = ResultDocument.classes(_coursework, _uhpab);
    final headings = Theme.of(context).textTheme.titleMedium;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.existing == null)
          DropdownButtonFormField<(int, int)?>(
          key: ValueKey('kind $_version'),
          initialValue: _only,
          decoration: const InputDecoration(labelText: 'Document'),
          items: [
            const DropdownMenuItem(value: null, child: Text('Transcript')),
            for (final c in classes)
              DropdownMenuItem(
                value: c,
                child: Text('Result slip: Year ${c.$1}, Semester ${c.$2}'),
              ),
          ],
          onChanged: _choose,
        ),
        const SizedBox(height: 8),
        const Text(
          'Filled from published results. Everything below can be edited; '
          'edits change this PDF only, not the student\'s records. UHPAB '
          'results are held from students with unpaid fees, so check with the '
          'Bursar before handing this over.',
        ),
        Column(
          key: ValueKey(_version),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('School heading, signatures and note'),
              // Keeps typed text while closed.
              maintainState: true,
              children: [
                Text(
                  document.wording['accreditation']!.isEmpty
                      ? 'No accreditation line: the Leading Director has not '
                          'verified any school code.'
                      : document.wording['accreditation']!,
                ),
                for (final entry in DocumentTemplate.labels.entries)
                  if (!entry.key.endsWith('Title') &&
                      entry.key != 'accreditation')
                    _field(
                      entry.value,
                      document.wording[entry.key] ?? '',
                      (v) => document.wording[entry.key] = v,
                      maxLength: DocumentTemplate.maxLength,
                    ),
              ],
            ),
            _field(
              'Title',
              document.title,
              (v) => document.title = v,
              maxLength: DocumentTemplate.maxLength,
            ),
            OutlinedButton.icon(
              onPressed: _busy || !_canSaveTemplate ? null : _saveTemplate,
              icon: const Icon(Icons.save),
              label: const Text('Save heading and title as the template'),
            ),
            const SizedBox(height: 16),
            Text('Student details', style: headings),
            for (final detail in document.details)
              _field(detail.label, detail.value, (v) => detail.value = v),
            if (document.sections.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 16),
                child: Text('No published results yet.'),
              ),
            for (final section in document.sections)
              _buildSection(section, headings),
            TextButton.icon(
              onPressed: () => _change(
                () => setState(
                  () => document.sections.add(
                    ResultSection(heading: 'New section', rows: [ResultRow()]),
                  ),
                ),
              ),
              icon: const Icon(Icons.add),
              label: const Text('Add a section'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSection(ResultSection section, TextStyle? headings) {
    return Column(
      key: ObjectKey(section),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(height: 32),
        _field('Heading', section.heading, (v) => section.heading = v),
        for (final row in section.rows) _buildRow(section, row),
        TextButton.icon(
          onPressed: () {
            setState(() {
              _edited = true;
              section.rows.add(ResultRow());
            });
          },
          icon: const Icon(Icons.add),
          label: const Text('Add a course unit'),
        ),
        _field(
          'Summary line (for example the GPA)',
          section.summary,
          (v) => section.summary = v,
        ),
      ],
    );
  }

  Widget _buildRow(ResultSection section, ResultRow row) {
    Widget cell(String label, String value, void Function(String) onChanged) =>
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(right: 8),
            child: _field(label, value, onChanged),
          ),
        );
    return Card(
      key: ObjectKey(row),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: _field(
                    'Course unit',
                    row.unit,
                    (v) => row.unit = v,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline),
                  tooltip: 'Remove from this document',
                  onPressed: () => setState(() {
                    _edited = true;
                    section.rows.remove(row);
                  }),
                ),
              ],
            ),
            Row(
              children: [
                cell('/40', row.coursework, (v) => row.coursework = v),
                cell('UHPAB', row.uhpab, (v) => row.uhpab = v),
                cell('Grade', row.grade, (v) => row.grade = v),
                cell('Points', row.points, (v) => row.points = v),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
