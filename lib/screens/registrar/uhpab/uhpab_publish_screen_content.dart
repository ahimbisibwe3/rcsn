// ignore_for_file: invalid_use_of_protected_member
part of 'uhpab_publish_screen.dart';

extension _UhpabPublishScreenStateContent on _UhpabPublishScreenState {
  List<Widget> _content(BuildContext context) {
    final plan = _plan;
    switch (_stage) {
      case _Stage.pick:
        final key = _semesterKey;
        return [
          const Text(
            'Publishing is final. Marks become visible to students and the '
            'results rules apply. Nothing is written until you confirm.',
          ),
          const SizedBox(height: 16),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Semester being published'),
            subtitle: Text(key ?? 'Not set. Pick the semester start date.'),
            trailing: TextButton(
              onPressed: _pickSemester,
              child: const Text('Change'),
            ),
          ),
          FilledButton(
            onPressed: key == null ? null : _load,
            child: const Text('Review what will change'),
          ),
        ];
      case _Stage.loading:
        return const [SizedBox(height: 120, child: AppLoadingIndicator())];
      case _Stage.summary:
        return [
          Text('Semester starting $_semesterKey'),
          const SizedBox(height: 8),
          if (_alreadyRecorded)
            const Text(
              'This semester is already published. Nothing more can be '
              'recorded.',
            ),
          if (plan != null && plan.work.isEmpty)
            const Text('Nothing to publish for this semester.')
          else if (plan != null)
            PublishSummaryCard(plan: plan),
          const SizedBox(height: 16),
          Row(
            children: [
              TextButton(
                onPressed: () => setState(() => _stage = _Stage.pick),
                child: const Text('Back'),
              ),
              const Spacer(),
              FilledButton(
                onPressed: plan == null || plan.work.isEmpty || _alreadyRecorded
                    ? null
                    : () => setState(() => _stage = _Stage.confirm),
                child: const Text('Continue'),
              ),
            ],
          ),
        ];
      case _Stage.confirm:
        return [
          if (plan != null)
            Text(
              plan.headline,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          const SizedBox(height: 12),
          const Card(
            child: Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                'Cannot be undone. Students see results at once and status '
                'changes apply now. Later corrections are flagged.',
              ),
            ),
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: _verified,
            onChanged: (v) => setState(() => _verified = v ?? false),
            title: const Text('I have verified the marks'),
          ),
          TextField(
            controller: _typed,
            textCapitalization: TextCapitalization.characters,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Type $kPublishWord to confirm',
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              TextButton(
                onPressed: () => setState(() => _stage = _Stage.summary),
                child: const Text('Back'),
              ),
              const Spacer(),
              FilledButton(
                onPressed: _canPublish ? _publish : null,
                child: const Text('Publish'),
              ),
            ],
          ),
        ];
      case _Stage.publishing:
        return [
          const Text('Publishing. Keep this screen open.'),
          const SizedBox(height: 12),
          LinearProgressIndicator(
            value: _total == 0 ? null : _done / _total,
          ),
          const SizedBox(height: 8),
          Text('$_done of $_total students done'),
        ];
      case _Stage.done:
        return [
          Text(
            'Published.',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          if (plan != null) Text(plan.headline),
          const SizedBox(height: 8),
          const Text(
            'Every automatic change was logged with its reason.',
          ),
        ];
    }
  }
}
