import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/content_types.dart';
import '../../../core/constants/upload_rules.dart';
import '../../../core/errors/app_failure.dart';
import '../../../data/models/subject.dart';
import '../../../data/models/tutor_assignment.dart';
import '../../../data/repositories/tutor_repository.dart';
import '../../../data/services/storage_service.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/content_provider.dart';
import '../../../widgets/common/app_error_display.dart';
import '../../../widgets/common/upload_progress_indicator.dart';
import '../../../widgets/forms/app_text_field.dart';
import 'section_label.dart';
import 'category_picker.dart';
import 'file_picker_button.dart';
import 'file_preview_card.dart';

part 'tutor_upload_actions.dart';

/// Upload a file into a subject; the repository checks assignment. Shows
/// progress.
class TutorUploadScreen extends StatefulWidget {
  const TutorUploadScreen({super.key});

  @override
  State<TutorUploadScreen> createState() => _TutorUploadScreenState();
}

class _TutorUploadScreenState extends State<TutorUploadScreen> {
  final _descriptionController = TextEditingController();
  final _storageService = StorageService();

  final _categoryController = TextEditingController();
  File? _selectedFile;
  String? _fileName;
  String? _fileExtension;
  int? _fileSizeBytes;
  AppFailure? _localError;
  AppFailure? _uploadError;

  bool _isSubmitting = false;

  // Own assignment, for topic choices; null until loaded.
  TutorAssignment? _assignment;
  bool _assignmentRequested = false;
  String? _topic;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadAssignment();
  }

  Future<void> _loadAssignment() async {
    if (_assignmentRequested) return;
    final subject = _resolveSubject();
    final uid = context.read<AuthProvider>().firebaseUser?.uid;
    if (subject == null || uid == null) return;
    _assignmentRequested = true;
    try {
      final all = await TutorRepository().watchAssignmentsForTutor(uid).first;
      final mine = all.where((a) => a.subjectId == subject.id);
      if (mounted) setState(() => _assignment = mine.isEmpty ? null : mine.first);
    } catch (_) {
      // The upload still runs; the rules refuse a topic the tutor lacks.
    }
  }

  /// Topics this tutor may use.
  List<String> _topicChoices(Subject subject) {
    final assignment = _assignment;
    if (assignment == null || assignment.coversWholeSubject) {
      return subject.topics;
    }
    return [
      for (final t in subject.topics)
        if (assignment.topics.contains(t)) t,
    ];
  }

  /// Topic-limited tutors must pick one.
  bool _topicRequired(Subject subject) =>
      subject.topics.isNotEmpty &&
      _assignment != null &&
      !_assignment!.coversWholeSubject;

  @override
  void dispose() {
    _descriptionController.dispose();
    _categoryController.dispose();
    super.dispose();
  }

  // --- Pick and validate ---

  // --- Upload ---

  // --- Build ---

  @override
  Widget build(BuildContext context) {
    final subject = _resolveSubject();
    final contentProvider = context.watch<ContentProvider>();

    // Progress replaces the form during upload.
    if (contentProvider.isUploading && _isSubmitting) {
      return Scaffold(
        appBar: AppBar(title: Text(subject?.name ?? 'Upload')),
        body: UploadProgressIndicator(
          progress: contentProvider.uploadProgress,
          totalBytes: _fileSizeBytes ?? 0,
          fileName: _fileName ?? '',
          onCancel: null, // cancelling is not supported yet
        ),
      );
    }

    if (subject == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Upload')),
        body: const AppErrorDisplay(
          failure: UnknownFailure(
            'No subject selected. Please go back and choose a subject '
            'from your dashboard.',
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(subject.name)),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // --- Category (the tutor's own label for the file) ---
            SectionLabel(text: 'Category'),
            const SizedBox(height: 8),
            CategoryPicker(
              controller: _categoryController,
              enabled: !_isSubmitting,
              onChanged: () => setState(() {}),
            ),

            if (subject.topics.isNotEmpty) ...[
              const SizedBox(height: 24),
              SectionLabel(
                text: _topicRequired(subject) ? 'Topic' : 'Topic (optional)',
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: _topic,
                decoration: const InputDecoration(labelText: 'Topic'),
                items: [
                  if (!_topicRequired(subject))
                    const DropdownMenuItem<String>(
                      value: null,
                      child: Text('No specific topic'),
                    ),
                  for (final t in _topicChoices(subject))
                    DropdownMenuItem<String>(value: t, child: Text(t)),
                ],
                onChanged: _isSubmitting
                    ? null
                    : (t) => setState(() => _topic = t),
              ),
            ],

            const SizedBox(height: 24),

            // --- File ---
            SectionLabel(text: 'File'),
            const SizedBox(height: 8),
            if (_selectedFile != null)
              FilePreviewCard(
                fileName: _fileName!,
                fileExtension: _fileExtension!,
                fileSizeBytes: _fileSizeBytes!,
                onRemove: _clearFile,
              )
            else
              FilePickerButton(
                onTap: _pickFile,
                isDisabled: _isSubmitting,
              ),
            if (_localError != null) ...[
              const SizedBox(height: 8),
              AppInlineError(failure: _localError!),
            ],

            const SizedBox(height: 24),

            // --- Description ---
            SectionLabel(text: 'Description (optional)'),
            const SizedBox(height: 8),
            AppTextField(
              controller: _descriptionController,
              label: 'E.g. "Week 3 lecture slides"',
            ),

            const SizedBox(height: 32),

            // --- Upload button and error ---
            FilledButton.icon(
              onPressed: _canUpload ? _upload : null,
              icon: _isSubmitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.cloud_upload_outlined),
              label: const Text('Upload'),
            ),
            if (_uploadError != null) ...[
              const SizedBox(height: 12),
              AppInlineError(failure: _uploadError!),
            ],
          ],
        ),
      ),
    );
  }
}

// --- Sub-widgets ---
