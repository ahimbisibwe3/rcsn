import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/errors/app_failure.dart';
import '../../../data/models/departed_work.dart';
import '../../../data/models/tutor_account.dart';
import '../../../data/repositories/account_exit_repository.dart';
import '../../../data/repositories/tutor_repository.dart';
import '../../../widgets/common/app_empty_state.dart';
import '../../../widgets/common/app_error_display.dart';
import '../../../widgets/common/app_loading_indicator.dart';
import '../held_files/held_files_list.dart';

/// Registrar: the work of tutors who left. Nothing is deleted when a tutor
/// leaves; this is where it is reviewed, handed on to a replacement tutor and
/// signed off. The second tab lists every held file, also those of tutors
/// whose record was cleared.
class DepartedTutorsScreen extends StatefulWidget {
  const DepartedTutorsScreen({super.key});

  @override
  State<DepartedTutorsScreen> createState() => _DepartedTutorsScreenState();
}

class _DepartedTutorsScreenState extends State<DepartedTutorsScreen> {
  final _exits = AccountExitRepository();
  late final _tutors = TutorRepository().watchAllTutors();

  Future<void> _signOff(TutorAccount tutor) async {
    final messenger = ScaffoldMessenger.of(context);
    final note = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Sign off ${tutor.name}?'),
        content: TextField(
          controller: note,
          maxLength: 500,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Note (optional)',
            hintText: 'What you checked',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(c).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(c).pop(true),
            child: const Text('Mark reviewed'),
          ),
        ],
      ),
    );
    final text = note.text;
    note.dispose();
    if (ok != true) return;
    try {
      await _exits.markAuditReviewed(tutor.id, text);
      messenger.showSnackBar(
        SnackBar(content: Text('${tutor.name} marked as reviewed.')),
      );
    } on AppFailure catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 2,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('Departed tutors'),
            bottom: const TabBar(
              tabs: [Tab(text: 'Tutors'), Tab(text: 'Held files')],
            ),
          ),
          body: TabBarView(
            children: [
              _tutorsList(),
              HeldFilesList(exits: _exits),
            ],
          ),
        ),
      );

  Widget _tutorsList() => StreamBuilder<List<TutorAccount>>(
        stream: _tutors,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return AppErrorDisplay(
              failure: UnknownFailure(snapshot.error.toString()),
            );
          }
          final all = snapshot.data;
          if (all == null) return const AppLoadingIndicator();
          // Not yet reviewed first, then the most recent departure.
          final gone = [
            for (final t in all)
              if (t.status == AccountStatus.terminated) t,
          ]..sort((a, b) {
              if (a.isAuditReviewed != b.isAuditReviewed) {
                return a.isAuditReviewed ? 1 : -1;
              }
              final x = a.termination?.at ?? DateTime(0);
              final y = b.termination?.at ?? DateTime(0);
              return y.compareTo(x);
            });
          if (gone.isEmpty) {
            return const AppEmptyState(
              icon: Icons.fact_check_outlined,
              title: 'No departed tutors',
              message:
                  'Tutors who resign or are terminated appear here until you '
                  'sign off.',
            );
          }
          return ListView(
            children: [
              for (final t in gone)
                _DepartedTile(
                  tutor: t,
                  exits: _exits,
                  onSignOff: () => _signOff(t),
                ),
            ],
          );
        },
      );
}

class _DepartedTile extends StatelessWidget {
  final TutorAccount tutor;
  final AccountExitRepository exits;
  final VoidCallback onSignOff;

  const _DepartedTile({
    required this.tutor,
    required this.exits,
    required this.onSignOff,
  });

  @override
  Widget build(BuildContext context) {
    final ending = tutor.termination;
    final when = ending?.at == null
        ? ''
        : ' · ${DateFormat.yMMMd().format(ending!.at!)}';
    return ExpansionTile(
      title: Text(tutor.name),
      subtitle: Text('${ending?.reason.label ?? 'Left'}$when'),
      trailing: tutor.isAuditReviewed
          ? const Icon(Icons.check_circle, color: Colors.green)
          : const Icon(Icons.pending_outlined, color: Colors.orange),
      children: [
        _WorkPanel(tutor: tutor, exits: exits, onSignOff: onSignOff),
      ],
    );
  }
}

/// Loads once, when the tile is opened.
class _WorkPanel extends StatefulWidget {
  final TutorAccount tutor;
  final AccountExitRepository exits;
  final VoidCallback onSignOff;

  const _WorkPanel({
    required this.tutor,
    required this.exits,
    required this.onSignOff,
  });

  @override
  State<_WorkPanel> createState() => _WorkPanelState();
}

class _WorkPanelState extends State<_WorkPanel> {
  late Future<DepartedWork> _work =
      widget.exits.loadDepartedWork(widget.tutor.id);

  Future<void> _handOver(DepartedFile file) async {
    final done = await handOverHeldFile(
      context,
      widget.exits,
      fileId: file.id,
      subjectId: file.subjectId,
      topic: file.topic,
    );
    if (done && mounted) {
      setState(() {
        _work = widget.exits.loadDepartedWork(widget.tutor.id);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tutor = widget.tutor;
    return FutureBuilder<DepartedWork>(
      future: _work,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          final error = snapshot.error;
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              error is AppFailure ? error.message : 'Could not load.',
            ),
          );
        }
        final work = snapshot.data;
        if (work == null) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: AppLoadingIndicator(),
          );
        }
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Files: ${work.heldFiles} held, ${work.handedOverFiles} '
                'handed over',
              ),
              Text('Subjects assigned: ${work.assignments}'),
              Text('Discipline reports filed: ${work.reports}'),
              Text('Public posts (kept visible): ${work.posts}'),
              if (work.hasWorkToResolve)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                    'Hand each held file to a replacement tutor of its '
                    'subject.',
                  ),
                ),
              // Held files first: they are the ones that need action.
              for (final f in ([
                ...work.files.where((f) => f.held),
                ...work.files.where((f) => !f.held),
              ]).take(20))
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.description_outlined, size: 20),
                  title: Text(f.name, maxLines: 1),
                  trailing: f.held
                      ? TextButton(
                          onPressed: () => _handOver(f),
                          child: const Text('Hand over'),
                        )
                      : const Text('Handed over'),
                ),
              if (work.files.length > 20)
                Text('and ${work.files.length - 20} more files'),
              const SizedBox(height: 12),
              if (tutor.isAuditReviewed)
                Text(
                  'Reviewed on '
                  '${DateFormat.yMMMd().format(tutor.auditReviewedAt!)}'
                  '${tutor.auditNote.isEmpty ? '' : ': ${tutor.auditNote}'}',
                )
              else
                FilledButton(
                  onPressed: widget.onSignOff,
                  child: const Text('Mark reviewed'),
                ),
            ],
          ),
        );
      },
    );
  }
}
