import 'package:flutter/material.dart';

import '../../../../core/api_exception.dart';
import '../../../../core/theme/paw_colors.dart';
import '../../models/health_event.dart';
import '../../service/living_api.dart';
import '../edit/edit_form_fields.dart';
import '../edit/living_form.dart' show FormErrorBanner;
import '../edit/paw_sheet.dart';

/// Ouvre le bloc "soin" :
/// - [existing] : modifier ce soin ;
/// - [renew] : nouveau soin prérempli (même type et nom), ex. depuis un rappel ;
/// - rien : nouveau soin vide.
/// Renvoie le soin enregistré, ou `null` si l'utilisateur ferme.
Future<HealthEvent?> showHealthEventSheet(
  BuildContext context, {
  required LivingApi api,
  required int livingId,
  HealthEvent? existing,
  UpcomingCare? renew,
}) {
  return showPawSheet<HealthEvent>(
    context,
    (_) => HealthEventSheet(
      api: api,
      livingId: livingId,
      existing: existing,
      renew: renew,
    ),
  );
}

/// Rappel proposé pour ce type de soin (null = pas de rappel par défaut).
DateTime? defaultNextDue(HealthCareType type, DateTime doneOn) {
  final months = type.defaultIntervalMonths;
  return months == null ? null : addMonths(doneOn, months);
}

String? validateCareLabel(String? value) =>
    (value?.trim().length ?? 0) > 100 ? 'Max 100 characters' : null;

String? validateCareNote(String? value) =>
    (value?.trim().length ?? 0) > 300 ? 'Max 300 characters' : null;

class HealthEventSheet extends StatefulWidget {
  final LivingApi api;
  final int livingId;
  final HealthEvent? existing;
  final UpcomingCare? renew;

  const HealthEventSheet({
    super.key,
    required this.api,
    required this.livingId,
    this.existing,
    this.renew,
  });

  @override
  State<HealthEventSheet> createState() => _HealthEventSheetState();
}

class _HealthEventSheetState extends State<HealthEventSheet> {
  final _formKey = GlobalKey<FormState>();
  late final _label = TextEditingController(
    text: widget.existing?.label ?? widget.renew?.label ?? '',
  );
  late final _note = TextEditingController(text: widget.existing?.note ?? '');

  late HealthCareType _type =
      widget.existing?.type ?? widget.renew?.type ?? HealthCareType.vaccine;
  late DateTime _doneOn = widget.existing?.doneOn ?? _today;
  late bool _remind = widget.existing != null
      ? widget.existing!.nextDueOn != null
      : _type.defaultIntervalMonths != null;
  late DateTime? _nextDueOn =
      widget.existing?.nextDueOn ?? defaultNextDue(_type, _doneOn);

  /// Tant que l'utilisateur n'a pas choisi lui-même la date de rappel,
  /// elle suit le type et la date du soin. En édition, on n'y touche pas.
  late bool _reminderTouched = widget.existing != null;

  bool _saving = false;
  String? _error;

  bool get _isEdit => widget.existing != null;

  static DateTime get _today {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  @override
  void dispose() {
    _label.dispose();
    _note.dispose();
    super.dispose();
  }

  void _setType(HealthCareType type) {
    setState(() {
      _type = type;
      if (!_reminderTouched) {
        _remind = type.defaultIntervalMonths != null;
        _nextDueOn = defaultNextDue(type, _doneOn);
      }
    });
  }

  void _setDoneOn(DateTime? date) {
    setState(() {
      _doneOn = date ?? _today;
      if (!_reminderTouched) _nextDueOn = defaultNextDue(_type, _doneOn);
    });
  }

  void _setReminderIn(int months) {
    setState(() {
      _reminderTouched = true;
      _remind = true;
      _nextDueOn = addMonths(_doneOn, months);
    });
  }

  String? _reminderError() {
    if (!_remind) return null;
    final next = _nextDueOn;
    if (next == null) return 'Pick a reminder date, or turn the reminder off.';
    if (!next.isAfter(_doneOn)) {
      return 'The reminder must be after the care date.';
    }
    return null;
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    final formOk = _formKey.currentState?.validate() ?? false;
    final reminderError = _reminderError();
    if (!formOk || reminderError != null) {
      setState(() => _error = reminderError);
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    final request = SaveHealthEventRequest(
      type: _type,
      label: blankToNull(_label.text),
      doneOn: _doneOn,
      nextDueOn: _remind ? _nextDueOn : null,
      note: blankToNull(_note.text),
    );

    try {
      final existing = widget.existing;
      final saved = existing == null
          ? await widget.api.addHealthEvent(widget.livingId, request)
          : await widget.api.updateHealthEvent(
              widget.livingId,
              existing.id,
              request,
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
      title: _isEdit ? 'Edit care' : 'New care',
      formKey: _formKey,
      actionLabel: _isEdit ? 'Save changes' : 'Save care',
      onAction: _saving ? null : _save,
      loading: _saving,
      children: [
        if (_error != null) FormErrorBanner(message: _error!),
        const SectionLabel('Type'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final type in HealthCareType.values)
              _TypeChip(
                type: type,
                selected: type == _type,
                onTap: _saving ? null : () => _setType(type),
              ),
          ],
        ),
        const SectionLabel('Details'),
        PawTextField(
          controller: _label,
          label: 'Name (optional)',
          hint: _labelHint(_type),
          icon: Icons.edit_note_outlined,
          validator: validateCareLabel,
          enabled: !_saving,
        ),
        PawDateField(
          label: 'Done on',
          value: _doneOn,
          enabled: !_saving,
          clearable: false,
          onChanged: _setDoneOn,
        ),
        _buildReminder(),
        PawTextField(
          controller: _note,
          label: 'Note (optional)',
          hint: 'Vet, batch number, reaction…',
          icon: Icons.notes_outlined,
          validator: validateCareNote,
          enabled: !_saving,
        ),
      ],
    );
  }

  Widget _buildReminder() {
    final next = _nextDueOn;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 6, 8, 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: PawColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.notifications_active_outlined,
                  size: 20,
                  color: PawColors.caramel,
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Reminder',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: PawColors.textDark,
                    ),
                  ),
                ),
                Switch(
                  key: const ValueKey('reminder_switch'),
                  value: _remind,
                  activeThumbColor: PawColors.caramel,
                  onChanged: _saving
                      ? null
                      : (on) => setState(() {
                          _reminderTouched = true;
                          _remind = on;
                          _nextDueOn ??=
                              defaultNextDue(_type, _doneOn) ??
                              addMonths(_doneOn, 12);
                        }),
                ),
              ],
            ),
            if (_remind) ...[
              const SizedBox(height: 4),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final (months, text) in const [
                    (1, '1 month'),
                    (3, '3 months'),
                    (6, '6 months'),
                    (12, '1 year'),
                  ])
                    ChoiceChip(
                      label: Text(text),
                      selected: next == addMonths(_doneOn, months),
                      onSelected: _saving
                          ? null
                          : (_) => _setReminderIn(months),
                      selectedColor: PawColors.caramel.withValues(alpha: 0.18),
                      backgroundColor: PawColors.cream,
                      showCheckmark: false,
                      side: BorderSide(color: PawColors.border),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
              const SizedBox(height: 10),
              PawDateField(
                label: 'Next due',
                value: next,
                enabled: !_saving,
                clearable: false,
                firstDate: _doneOn.add(const Duration(days: 1)),
                lastDate: DateTime(_today.year + 10),
                helper: next == null ? null : dueLabel(next),
                onChanged: (d) => setState(() {
                  _reminderTouched = true;
                  _nextDueOn = d;
                }),
              ),
            ],
          ],
        ),
      ),
    );
  }

  static String _labelHint(HealthCareType type) => switch (type) {
    HealthCareType.vaccine => 'Rabies, DHPP, Leptospirosis…',
    HealthCareType.deworming => 'Product name…',
    HealthCareType.fleaTick => 'Product name…',
    HealthCareType.vetVisit => 'Check-up, Dr Martin…',
    HealthCareType.other => 'What was done?',
  };
}

class _TypeChip extends StatelessWidget {
  final HealthCareType type;
  final bool selected;
  final VoidCallback? onTap;

  const _TypeChip({required this.type, required this.selected, this.onTap});

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      avatar: Icon(type.icon, size: 18, color: type.color),
      label: Text(type.label),
      selected: selected,
      onSelected: onTap == null ? null : (_) => onTap!(),
      selectedColor: type.color.withValues(alpha: 0.16),
      backgroundColor: Colors.white,
      showCheckmark: false,
      side: BorderSide(color: selected ? type.color : PawColors.border),
      labelStyle: TextStyle(
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
        color: PawColors.textDark,
      ),
    );
  }
}
