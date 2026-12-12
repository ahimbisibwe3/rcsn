import 'package:material_ui/material_ui.dart';
import '../../../data/repositories/fee_repository.dart';
import 'guardian_dialog.dart';

class GuardianNames extends StatefulWidget {
  final FeeRepository repository;
  final String paymentNumber;
  final bool readOnly;
  const GuardianNames({super.key, 
    required this.repository,
    required this.paymentNumber,
    required this.readOnly,
  });

  @override
  State<GuardianNames> createState() => _GuardianNamesState();
}

class _GuardianNamesState extends State<GuardianNames> {
  late final _names = widget.repository.watchGuardians(widget.paymentNumber);

  @override
  Widget build(BuildContext context) => StreamBuilder<List<String>>(
        stream: _names,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Text('Could not load the parent names.');
          }
          final names = snapshot.data;
          if (names == null) return const Text('Loading parent names…');
          return ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Parent or guardian'),
            subtitle: Text(
              names.isEmpty
                  ? 'Not recorded. Parents cannot see the fees yet.'
                  : names.join('\n'),
            ),
            trailing: widget.readOnly ? null : IconButton(
              icon: const Icon(Icons.edit),
              tooltip: 'Edit parent names',
              onPressed: () => showDialog<void>(
                context: context,
                barrierDismissible: false,
                builder: (_) => GuardianDialog(
                  repository: widget.repository,
                  paymentNumber: widget.paymentNumber,
                  names: names,
                ),
              ),
            ),
          );
        },
      );
}
