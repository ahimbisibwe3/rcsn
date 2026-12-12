import 'package:firebase_auth/firebase_auth.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/utils/staff_access.dart';
import '../../../data/models/signed_document.dart';
import '../../../data/repositories/signed_document_repository.dart';
import '../../../widgets/common/app_error_display.dart';
import '../../../widgets/common/app_loading_indicator.dart';
import '../../../widgets/staff/section_drawers.dart';

/// Result slips and transcripts kept for signing. The Registrar sees them all;
/// the Principal and Deputy see what waits for them, and what was released.
class SignedDocumentsScreen extends StatelessWidget {
  const SignedDocumentsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final access = StaffAccess.of(context);
    final repository = SignedDocumentRepository();
    final drawer = appDrawer(context, current: 'signed-documents');
    if (access.isRegistrarDuty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Signed documents')),
        drawer: drawer,
        body: _DocumentList(
          stream: repository.watchAll(),
          empty: 'Nothing kept for signing yet. Open a student, prepare a '
              'slip or transcript and tap Keep for signing.',
        ),
      );
    }
    // Principal and Deputy.
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Signed documents'),
          bottom: const TabBar(
            tabs: [Tab(text: 'Waiting for me'), Tab(text: 'Released')],
          ),
        ),
        drawer: drawer,
        body: TabBarView(
          children: [
            _DocumentList(
              stream: repository.watchForSigner(),
              keep: (d) => d.status == SignedDocumentStatus.awaitingSignature,
              empty: 'Nothing is waiting for your signature.',
            ),
            _DocumentList(
              stream: repository.watchReleased(),
              empty: 'No released documents yet.',
            ),
          ],
        ),
      ),
    );
  }
}

class _DocumentList extends StatelessWidget {
  final Stream<List<SignedDocument>> stream;
  final bool Function(SignedDocument)? keep;
  final String empty;

  const _DocumentList({required this.stream, required this.empty, this.keep});

  @override
  Widget build(BuildContext context) {
    final me = FirebaseAuth.instance.currentUser?.uid;
    return StreamBuilder<List<SignedDocument>>(
      stream: stream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return AppErrorDisplay(
            failure: const CourseworkFailure(
              'Could not load the documents. Check your connection.',
            ),
            onRetry: () {},
          );
        }
        final all = snapshot.data;
        if (all == null) return const AppLoadingIndicator();
        final shown = [
          for (final d in all)
            if (keep == null || keep!(d)) d,
        ];
        if (shown.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(empty, textAlign: TextAlign.center),
            ),
          );
        }
        return ListView(
          children: [
            for (final d in shown)
              ListTile(
                leading: Icon(
                  d.isReleased ? Icons.verified : Icons.draw_outlined,
                ),
                title: Text('${d.title}: ${d.studentName}'),
                subtitle: Text(
                  '${d.studentNumber} · ${d.status.label}'
                  '${d.signerName == null ? '' : ' · for ${d.signerName}'}'
                  '${d.signedBy(me ?? '') ? ' · you signed' : ''}'
                  '${d.updatedAt == null ? '' : ' · ${DateFormat('d MMM').format(d.updatedAt!)}'}',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push(AppRoutes.signedDocument, extra: d.id),
              ),
          ],
        );
      },
    );
  }
}
