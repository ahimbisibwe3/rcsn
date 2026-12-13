// ignore_for_file: invalid_use_of_protected_member

part of 'coursework_screen.dart';

extension _CourseworkActions on _CourseworkScreenState {
  CourseworkEntry _entry(CourseworkRow row) {
    final saved = row.saved;
    if (saved != null) {
      return saved.copyWith(
        marks: row.marks,
        pendingChanges:
            saved.published && (saved.pendingChanges || row.isChanged),
      );
    }
    final subject = _subject!;
    return CourseworkEntry(
      studentNumber: row.studentNumber,
      subjectId: subject.id,
      subjectName: subject.name,
      programType: subject.programType.name,
      year: subject.year,
      semester: subject.semester,
      marks: row.marks,
    );
  }

  bool _allValid() {
    if (_rows!.every((r) => r.isValid)) return true;
    _say('Correct the marks shown in red first.');
    return false;
  }

  /// Runs a write, then records on each row what is now saved.
  Future<void> _write(
    Future<void> Function() write,
    Map<CourseworkRow, CourseworkEntry> saved,
    String done, {
    bool leave = false,
  }) async {
    setState(() => _busy = true);
    var ok = false;
    try {
      await write();
      if (!mounted) return;
      for (final item in saved.entries) {
        item.key.saved = item.value;
      }
      _say(done);
      ok = true;
    } on AppFailure catch (e) {
      if (mounted) _say(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (ok && leave) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).maybePop();
      });
    }
  }

  Future<void> _saveDrafts() async {
    if (!_allValid()) return;
    final changed = {
      for (final row in _rows!)
        if (row.isChanged) row: _entry(row),
    };
    if (changed.isEmpty) {
      _say('There is nothing new to save.');
      return;
    }
    await _write(
      () => _repository.saveDrafts(changed.values.toList()),
      changed,
      'Saved. Students do not see unpublished changes.',
      leave: true,
    );
  }

  Future<void> _publish() async {
    if (!_allValid()) return;
    final ready = <CourseworkRow, CourseworkEntry>{};
    final unfinished = <CourseworkRow, CourseworkEntry>{};
    for (final row in _rows!) {
      final saved = row.saved;
      final isNew = saved == null || !saved.published || saved.pendingChanges;
      if (row.marks.isComplete) {
        if (isNew || row.isChanged) {
          ready[row] = _entry(row).copyWith(
            published: true,
            pendingChanges: false,
          );
        }
      } else if (row.isChanged) {
        unfinished[row] = _entry(row);
      }
    }
    if (ready.isEmpty) {
      _say(
        'Nothing to publish. A student needs all five marks, and published '
        'marks must have changed.',
      );
      return;
    }
    final retakes = ready.values.where((e) => e.marks.isRetake).length;
    final confirmed = await _confirm(
      'Publish ${ready.length} result(s)?',
      'Each student will see their own marks.'
          '${retakes > 0 ? ' $retakes marked Retake.' : ''}'
          '${unfinished.isNotEmpty ? ' ${unfinished.length} unfinished will be saved as drafts only.' : ''}',
      'Publish',
    );
    if (!confirmed || !mounted) return;
    await _write(
      () async {
        if (unfinished.isNotEmpty) {
          try {
            await _repository.saveDrafts(unfinished.values.toList());
          } on SentForApproval {
            // Queued; the publish below is queued too and says so.
          }
        }
        await _repository.publish(ready.values.toList());
      },
      {...unfinished, ...ready},
      'Published ${ready.length} result(s).',
      leave: true,
    );
  }

  Future<void> _recall(List<CourseworkRow> rows) async {
    final recalled = {
      for (final row in rows)
        if (row.saved case final saved? when saved.published)
          row: saved.copyWith(published: false, pendingChanges: false),
    };
    if (recalled.isEmpty) {
      _say('Nothing is published.');
      return;
    }
    final confirmed = await _confirm(
      'Recall ${recalled.length} result(s)?',
      'Students will no longer see them. The saved marks are kept.',
      'Recall',
    );
    if (!confirmed || !mounted) return;
    await _write(
      () => _repository.recall(recalled.values.toList()),
      recalled,
      'Recalled ${recalled.length} result(s).',
    );
  }
}
