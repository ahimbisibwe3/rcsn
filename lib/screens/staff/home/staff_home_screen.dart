import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/staff_access.dart';
import '../../../data/models/timetable.dart';
import '../../../data/repositories/public_post_repository.dart';
import '../../../data/repositories/timetable_repository.dart';
import '../../../providers/auth_provider.dart';
import '../../../data/services/notification_service.dart';
import '../../../widgets/staff/section_drawers.dart';
import '../../../widgets/staff/staff_drawer.dart';
import '../../public/public_post_widgets.dart';
import '../../verification/approvals_home_card.dart';
import '../../../widgets/device/device_access_flow.dart';

part 'staff_home_actions.dart';

/// Staff home: logo, welcome, unfinished work.
class StaffHomeScreen extends StatefulWidget {
  const StaffHomeScreen({super.key});

  @override
  State<StaffHomeScreen> createState() => _StaffHomeScreenState();
}

class _Unfinished {
  final List<Timetable> drafts;
  final int pendingPosts;

  const _Unfinished(this.drafts, this.pendingPosts);

  bool get isEmpty => drafts.isEmpty && pendingPosts == 0;
}

class _StaffHomeScreenState extends State<StaffHomeScreen> {
  final _notificationService = NotificationService();
  StreamSubscription<RemoteMessage>? _foregroundMessages;
  StreamSubscription<RemoteMessage>? _openedMessages;
  late Future<_Unfinished> _future;

  @override
  void initState() {
    super.initState();
    DeviceAccessFlow.runOnce(context);
    _future = _load();
    unawaited(_registerNotificationDevice());
    _foregroundMessages =
        _notificationService.onForegroundMessage.listen(_showPushAlert);
    _openedMessages = _notificationService.onMessageOpenedApp.listen(
      (_) => _openNotices(),
    );
    unawaited(_openInitialNotification());
  }

  Future<void> _registerNotificationDevice() async {
    try {
      await _notificationService.registerDevice();
    } catch (_) {
      // Push is optional; the in-app notice list remains available.
    }
  }

  void _showPushAlert(RemoteMessage message) {
    if (!mounted) return;
    final title = message.notification?.title ?? 'New notification';
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(title)));
  }

  void _openNotices() {
    if (mounted) context.push(AppRoutes.notices);
  }

  Future<void> _openInitialNotification() async {
    final message = await _notificationService.getInitialMessage();
    if (message == null || !mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => _openNotices());
  }

  @override
  void dispose() {
    unawaited(_foregroundMessages?.cancel());
    unawaited(_openedMessages?.cancel());
    unawaited(_notificationService.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final staff = auth.staffAccount;
    final access = StaffAccess(auth.resolvedRole, roles: staff?.roles ?? const []);

    return Scaffold(
      appBar: AppBar(
        leading: const DrawerMenuButton(),
        title: Text(staff?.positionLabel ?? 'Home'),
      ),
      drawer: homeDrawer(context),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 28, 20, 32),
          children: [
            Center(
              child: Image.asset(
                'assets/icons/app_icon.png',
                height: 120,
                errorBuilder: (_, __, ___) => const Icon(
                  Icons.local_hospital,
                  size: 96,
                  color: AppColors.primary,
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Welcome,',
              textAlign: TextAlign.center,
              style: AppTypography.bodyMuted(context),
            ),
            Text(
              staff?.name ?? '',
              textAlign: TextAlign.center,
              style: AppTypography.heading2(context),
            ),
            const SizedBox(height: 32),
            ApprovalsHomeCard(
              access: access,
              onTap: () => _open(AppRoutes.approvals),
            ),
            if (access.hasNoRoles)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.info_outline, color: AppColors.primary),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'No roles assigned yet. '
                          'Please contact the administrators.',
                          style: AppTypography.body(context),
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else ...[
            Text('Unfinished', style: AppTypography.heading3(context)),
            const SizedBox(height: 8),
            FutureBuilder<_Unfinished>(
              future: _future,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                final data = snapshot.data ?? const _Unfinished([], 0);
                if (data.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      'Nothing unfinished. You are all caught up.',
                      style: AppTypography.bodyMuted(context),
                    ),
                  );
                }
                return Column(
                  children: [
                    if (data.pendingPosts > 0)
                      Card(
                        child: ListTile(
                          leading: const Icon(Icons.fact_check,
                              color: AppColors.primary),
                          title: Text(
                            data.pendingPosts == 1
                                ? '1 tutor post waiting for review'
                                : '${data.pendingPosts} tutor posts waiting for review',
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => _open(AppRoutes.publicReview),
                        ),
                      ),
                    for (final draft in data.drafts)
                      Card(
                        child: ListTile(
                          leading: Icon(draft.type.icon,
                              color: AppColors.primary),
                          title: Text(draft.title),
                          subtitle: Text(
                            'Draft${draft.updatedAt == null ? '' : ' · updated ${formatPostDate(draft.updatedAt)}'}',
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => _open(
                            // Registrar edits; others view.
                            access.isRegistrar
                                ? AppRoutes.registrarTimetableEdit(draft.id)
                                : AppRoutes.timetableView(draft.id),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
            ],
          ],
        ),
      ),
    );
  }
}
