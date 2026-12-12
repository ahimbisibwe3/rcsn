import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../../core/constants/upload_rules.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/router/app_routes.dart';
import '../../../data/models/student_record.dart';
import '../../../data/models/uhpab.dart';
import '../../../data/repositories/uhpab_repository.dart';
import '../../../providers/auth_provider.dart';
import '../../../widgets/common/app_error_display.dart';
import '../../../widgets/common/app_loading_indicator.dart';
import '../../../widgets/coursework/open_result_document.dart';

part 'uhpab_actions.dart';

/// UHPAB marks and documents; Registrar edits.
class UhpabScreen extends StatefulWidget {
  final StudentRecord student;
  const UhpabScreen({super.key, required this.student});

  @override
  State<UhpabScreen> createState() => _UhpabScreenState();
}

class _UhpabScreenState extends State<UhpabScreen> {
  final _repository = UhpabRepository();
  late final _results = _repository.watch(_studentNumber);
  late final bool _canEdit =
      context.read<AuthProvider>().hasRegistrarDuty;
  bool _busy = false;

  String get _studentNumber => widget.student.studentNumber;

  void _say(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _run(Future<void> Function() action, String done) async {
    setState(() => _busy = true);
    try {
      await action();
      _say(done);
    } on AppFailure catch (e) {
      _say(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _confirm(String title, String message, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;

  List<PopupMenuEntry<String>> _menu(bool published) => [
        published
            ? const PopupMenuItem(value: 'recall', child: Text('Recall'))
            : const PopupMenuItem(value: 'publish', child: Text('Publish')),
        const PopupMenuItem(value: 'delete', child: Text('Delete')),
      ];

  @override
  Widget build(BuildContext context) {
    final headings = Theme.of(context).textTheme.titleMedium;
    return Scaffold(
      appBar: AppBar(title: const Text('UHPAB results')),
      body: StreamBuilder<UhpabResults>(
        stream: _results,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const AppErrorDisplay(
              failure: CourseworkFailure(
                'Could not load the results. Check your connection and '
                'permissions.',
              ),
            );
          }
          final results = snapshot.data;
          if (results == null) return const AppLoadingIndicator();
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                '${widget.student.name} · $_studentNumber',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const Text(
                'Unpaid fees hide published results from the student until '
                'the Bursar allows viewing.',
              ),
              if (_busy) const LinearProgressIndicator(),
              const SizedBox(height: 16),
              Text('Marks', style: headings),
              const Text(
                'Marks are typed on the UHPAB sittings screen, so that every '
                'attempt is counted, and are published for the whole semester '
                'from Publish results. They cannot be published or recalled '
                'one by one.',
              ),
              if (results.units.isEmpty) const Text('No marks typed.'),
              for (final unit in results.units)
                Card(
                  child: ListTile(
                    title: Text(unit.subjectName),
                    subtitle: Text(
                      'Year ${unit.year}, Semester ${unit.semester}\n'
                      '${unit.summary} · '
                      '${unit.published ? 'Published' : 'Draft'}',
                    ),
                    isThreeLine: true,
                  ),
                ),
              OutlinedButton.icon(
                onPressed: () => context.push(
                  AppRoutes.registrarUhpabSittings,
                  extra: widget.student,
                ),
                icon: const Icon(Icons.edit_note),
                label: const Text('Open UHPAB sittings'),
              ),
              const SizedBox(height: 24),
              Text('Documents', style: headings),
              if (results.documents.isEmpty) const Text('No documents.'),
              for (final document in results.documents)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.description),
                    title: Text(document.title),
                    subtitle: Text(document.published ? 'Published' : 'Draft'),
                    onTap: () => openResultDocument(context, _studentNumber, document),
                    trailing: _canEdit
                        ? PopupMenuButton<String>(
                            enabled: !_busy,
                            onSelected: (a) => _documentAction(a, document),
                            itemBuilder: (_) => _menu(document.published),
                          )
                        : null,
                  ),
                ),
              if (_canEdit) ...[
                OutlinedButton.icon(
                  onPressed: _busy ? null : _upload,
                  icon: const Icon(Icons.upload_file),
                  label: const Text('Upload a document'),
                ),
                const SizedBox(height: 24),
                TextButton.icon(
                  onPressed: _busy ? null : _postPublicly,
                  icon: const Icon(Icons.campaign),
                  label: const Text('Post results publicly'),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}
