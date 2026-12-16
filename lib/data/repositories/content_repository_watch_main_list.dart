part of 'content_repository.dart';

extension ContentRepositoryWatchMainList on ContentRepository {
  /// Non-archived files, newest first.
  Stream<List<ContentItem>> watchMainList(String subjectId) {
    return _content
        .where('subjectId', isEqualTo: subjectId)
        .where('isArchived', isEqualTo: false)
        .orderBy('uploadedAt', descending: true)
        .snapshots()
        .map((snap) => snap.docs.map(ContentItem.fromFirestore).toList());
  }

  /// Archived files.
  Stream<List<ContentItem>> watchArchive(String subjectId) {
    return _content
        .where('subjectId', isEqualTo: subjectId)
        .where('isArchived', isEqualTo: true)
        .orderBy('uploadedAt', descending: true)
        .snapshots()
        .map((snap) => snap.docs.map(ContentItem.fromFirestore).toList());
  }

  /// Manual archive, the only way isArchived becomes true.
  Future<void> archiveItem(String contentItemId) async {
    await ConnectivityGuard.requireOnline();
    await _content.doc(contentItemId).update({'isArchived': true});
  }

  /// Return to the main list.
  Future<void> unarchiveItem(String contentItemId) async {
    await ConnectivityGuard.requireOnline();
    await _content.doc(contentItemId).update({'isArchived': false});
  }

  Future<void> updateDescription({
    required String contentItemId,
    required String description,
  }) async {
    await ConnectivityGuard.requireOnline();
    await _content.doc(contentItemId).update({'description': description});
  }

  /// A tutor relabels their own file. Same 2 to 60 character rule as upload.
  Future<void> updateCategory({
    required String contentItemId,
    required String category,
  }) async {
    await ConnectivityGuard.requireOnline();
    final clean = cleanCategory(category);
    if (clean == null) {
      throw const UnknownFailure(
        'The category must be $kCategoryMinLength to $kCategoryMaxLength '
        'characters.',
      );
    }
    await _content.doc(contentItemId).update({'category': clean});
  }

  /// Permanently removes record and stored file.
  Future<void> deleteItem({
    required String contentItemId,
    required String storagePath,
  }) async {
    await ConnectivityGuard.requireOnline();
    // The Worker checks ownership against the record, so the file goes first.
    // Removing a missing file counts as done, so a repeat finishes the job.
    await _storageService.deleteFile(storagePath);
    try {
      await _content.doc(contentItemId).delete();
    } on FirebaseException {
      throw const UnknownFailure(
        'The file was removed but its entry is still listed. Tap Delete '
        'again to finish.',
      );
    }
  }
}
