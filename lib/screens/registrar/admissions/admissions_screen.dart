import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_failure.dart';
import '../../../data/models/admission.dart';
import '../../../data/services/admission_api.dart';
import '../../../widgets/common/app_empty_state.dart';
import '../../../widgets/common/app_error_display.dart';
import '../../../widgets/common/app_loading_indicator.dart';
import 'admission_detail_screen.dart';
import 'admission_report_screen.dart';

/// The Registrar and assistants: applications from the Public Space, newest
/// first, filtered by intake and searched by name or reference.
class AdmissionsScreen extends StatefulWidget {
  const AdmissionsScreen({super.key});

  @override
  State<AdmissionsScreen> createState() => _AdmissionsScreenState();
}

class _AdmissionsScreenState extends State<AdmissionsScreen> {
  final _api = AdmissionApi();
  late Future<List<AdmissionRecord>> _records = _api.applications();
  String? _intake;
  String? _stage;
  String _query = '';
  List<AdmissionRecord> _loaded = const [];

  @override
  void dispose() {
    _api.close();
    super.dispose();
  }

  Future<void> _reload() async {
    final next = _api.applications();
    setState(() => _records = next);
    // The builder shows any error.
    await next.then((_) {}, onError: (_) {});
  }

  Widget _list(List<AdmissionRecord> all) {
    final intakes = {for (final r in all) r.intake}.toList()..sort();
    final shown = [
      for (final r in all)
        if ((_intake == null || r.intake == _intake) &&
            (_stage == null || r.stage == _stage) &&
            r.matches(_query))
          r,
    ];
    return RefreshIndicator(
      onRefresh: _reload,
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          TextField(
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              labelText: 'Name or reference',
            ),
            onChanged: (value) => setState(() => _query = value),
          ),
          Wrap(
            spacing: 8,
            children: [
              for (final intake in <String?>[null, ...intakes])
                ChoiceChip(
                  label: Text(intake == null ? 'All' : intakeTitle(intake)),
                  selected: _intake == intake,
                  onSelected: (_) => setState(() => _intake = intake),
                ),
            ],
          ),
          Wrap(
            spacing: 8,
            children: [
              for (final stage in <String?>[
                null,
                'new',
                'contacted',
                'admitted',
                'rejected',
              ])
                ChoiceChip(
                  label: Text(stage == null ? 'Any stage' : stageLabel(stage)),
                  selected: _stage == stage,
                  onSelected: (_) => setState(() => _stage = stage),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text('${shown.length} of ${all.length}'),
          ),
          for (final record in shown)
            Card(
              child: ListTile(
                title: Text(record.fullName),
                subtitle: Text(
                  '${record.reference}\n'
                  '${record.admittedNumber.isNotEmpty ? 'Admitted: ${record.admittedNumber}' : record.stage == 'new' ? (record.programmes.isEmpty ? '' : programmeLabel(record.programmes.first)) : stageLabel(record.stage)}',
                ),
                isThreeLine: true,
                trailing: record.paymentStatus == 'confirmed'
                    ? const Icon(Icons.verified, semanticLabel: 'Fee paid')
                    : const Icon(Icons.hourglass_empty,
                        semanticLabel: 'Fee not confirmed'),
                onTap: () async {
                  final admitted = await Navigator.of(context).push<bool>(
                    MaterialPageRoute<bool>(
                      builder: (_) => AdmissionDetailScreen(record: record),
                    ),
                  );
                  if (admitted == true && mounted) await _reload();
                },
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('Admission applications'),
          actions: [
            IconButton(
              tooltip: 'Report',
              icon: const Icon(Icons.bar_chart),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => AdmissionReportScreen(records: _loaded),
                ),
              ),
            ),
          ],
        ),
        body: FutureBuilder<List<AdmissionRecord>>(
          future: _records,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const AppLoadingIndicator();
            }
            if (snapshot.hasError) {
              final error = snapshot.error;
              return AppErrorDisplay(
                failure: error is AppFailure
                    ? error
                    : UnknownFailure(error.toString()),
                onRetry: _reload,
              );
            }
            final all = snapshot.data!;
            _loaded = all;
            if (all.isEmpty) {
              return const AppEmptyState(
                icon: Icons.assignment_ind,
                title: 'No applications',
                message: 'Applications sent from the Public Space appear here.',
              );
            }
            return _list(all);
          },
        ),
      );
}
