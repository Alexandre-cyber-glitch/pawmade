import 'package:flutter/material.dart';

import '../../../../core/api_exception.dart';
import '../../../../core/theme/paw_colors.dart';
import '../../models/living_detail.dart';
import '../../service/living_api.dart';
import 'edit_form_fields.dart';
import 'living_form.dart';
import 'paw_sheet.dart';

/// Ouvre le bloc "Add Pet". Renvoie le living créé,
/// ou `null` si l'utilisateur ferme sans créer.
Future<LivingDetail?> showAddLivingSheet(
  BuildContext context, {
  required LivingApi api,
}) {
  return showPawSheet<LivingDetail>(context, (_) => AddLivingSheet(api: api));
}

class AddLivingSheet extends StatefulWidget {
  final LivingApi api;

  const AddLivingSheet({super.key, required this.api});

  @override
  State<AddLivingSheet> createState() => _AddLivingSheetState();
}

class _AddLivingSheetState extends State<AddLivingSheet> {
  final _formKey = GlobalKey<FormState>();
  final _form = LivingFormData();

  bool _isPlant = false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _form.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final created = await widget.api.create(
        _form.toCreateRequest(isPlant: _isPlant),
      );
      if (!mounted) return;
      Navigator.of(context).pop(created);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return PawSheet(
      title: 'New companion',
      formKey: _formKey,
      actionLabel: _isPlant ? 'Add plant' : 'Add dog',
      onAction: _saving ? null : _create,
      loading: _saving,
      children: [
        if (_error != null) FormErrorBanner(message: _error!),
        const SectionLabel('Type'),
        ChoiceToggle<bool>(
          value: _isPlant,
          enabled: !_saving,
          height: 56,
          onChanged: (isPlant) => setState(() => _isPlant = isPlant!),
          options: const [
            (
              value: false,
              label: 'Dog',
              icon: Icons.pets,
              color: PawColors.caramel,
            ),
            (
              value: true,
              label: 'Plant',
              icon: Icons.local_florist,
              color: Color(0xFF5E9E6E),
            ),
          ],
        ),
        const SectionLabel('Informations'),
        // Le nom est gardé si on change de type en cours de route.
        LivingFormFields(
          key: ValueKey(_isPlant),
          data: _form,
          isPlant: _isPlant,
          enabled: !_saving,
          onChanged: () => setState(() {}),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Row(
            children: [
              Icon(
                Icons.photo_camera_outlined,
                size: 16,
                color: Colors.grey.shade600,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'You can add photos right after.',
                  style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
