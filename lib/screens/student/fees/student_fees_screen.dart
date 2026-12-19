import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_failure.dart';
import '../../../data/models/fee_view.dart';
import '../../../data/services/circular_lookup_service.dart';
import '../../../data/services/fee_lookup_service.dart';
import '../../../widgets/common/app_error_display.dart';
import '../../../widgets/common/auth_scaffold.dart';
import 'circular_screen.dart';
import 'fee_card.dart';

part 'student_fees_screen_show.dart';

/// Fees: the signed-in student's (or their guardian's read-only view). No
/// payment code is asked for: the account is the proof. Nothing is saved.
class StudentFeesScreen extends StatefulWidget {
  const StudentFeesScreen({super.key});

  @override
  State<StudentFeesScreen> createState() => _StudentFeesScreenState();
}

class _StudentFeesScreenState extends State<StudentFeesScreen> {
  final _service = FeeLookupService();
  final _circulars = CircularLookupService();
  List<FeeView>? _fees;
  AppFailure? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _show();
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      title: 'My fees',
      maxWidth: 560,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FilledButton(
            onPressed: _busy ? null : _show,
            child: Text(_busy ? 'Loading…' : 'Refresh fees'),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: _busy ? null : _showCircular,
            child: const Text('Semester circular'),
          ),
          if (_error != null) AppInlineError(failure: _error!),
          for (final view in _fees ?? <FeeView>[]) FeeCard(view),
        ],
      ),
    );
  }
}
