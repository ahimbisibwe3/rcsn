import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/academic_structure.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/student_number.dart';
import '../../../providers/student_provider.dart';
import '../../questions/my_questions_screen.dart';
import '../../../data/models/content_item.dart';
import '../../../data/models/subject.dart';
import '../../../data/services/storage_service.dart';
import '../../../providers/content_provider.dart';
import '../../../widgets/common/app_empty_state.dart';
import '../../../widgets/common/app_error_display.dart';
import '../../../widgets/common/app_loading_indicator.dart';
import 'content_item_tile.dart';
import '../../../widgets/content/content_type_filter_chips.dart';
import '../../../widgets/content/topic_filter_chips.dart';
import '../../../widgets/content/subject_progress_card.dart';

part 'student_subject_actions.dart';

/// Read-only subject files for students.
class StudentSubjectScreen extends StatefulWidget {
  const StudentSubjectScreen({super.key});

  @override
  State<StudentSubjectScreen> createState() => _StudentSubjectScreenState();
}

class _StudentSubjectScreenState extends State<StudentSubjectScreen> {
  final _storageService = StorageService();
  String? _activeCategory; // null = "All"
  String? _topicFilter; // null = all topics, '' = no topic

  void _openQuestions(String subjectId) {
    final number =
        context.read<StudentProvider>().currentStudent?.studentNumber;
    if (number == null) return;
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => MyQuestionsScreen(
        studentKey: StudentNumber.bioKey(number),
        subjectId: subjectId,
      ),
    ));
  }

  Subject? _resolveSubject() {
    final extra = GoRouterState.of(context).extra;
    if (extra is Subject) return extra;
    return null;
  }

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

    final trackLabel = kTrackDefinitions[subject.programType]?.label ??
        subject.programType.name;

    return Scaffold(
      appBar: AppBar(
        title: Text(subject.name),
        actions: [
          IconButton(
            icon: const Icon(Icons.forum),
            tooltip: 'My questions',
            onPressed: () => _openQuestions(subject.id),
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text(
              '$trackLabel · Year ${subject.year}, Semester ${subject.semester}',
              style: AppTypography.caption(context),
            ),
          ),

          SubjectProgressCard(subject: subject),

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

          Expanded(
            child: StreamBuilder<List<ContentItem>>(
              stream: context
                  .read<ContentProvider>()
                  .watchMainList(subject.id),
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
                        'No files have been uploaded for this subject. '
                        'Check back later.',
                  );
                }

                if (items.isEmpty) {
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
                    final item = items[index];
                    return ContentItemTile(
                      item: item,
                      onTap: () => _downloadAndOpen(item),
                      onAsk: () => askAboutFile(context, item),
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
