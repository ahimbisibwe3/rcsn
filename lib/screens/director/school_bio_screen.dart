import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/errors/app_failure.dart';
import '../../data/models/school_bio.dart';
import '../../data/repositories/school_repository.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/common/app_error_display.dart';
import '../../widgets/common/app_loading_indicator.dart';
import '../../widgets/staff/director_drawer.dart';
import '../../widgets/staff/staff_drawer.dart';
import '../../widgets/forms/app_text_field.dart';
import 'image_field.dart';

/// School name, contacts and accreditation codes. The Leading Director edits;
/// other Directors read.
class SchoolBioScreen extends StatefulWidget {
  const SchoolBioScreen({super.key});

  @override
  State<SchoolBioScreen> createState() => _SchoolBioScreenState();
}

class _SchoolBioScreenState extends State<SchoolBioScreen> {
  final _formKey = GlobalKey<FormState>();
  final _repository = SchoolRepository();
  final _name = TextEditingController();
  final _motto = TextEditingController();
  final _address = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _year = TextEditingController();
  final _codes = {
    for (final key in schoolCodeLabels.keys) key: TextEditingController(),
  };
  final _verified = <String, bool>{};

  Uint8List? _logo;
  bool _loading = true;
  bool _loaded = false;
  bool _saving = false;
  AppFailure? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [
      _name,
      _motto,
      _address,
      _phone,
      _email,
      _year,
      ..._codes.values,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final bio = await _repository.fetchBio();
      _name.text = bio.name;
      _motto.text = bio.motto;
      _address.text = bio.address;
      _phone.text = bio.phone;
      _email.text = bio.email;
      _year.text = bio.yearFounded?.toString() ?? '';
      for (final key in schoolCodeLabels.keys) {
        _codes[key]!.text = bio.code(key).value;
        _verified[key] = bio.code(key).verified;
      }
      _logo = bio.logo;
      _loaded = true;
    } on AppFailure catch (e) {
      _error = e;
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await _repository.saveBio(SchoolBio(
        name: _name.text,
        motto: _motto.text,
        address: _address.text,
        phone: _phone.text,
        email: _email.text,
        yearFounded: int.parse(_year.text.trim()),
        codes: {
          for (final key in schoolCodeLabels.keys)
            key: SchoolCode(
              value: _codes[key]!.text,
              verified: _verified[key] ?? false,
            ),
        },
        logo: _logo,
      ));
      messenger.showSnackBar(const SnackBar(content: Text('Saved.')));
      if (mounted) Navigator.of(context).maybePop();
    } on AppFailure catch (e) {
      _error = e;
    }
    if (mounted) setState(() => _saving = false);
  }

  Widget _field(
    TextEditingController controller,
    String label,
    int max, {
    TextInputType keyboardType = TextInputType.text,
  }) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: AppTextField(
          controller: controller,
          label: label,
          keyboardType: keyboardType,
          validator: (v) => (v ?? '').trim().length > max
              ? 'At most $max characters'
              : null,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final canEdit =
        context.watch<AuthProvider>().staffAccount?.isLeadingDirector ?? false;
    return Scaffold(
      appBar: AppBar(
        leading: const DrawerMenuButton(),
        title: const Text('School profile'),
      ),
      drawer: directorDrawer(context, current: 'school'),
      body: _loading
          ? const AppLoadingIndicator()
          // Never offer to save over details that could not be read.
          : !_loaded
              ? Center(
                  child: TextButton(
                    onPressed: _load,
                    child: Text('${_error?.message ?? ''}\nTap to try again.'),
                  ),
                )
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (!canEdit)
                          const Text(
                            'Only the Leading Director can change these.',
                          ),
                        ImageField(
                          label: 'logo',
                          bytes: _logo,
                          onPicked: canEdit
                              ? (b) => setState(() => _logo = b)
                              : null,
                        ),
                        const SizedBox(height: 16),
                        AbsorbPointer(
                          absorbing: !canEdit,
                          child: _form(),
                        ),
                        if (_error != null) AppInlineError(failure: _error!),
                        if (canEdit)
                          ElevatedButton(
                            onPressed: _saving ? null : _save,
                            child: Text(_saving ? 'Saving...' : 'Save'),
                          ),
                      ],
                    ),
                  ),
                ),
    );
  }

  Widget _form() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: AppTextField(
              controller: _name,
              label: 'School name',
              validator: (v) {
                final length = (v ?? '').trim().length;
                return length < 2 || length > 150
                    ? 'Enter the school name'
                    : null;
              },
            ),
          ),
          _field(_motto, 'Motto', 200),
          _field(_address, 'Address', 300),
          _field(_phone, 'Phone', 60, keyboardType: TextInputType.phone),
          _field(_email, 'Email', 120,
              keyboardType: TextInputType.emailAddress),
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: AppTextField(
              controller: _year,
              label: 'Year founded',
              keyboardType: TextInputType.number,
              validator: (v) {
                final year = int.tryParse((v ?? '').trim());
                return year == null || year < 1800 || year > DateTime.now().year
                    ? 'Enter the year, for example 2005'
                    : null;
              },
            ),
          ),
          for (final entry in schoolCodeLabels.entries) ...[
            _field(_codes[entry.key]!, entry.value, 60),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('${entry.value} verified'),
              value: _verified[entry.key] ?? false,
              onChanged: (v) => setState(() => _verified[entry.key] = v),
            ),
          ],
        ],
      );
}
