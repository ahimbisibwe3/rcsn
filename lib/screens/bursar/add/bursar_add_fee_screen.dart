import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import '../../../core/constants/academic_structure.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/utils/money.dart';
import '../../../core/utils/student_number.dart';
import '../../../data/models/student_fee.dart';
import '../../../data/repositories/fee_repository.dart';
import '../../../data/repositories/student_number_repository.dart';
import '../../../data/repositories/student_repository.dart';
import '../../../widgets/common/app_error_display.dart';
import '../../../widgets/forms/academic_structure_picker.dart';
import '../../../widgets/forms/app_text_field.dart';

part 'bursar_add_fee_actions.dart';
part 'bursar_add_fee_actions_save.dart';

/// New tuition record; "Find student" fills by student number. Never writes `students`.
class BursarAddFeeScreen extends StatefulWidget {
  /// Set when adding another semester for a student already listed.
  final StudentFee? from;

  const BursarAddFeeScreen({super.key, this.from});

  @override
  State<BursarAddFeeScreen> createState() => _BursarAddFeeScreenState();
}

class _BursarAddFeeScreenState extends State<BursarAddFeeScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _studentNumber = TextEditingController(text: widget.from?.studentNumber);
  late final _name = TextEditingController(text: widget.from?.name);
  late final _number =
      TextEditingController(text: widget.from?.paymentNumber);
  final _tuition = TextEditingController();
  final _guardians = [TextEditingController(), TextEditingController()];

  ProgramType? _track;
  int? _year;
  int? _semester;
  int _pickerVersion = 0; // rebuilds the picker after a lookup
  String? _lookupNote;

  /// The tuition last filled in from the class, so a typed one is kept.
  String _filled = '';
  AppFailure? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final from = widget.from;
    _track = from?.programType;
    if (from != null) {
      final next = _after(from);
      _year = next?.$1;
      _semester = next?.$2;
      if (from.studentNumber.isNotEmpty) {
        _find();
      } else {
        _fillTuition();
      }
    }
  }

  /// The semester after [fee]'s on its programme, or null after the last.
  static (int, int)? _after(StudentFee fee) {
    final years = kTrackDefinitions[fee.programType]?.semestersPerYear;
    if (years == null) return null;
    if (fee.semester < (years[fee.year] ?? 0)) {
      return (fee.year, fee.semester + 1);
    }
    return years.containsKey(fee.year + 1) ? (fee.year + 1, 1) : null;
  }

  @override
  void dispose() {
    _studentNumber.dispose();
    _name.dispose();
    _number.dispose();
    _tuition.dispose();
    for (final c in _guardians) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Add fee record')),
      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
            AppTextField(
              controller: _studentNumber,
              label: 'Student number (leave empty if not yet given)',
              validator: (v) => (v ?? '').trim().isEmpty
                  ? null
                  : StudentNumber.basicError(v!),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _busy ? null : _find,
              icon: const Icon(Icons.search),
              label: const Text('Find student'),
            ),
            if (_lookupNote != null) Text(_lookupNote!),
            const SizedBox(height: 12),
            AppTextField(
              controller: _name,
              label: 'Full name',
              validator: (v) {
                final length = (v ?? '').trim().length;
                return length < 2 || length > 100
                    ? 'Enter the full name'
                    : null;
              },
            ),
            const SizedBox(height: 12),
            AcademicStructurePicker(
              key: ValueKey(_pickerVersion),
              initialTrack: _track,
              initialYear: _year,
              initialSemester: _semester,
              onChanged: (track, year, semester) {
                _track = track;
                _year = year;
                _semester = semester;
                _fillTuition();
              },
            ),
            const SizedBox(height: 12),
            AppTextField(
              controller: _number,
              label: 'Payment code',
              validator: (v) => StudentFee.numberError(v ?? ''),
            ),
            const SizedBox(height: 12),
            AppTextField(
              controller: _tuition,
              label: 'Semester tuition (UGX)',
              keyboardType: TextInputType.number,
              validator: (v) => (parseUgx(v ?? '') ?? 0) > 0
                  ? null
                  : 'Enter the tuition in shillings',
            ),
            for (var i = 0; i < 2; i++) ...[
              const SizedBox(height: 12),
              AppTextField(
                controller: _guardians[i],
                label: i == 0
                    ? 'Parent or guardian full names'
                    : 'Second parent or guardian (optional)',
                validator: (v) => (v ?? '').trim().length > 100
                    ? 'At most 100 characters'
                    : null,
              ),
            ],
            if (_error != null) AppInlineError(failure: _error!),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _busy ? null : _save,
              child: const Text('Save'),
            ),
          ],
          ),
        ),
      ),
    );
  }
}
