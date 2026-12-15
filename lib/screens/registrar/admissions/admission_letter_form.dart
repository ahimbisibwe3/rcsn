import 'package:material_ui/material_ui.dart';

/// The fields of the admission letter the applicant is sent when admitted.
class AdmissionLetterControllers {
  final semester = TextEditingController();
  final className = TextEditingController();
  final startDate = TextEditingController();
  final subjects = TextEditingController();
  final requirements = TextEditingController();
  final schoolInfo = TextEditingController();

  void dispose() {
    semester.dispose();
    className.dispose();
    startDate.dispose();
    subjects.dispose();
    requirements.dispose();
    schoolInfo.dispose();
  }

  /// The letter as the Worker expects it, or what is missing.
  ({Map<String, dynamic>? offer, String? problem}) read() {
    final list = [
      for (final line in subjects.text.split('\n'))
        if (line.trim().isNotEmpty) line.trim(),
    ];
    final date = DateTime.tryParse(startDate.text.trim());
    if (semester.text.trim().isEmpty || className.text.trim().isEmpty) {
      return (offer: null, problem: 'Enter the semester and the class.');
    }
    if (date == null || startDate.text.trim().length != 10) {
      return (offer: null, problem: 'Choose the starting date.');
    }
    if (list.isEmpty) {
      return (offer: null, problem: 'List the subjects, one on each line.');
    }
    return (
      offer: {
        'semester': semester.text.trim(),
        'className': className.text.trim(),
        'startDate': startDate.text.trim(),
        'subjects': list,
        'requirements': requirements.text.trim(),
        'schoolInfo': schoolInfo.text.trim(),
      },
      problem: null,
    );
  }
}

/// What the applicant will read once admitted. The requirements and school
/// information start from the Registrar's saved wording and can be changed
/// for this applicant.
class AdmissionLetterForm extends StatelessWidget {
  final AdmissionLetterControllers controllers;
  final bool enabled;

  const AdmissionLetterForm({
    super.key,
    required this.controllers,
    this.enabled = true,
  });

  Future<void> _pickDate(BuildContext context) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: now.subtract(const Duration(days: 30)),
      lastDate: now.add(const Duration(days: 730)),
    );
    if (picked == null) return;
    final month = picked.month.toString().padLeft(2, '0');
    final day = picked.day.toString().padLeft(2, '0');
    controllers.startDate.text = '${picked.year}-$month-$day';
  }

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Admission letter',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          TextField(
            controller: controllers.semester,
            enabled: enabled,
            decoration: const InputDecoration(labelText: 'Semester'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: controllers.className,
            enabled: enabled,
            decoration: const InputDecoration(labelText: 'Class'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: controllers.startDate,
            enabled: enabled,
            readOnly: true,
            onTap: () => _pickDate(context),
            decoration: const InputDecoration(
              labelText: 'Starting date',
              suffixIcon: Icon(Icons.calendar_today),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: controllers.subjects,
            enabled: enabled,
            minLines: 3,
            maxLines: 8,
            decoration: const InputDecoration(
              labelText: 'Subjects to study (one on each line)',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: controllers.requirements,
            enabled: enabled,
            minLines: 3,
            maxLines: 10,
            maxLength: 2000,
            decoration: const InputDecoration(labelText: 'Requirements'),
          ),
          TextField(
            controller: controllers.schoolInfo,
            enabled: enabled,
            minLines: 3,
            maxLines: 10,
            maxLength: 2000,
            decoration:
                const InputDecoration(labelText: 'Other school information'),
          ),
        ],
      );
}
