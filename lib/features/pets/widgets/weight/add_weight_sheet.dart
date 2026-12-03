import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/api_exception.dart';
import '../../models/living_labels.dart';
import '../../models/weight_entry.dart';
import '../../service/living_api.dart';
import '../edit/edit_form_fields.dart';
import '../edit/living_form.dart' show FormErrorBanner;
import '../edit/paw_sheet.dart';

/// Ouvre le bloc "nouvelle pesée". Renvoie la pesée créée,
/// ou `null` si l'utilisateur ferme sans enregistrer.
Future<WeightEntry?> showAddWeightSheet(
  BuildContext context, {
  required LivingApi api,
  required int livingId,
  double? lastWeight,
}) {
  return showPawSheet<WeightEntry>(
    context,
    (_) => AddWeightSheet(api: api, livingId: livingId, lastWeight: lastWeight),
  );
}

/// Poids obligatoire, puis mêmes règles que le back (> 0, < 1000, 2 décimales).
String? validateRequiredWeight(String? value) {
  if ((value?.trim() ?? '').isEmpty) return 'Weight is required';
  return validateWeight(value);
}

String? validateWeightNote(String? value) =>
    (value?.trim().length ?? 0) > 200 ? 'Max 200 characters' : null;

class AddWeightSheet extends StatefulWidget {
  final LivingApi api;
  final int livingId;

  /// Dernier poids connu : affiché en indice dans le champ.
  final double? lastWeight;

  const AddWeightSheet({
    super.key,
    required this.api,
    required this.livingId,
    this.lastWeight,
  });

  @override
  State<AddWeightSheet> createState() => _AddWeightSheetState();
}

class _AddWeightSheetState extends State<AddWeightSheet> {
  final _formKey = GlobalKey<FormState>();
  final _weight = TextEditingController();
  final _note = TextEditingController();

  /// Jour de la pesée : aujourd'hui par défaut.
  DateTime? _date = _today();

  bool _saving = false;
  String? _error;

  static DateTime _today() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  @override
  void dispose() {
    _weight.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final entry = await widget.api.addWeight(
        widget.livingId,
        CreateWeightEntryRequest(
          weight: double.parse(_weight.text.trim().replaceAll(',', '.')),
          measuredOn: _date ?? _today(), // date effacée -> aujourd'hui
          note: blankToNull(_note.text),
        ),
      );
      if (!mounted) return;
      Navigator.of(context).pop(entry);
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
    final last = widget.lastWeight;
    return PawSheet(
      title: 'New weigh-in',
      formKey: _formKey,
      actionLabel: 'Save weigh-in',
      onAction: _saving ? null : _save,
      loading: _saving,
      children: [
        if (_error != null) FormErrorBanner(message: _error!),
        const SectionLabel('Weigh-in'),
        PawTextField(
          controller: _weight,
          label: 'Weight',
          hint: last == null ? '12.5' : formatKg(last).replaceAll(' kg', ''),
          helper: last == null ? null : 'Last weigh-in: ${formatKg(last)}',
          suffixText: 'kg',
          icon: Icons.monitor_weight_outlined,
          validator: validateRequiredWeight,
          enabled: !_saving,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
          ],
        ),
        PawDateField(
          label: 'Date',
          value: _date,
          enabled: !_saving,
          helper: _date == null ? 'Today' : null,
          onChanged: (d) => setState(() => _date = d),
        ),
        PawTextField(
          controller: _note,
          label: 'Note (optional)',
          hint: 'After the walk, at the vet…',
          icon: Icons.notes_outlined,
          validator: validateWeightNote,
          enabled: !_saving,
        ),
      ],
    );
  }
}
