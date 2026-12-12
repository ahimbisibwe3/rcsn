import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../../core/constants/academic_structure.dart';
import '../../../core/errors/app_failure.dart';
import '../../../data/models/coursework.dart';
import '../../../data/models/student_record.dart';
import '../../../data/models/subject.dart';
import '../../../data/repositories/coursework_repository.dart';
import '../../../data/repositories/structure_repository.dart';
import '../../../data/repositories/student_repository.dart';
import '../../../providers/auth_provider.dart';
import '../../../widgets/common/app_error_display.dart';
import '../../../widgets/common/app_loading_indicator.dart';
import '../../../widgets/forms/academic_structure_picker.dart';
import 'coursework_row.dart';

part 'coursework_form.dart';
part 'coursework_actions.dart';
part 'coursework_loading.dart';

/// Enter, draft, publish and recall coursework.
class CourseworkScreen extends StatefulWidget {
  const CourseworkScreen({super.key});

  @override
  State<CourseworkScreen> createState() => _CourseworkScreenState();
}

class _CourseworkScreenState extends State<CourseworkScreen> {
  final _repository = CourseworkRepository();

  /// Principal level may look; only the Registrar and assistants change.
  late final bool _canEdit = context.read<AuthProvider>().hasRegistrarDuty;

  ProgramType? _track;
  int? _year;
  int? _semester;
  Subject? _subject;
  Future<List<Subject>>? _subjects;
  List<CourseworkRow>? _rows;
  AppFailure? _error;
  bool _busy = false;

  /// Counts class list loads, so that a slow one cannot replace a newer one.
  int _load = 0;

  bool get _dirty => _rows?.any((r) => r.isChanged) ?? false;

  @override
  void dispose() {
    _disposeRows(_rows);
    super.dispose();
  }

  /// After the frame, once no text field is still using the controllers.
  void _disposeRows(List<CourseworkRow>? rows) {
    if (rows == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final row in rows) {
        row.dispose();
      }
    });
  }

  void _clearRows() {
    _load++;
    _disposeRows(_rows);
    _rows = null;
    _error = null;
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

  Future<bool> _confirmDiscard() async =>
      !_dirty ||
      await _confirm(
        'Discard unsaved marks?',
        'Marks you typed have not been saved.',
        'Discard',
      );

  void _say(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    return PopScope(
      canPop: !_dirty && !_busy,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || _busy) return;
        final navigator = Navigator.of(context);
        if (await _confirmDiscard() && mounted) navigator.pop();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Coursework'),
          actions: [
            if (_canEdit && rows != null && rows.isNotEmpty)
              PopupMenuButton<String>(
                enabled: !_busy,
                onSelected: (_) => _recall(rows),
                itemBuilder: (context) => const [
                  PopupMenuItem(
                    value: 'recall',
                    child: Text('Recall all published'),
                  ),
                ],
              ),
          ],
        ),
        body: ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: 1 + (rows?.length ?? 0),
          itemBuilder: (context, i) =>
              i == 0 ? _buildHeader() : _buildRow(rows![i - 1]),
        ),
        bottomNavigationBar: !_canEdit || rows == null || rows.isEmpty
            ? null
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_dirty)
                        const Padding(
                          padding: EdgeInsets.only(bottom: 8),
                          child: Text('Save your marks to change class.'),
                        ),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: _busy ? null : _saveDrafts,
                              child: const Text('Save draft'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: ElevatedButton(
                              onPressed: _busy ? null : _publish,
                              child: const Text('Publish'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}
