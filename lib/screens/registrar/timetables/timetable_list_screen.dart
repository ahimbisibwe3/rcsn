import '../../../core/utils/staff_access.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/models/timetable.dart';
import '../../../data/models/timetable_templates.dart';
import '../../../data/repositories/timetable_repository.dart';
import '../../../providers/student_provider.dart';
import '../../../widgets/common/app_empty_state.dart';
import '../../../widgets/common/app_error_display.dart';
import '../../../widgets/common/app_loading_indicator.dart';
import '../../public/public_post_widgets.dart';
import '../../../widgets/staff/section_drawers.dart';
import '../../../widgets/staff/staff_drawer.dart';
import 'timetable_list_mode.dart';

export 'timetable_list_mode.dart' show TimetableListMode, trackText;

part 'timetable_list_tile.dart';
part 'timetable_list_actions.dart';

class TimetableListScreen extends StatelessWidget {
  final TimetableListMode mode;

  const TimetableListScreen({super.key, required this.mode});

  @override
  Widget build(BuildContext context) {
    // Staff get the academic drawer.
    final isStaffView = mode == TimetableListMode.registrar ||
        mode == TimetableListMode.principal;
    return Scaffold(
      appBar: AppBar(
        leading: isStaffView ? const DrawerMenuButton() : null,
        title: Text(modeTitle(mode)),
      ),
      drawer: isStaffView
          ? academicDrawer(context, current: 'timetables')
          : null,
      body: TimetableListBody(mode: mode),
    );
  }
}

/// The list without a Scaffold, so the Public Space can embed it as a tab.
class TimetableListBody extends StatefulWidget {
  final TimetableListMode mode;

  const TimetableListBody({super.key, required this.mode});

  @override
  State<TimetableListBody> createState() => _TimetableListBodyState();
}

class _TimetableListBodyState extends State<TimetableListBody>
    with AutomaticKeepAliveClientMixin {
  final _repository = TimetableRepository();
  late Future<List<Timetable>> _future;
  String? _busyId;

  @override
  bool get wantKeepAlive => true;

  bool get _canEdit => widget.mode == TimetableListMode.registrar;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<void> _refresh() async {
    final next = _load();
    setState(() => _future = next);
    try {
      await next;
    } catch (_) {
      // The FutureBuilder shows the error.
    }
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _open(Timetable t) async {
    if (_canEdit) {
      await context.push(AppRoutes.registrarTimetableEdit(t.id));
      if (mounted) _refresh();
    } else {
      await context.push(AppRoutes.timetableView(t.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    final list = RefreshIndicator(
      onRefresh: _refresh,
      child: FutureBuilder<List<Timetable>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const AppLoadingIndicator();
          }
          if (snapshot.hasError) {
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: 96),
              children: [
                const SizedBox(height: 60),
                AppErrorDisplay(
                  failure: UnknownFailure(snapshot.error.toString()),
                  onRetry: _refresh,
                ),
              ],
            );
          }

          final items = snapshot.data ?? const <Timetable>[];
          if (items.isEmpty) {
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: 96),
              children: [
                const SizedBox(height: 60),
                AppEmptyState(
                  icon: Icons.calendar_month,
                  title: 'No timetables yet',
                  message: _canEdit
                      ? 'Tap "New" to build the first one from a template.'
                      : 'Nothing has been published here yet. Check back soon.',
                ),
              ],
            );
          }

          return ListView.separated(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(bottom: 96),
            itemCount: items.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, i) => _tile(items[i]),
          );
        },
      ),
    );

    if (!_canEdit) return list;

    return Stack(
      children: [
        Positioned.fill(child: list),
        Positioned(
          right: 16,
          bottom: 16,
          child: FloatingActionButton.extended(
            onPressed: _create,
            icon: const Icon(Icons.add),
            label: const Text('New'),
          ),
        ),
      ],
    );
  }
}
