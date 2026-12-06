import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/api_exception.dart';
import '../../../../core/theme/paw_colors.dart';
import '../../models/expense.dart';
import '../../models/living_summary.dart';
import '../../service/living_api.dart';
import '../edit/edit_form_fields.dart';
import '../edit/living_form.dart' show FormErrorBanner;
import '../edit/paw_sheet.dart';

/// Ouvre le bloc "dépense" : nouvelle dépense, ou modification de
/// [existing]. [livingId] : animal proposé par défaut.
/// Renvoie la dépense enregistrée, ou `null` si l'utilisateur ferme.
Future<Expense?> showExpenseSheet(
  BuildContext context, {
  required LivingApi api,
  required List<LivingSummary> livings,
  int? livingId,
  Expense? existing,
}) {
  return showPawSheet<Expense>(
    context,
    (_) => ExpenseSheet(
      api: api,
      livings: livings,
      livingId: livingId,
      existing: existing,
    ),
  );
}

String? validateExpenseLabel(String? value) =>
    (value?.trim().length ?? 0) > 100 ? 'Max 100 characters' : null;

class ExpenseSheet extends StatefulWidget {
  final LivingApi api;
  final List<LivingSummary> livings;
  final int? livingId;
  final Expense? existing;

  const ExpenseSheet({
    super.key,
    required this.api,
    required this.livings,
    this.livingId,
    this.existing,
  });

  @override
  State<ExpenseSheet> createState() => _ExpenseSheetState();
}

class _ExpenseSheetState extends State<ExpenseSheet> {
  final _formKey = GlobalKey<FormState>();
  late final _amount = TextEditingController(
    text: widget.existing == null
        ? ''
        : widget.existing!.amount.toStringAsFixed(2),
  );
  late final _label = TextEditingController(text: widget.existing?.label ?? '');
  late ExpenseCategory _category =
      widget.existing?.category ?? ExpenseCategory.food;
  late DateTime _spentOn = widget.existing?.spentOn ?? _today;
  late int? _livingId =
      widget.existing?.livingId ??
      widget.livingId ??
      (widget.livings.isEmpty ? null : widget.livings.first.id);

  bool _saving = false;
  String? _error;

  bool get _isEdit => widget.existing != null;

  static DateTime get _today {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  @override
  void dispose() {
    _amount.dispose();
    _label.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final livingId = _livingId;
    if (livingId == null) {
      setState(() => _error = 'Choose a pet.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final saved = await widget.api.saveExpense(
        SaveExpenseRequest(
          livingId: livingId,
          amount: double.parse(_amount.text.trim().replaceAll(',', '.')),
          category: _category,
          label: blankToNull(_label.text),
          spentOn: _spentOn,
        ),
        id: widget.existing?.id,
      );
      if (!mounted) return;
      Navigator.of(context).pop(saved);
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
      title: _isEdit ? 'Edit expense' : 'New expense',
      formKey: _formKey,
      actionLabel: _isEdit ? 'Save changes' : 'Save expense',
      onAction: _saving ? null : _save,
      loading: _saving,
      children: [
        if (_error != null) FormErrorBanner(message: _error!),
        const SectionLabel('Amount'),
        PawTextField(
          controller: _amount,
          label: 'Amount',
          hint: '42.90',
          suffixText: '€',
          icon: Icons.euro_outlined,
          validator: validateAmount,
          enabled: !_saving,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
          ],
        ),
        const SectionLabel('Category'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final c in ExpenseCategory.values)
              ChoiceChip(
                avatar: Icon(c.icon, size: 18, color: c.color),
                label: Text(c.label),
                selected: c == _category,
                onSelected: _saving
                    ? null
                    : (_) => setState(() => _category = c),
                selectedColor: c.color.withValues(alpha: 0.16),
                backgroundColor: Colors.white,
                showCheckmark: false,
                side: BorderSide(
                  color: c == _category ? c.color : PawColors.border,
                ),
                labelStyle: TextStyle(
                  fontWeight: c == _category
                      ? FontWeight.w700
                      : FontWeight.w500,
                  color: PawColors.textDark,
                ),
              ),
          ],
        ),
        const SectionLabel('Details'),
        PawTextField(
          controller: _label,
          label: 'Label (optional)',
          hint: 'Kibble 12 kg, rabies vaccine…',
          icon: Icons.edit_note_outlined,
          validator: validateExpenseLabel,
          enabled: !_saving,
        ),
        PawDateField(
          label: 'Date',
          value: _spentOn,
          enabled: !_saving,
          clearable: false,
          onChanged: (d) => setState(() => _spentOn = d ?? _today),
        ),
        if (widget.livings.length > 1)
          DropdownButtonFormField<int>(
            key: const ValueKey('expense_pet'),
            initialValue: _livingId,
            isExpanded: true,
            borderRadius: BorderRadius.circular(14),
            dropdownColor: Colors.white,
            decoration: pawInputDecoration('Pet', icon: Icons.pets_outlined),
            items: [
              for (final l in widget.livings)
                DropdownMenuItem(value: l.id, child: Text(l.name)),
            ],
            onChanged: _saving ? null : (id) => setState(() => _livingId = id),
          ),
      ],
    );
  }
}
