part of 'tutor_subject_screen.dart';

extension _TutorSubjectActions on _TutorSubjectScreenState {
  Subject? _resolveSubject() {
    final extra = GoRouterState.of(context).extra;
    if (extra is Subject) return extra;
    return null;
  }

  Future<void> _downloadAndOpen(ContentItem item) async {
    // Blocking spinner: large files are slow.
    if (!mounted) return;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(
        child: Card(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(color: AppColors.primary),
                SizedBox(height: 16),
                Text('Downloading…'),
              ],
            ),
          ),
        ),
      ),
    );

    try {
      final dir = await getApplicationDocumentsDirectory();
      final localPath = '${dir.path}/${item.fileName}';
      final file = await _storageService.downloadForOffline(
        storagePath: item.storagePath,
        localPath: localPath,
      );

      if (!mounted) return;
      Navigator.of(context).pop(); // dismiss download dialog

      final result = await OpenFilex.open(file.path);
      if (result.type != ResultType.done && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              result.message.isNotEmpty
                  ? result.message
                  : 'Could not open the file.',
            ),
          ),
        );
      }
    } on AppFailure catch (e) {
      if (!mounted) return;
      Navigator.of(context).pop(); // dismiss download dialog
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } catch (e) {
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Download failed: $e')),
      );
    }
  }

  Future<void> _archive(String contentItemId) async {
    try {
      await context.read<ContentProvider>().archiveItem(contentItemId);
    } on AppFailure catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    }
  }

  /// The uploading tutor relabels a file: suggestions or their own words.
  Future<void> _changeCategory(ContentItem item) async {
    final controller = TextEditingController(text: item.category);
    final chosen = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Change category'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: CategoryPicker(
                controller: controller,
                onChanged: () => setLocal(() {}),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: cleanCategory(controller.text) == null
                  ? null
                  : () => Navigator.of(ctx).pop(controller.text),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    final clean = cleanCategory(chosen);
    if (clean == null || clean == item.category || !mounted) return;
    try {
      await context.read<ContentProvider>().updateCategory(
            contentItemId: item.id,
            category: clean,
          );
    } on AppFailure catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not change the category: $e')),
      );
    }
  }
}
