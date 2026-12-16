import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/academic_structure.dart';
import '../../../core/constants/content_types.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../data/models/content_item.dart';
import '../../../data/models/subject.dart';
import '../../../data/services/storage_service.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/content_provider.dart';
import '../../../widgets/content/subject_progress_card.dart';
import '../../../widgets/common/app_empty_state.dart';
import '../../../widgets/common/app_error_display.dart';
import '../../../widgets/common/app_loading_indicator.dart';
import '../../../widgets/content/content_type_filter_chips.dart';
import '../../../widgets/content/topic_filter_chips.dart';
import '../../questions/tutor_questions_screen.dart';
import '../upload/category_picker.dart';
import 'content_item_tile.dart';

part 'tutor_subject_actions.dart';
part 'tutor_subject_actions_change_category.dart';

/// Tutor's live file list for a subject, with filters, open and manual archive.
class TutorSubjectScreen extends StatefulWidget {
  const TutorSubjectScreen({super.key});

  @override
  State<TutorSubjectScreen> createState() => _TutorSubjectScreenState();
}

class _TutorSubjectScreenState extends State<TutorSubjectScreen> {
  final _storageService = StorageService();
  String? _activeCategory; // null = "All"
  String? _topicFilter; // null = all topics, '' = no topic

  // --- Download and open ---

  // --- Archive ---

  // --- Build ---

  @override
  Widget build(BuildContext context) {
    final subject = _resolveSubject();

    if (subject == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Subject Content')),
        body: const AppErrorDisplay(
          failure: UnknownFailure(
            'No subject selected. Please go back and choose a subject '
            'from your dashboard.',
          ),
        ),
      );
    }

    final trackLabel =
        kTrackDefinitions[subject.programType]?.label ?? subject.programType.name;

    return Scaffold(
      appBar: AppBar(
        title: Text(subject.name),
        actions: [
          IconButton(
            icon: const Icon(Icons.forum),
            tooltip: 'Student questions',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => TutorQuestionsScreen(subject: subject),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.upload_file),
            tooltip: 'Upload content',
            onPressed: () =>
                context.push('/tutor/upload', extra: subject),
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Subject context header
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text(
              '$trackLabel · Year ${subject.year}, Semester ${subject.semester}',
              style: AppTypography.caption(context),
            ),
          ),

          SubjectProgressCard(
            subject: subject,
            tutorId: context.read<AuthProvider>().firebaseUser?.uid,
          ),

          // Categories the tutors have used on this subject's files.
          ContentTypeFilterChips(
            subjectId: subject.id,
            activeCategory: _activeCategory,
            onCategoryChanged: (c) => setState(() => _activeCategory = c),
          ),

          if (subject.topics.isNotEmpty)
            TopicFilterChips(
              topics: subject.topics,
              active: _topicFilter,
              onChanged: (t) => setState(() => _topicFilter = t),
            ),

          const Divider(height: 1),

          // Main content list
          Expanded(
            child: StreamBuilder<List<ContentItem>>(
              stream:
                  context.read<ContentProvider>().watchMainList(subject.id),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const AppLoadingIndicator();
                }

                if (snapshot.hasError) {
                  return AppErrorDisplay(
                    failure: UnknownFailure(snapshot.error.toString()),
                  );
                }

                final allItems = snapshot.data ?? [];

                // Client-side filter by content type
                final items = allItems
                    .where((i) =>
                        ContentTypeFilterChips.matches(i, _activeCategory) &&
                        matchesTopicFilter(i, _topicFilter))
                    .toList();

                if (allItems.isEmpty) {
                  return const AppEmptyState(
                    icon: Icons.folder_open,
                    title: 'No content yet',
                    message:
                        'Tap the upload icon to add files. Students see them once '
                        'uploaded.',
                  );
                }

                if (items.isEmpty) {
                  // All items exist but none match the active filter
                  return const AppEmptyState(
                    icon: Icons.filter_list_off,
                    title: 'No matching files',
                    message:
                        'No files match the selected filters. '
                        'Try "All" or pick a different filter.',
                  );
                }

                return ListView.separated(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  itemCount: items.length,
                  separatorBuilder: (_, __) =>
                      const Divider(height: 1, indent: 72),
                  itemBuilder: (context, index) {
                    return ContentItemTile(
                      item: items[index],
                      canArchive: items[index].isOwnedBy(
                        context.read<AuthProvider>().firebaseUser?.uid,
                      ),
                      onTap: () => _downloadAndOpen(items[index]),
                      onArchive: () => _archive(items[index].id),
                      onDownload: () => _downloadAndOpen(items[index]),
                      onChangeCategory: () => _changeCategory(items[index]),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
