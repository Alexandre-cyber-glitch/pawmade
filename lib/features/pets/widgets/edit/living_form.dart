import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/paw_colors.dart';
import '../../models/create_living_request.dart';
import '../../models/living_detail.dart';
import '../../models/living_labels.dart';
import '../../models/living_options.dart';
import '../../models/update_living_request.dart';
import 'edit_form_fields.dart';

/// Valeurs du formulaire d'un living, partagées par
/// le bloc "Add Pet" (création) et le bloc "Edit" (modification).
class LivingFormData {
  final name = TextEditingController();
  final weight = TextEditingController();
  final species = TextEditingController();
  final watering = TextEditingController();

  DateTime? birthDate;
  DateTime? acquisitionDate;
  String? sex;
  String? breed;

  /// Formulaire vide (création).
  LivingFormData();

  /// Formulaire prérempli avec un living existant (édition).
  LivingFormData.fromDetail(LivingDetail living) {
    name.text = living.name;
    weight.text = _formatWeight(living.weight);
    species.text = living.species ?? '';
    watering.text = living.wateringFrequencyDays?.toString() ?? '';
    birthDate = living.birthDate;
    acquisitionDate = living.acquisitionDate;
    sex = living.sex;
    breed = living.breed;
  }

  void dispose() {
    for (final c in [name, weight, species, watering]) {
      c.dispose();
    }
  }

  static String _formatWeight(double? w) {
    if (w == null) return '';
    return w == w.roundToDouble() ? w.toStringAsFixed(0) : w.toString();
  }

  String get _name => name.text.trim();
  double? get _weight =>
      double.tryParse(weight.text.trim().replaceAll(',', '.'));
  int? get _watering => int.tryParse(watering.text.trim());

  UpdateLivingRequest toUpdateRequest({required bool isPlant}) => isPlant
      ? UpdatePlantRequest(
          name: _name,
          acquisitionDate: acquisitionDate,
          species: blankToNull(species.text),
          wateringFrequencyDays: _watering,
        )
      : UpdateDogRequest(
          name: _name,
          birthDate: birthDate,
          sex: sex,
          weight: _weight,
          breed: breed,
        );

  CreateLivingRequest toCreateRequest({required bool isPlant}) => isPlant
      ? CreatePlantRequest(
          name: _name,
          acquisitionDate: acquisitionDate,
          species: blankToNull(species.text),
          wateringFrequencyDays: _watering,
        )
      : CreateDogRequest(
          name: _name,
          birthDate: birthDate,
          sex: sex,
          weight: _weight,
          breed: breed,
        );
}

/// Champs du formulaire : nom, puis champs chien ou champs plante.
/// [onChanged] est appelé quand une valeur hors texte change
/// (date, sexe, race) pour que le bloc parent se redessine.
class LivingFormFields extends StatelessWidget {
  final LivingFormData data;
  final bool isPlant;
  final bool enabled;
  final VoidCallback onChanged;

  const LivingFormFields({
    super.key,
    required this.data,
    required this.isPlant,
    required this.onChanged,
    this.enabled = true,
  });

  void _update(VoidCallback change) {
    change();
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PawTextField(
          controller: data.name,
          label: 'Name',
          icon: Icons.badge_outlined,
          validator: validateName,
          enabled: enabled,
        ),
        ...(isPlant ? _plantFields() : _dogFields()),
      ],
    );
  }

  List<Widget> _dogFields() {
    final breeds = {...dogBreeds, ?data.breed}.toList();
    final birthDate = data.birthDate;

    return [
      PawDateField(
        label: 'Birth date',
        value: birthDate,
        enabled: enabled,
        helper: birthDate == null ? null : ageLabelFor(birthDate),
        onChanged: (d) => _update(() => data.birthDate = d),
      ),
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: SexSelector(
          value: data.sex,
          enabled: enabled,
          onChanged: (s) => _update(() => data.sex = s),
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: DropdownButtonFormField<String>(
          initialValue: data.breed,
          isExpanded: true,
          borderRadius: BorderRadius.circular(14),
          dropdownColor: Colors.white,
          decoration: pawInputDecoration('Breed', icon: Icons.pets_outlined),
          items: [
            for (final b in breeds)
              DropdownMenuItem(value: b, child: Text(humanizeEnum(b))),
          ],
          onChanged: enabled ? (b) => _update(() => data.breed = b) : null,
        ),
      ),
      PawTextField(
        controller: data.weight,
        label: 'Weight',
        suffixText: 'kg',
        icon: Icons.monitor_weight_outlined,
        validator: validateWeight,
        enabled: enabled,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
        ],
      ),
    ];
  }

  List<Widget> _plantFields() {
    return [
      PawTextField(
        controller: data.species,
        label: 'Species',
        icon: Icons.eco_outlined,
        validator: validateSpecies,
        enabled: enabled,
      ),
      PawDateField(
        label: 'Acquisition date',
        value: data.acquisitionDate,
        enabled: enabled,
        onChanged: (d) => _update(() => data.acquisitionDate = d),
      ),
      PawTextField(
        controller: data.watering,
        label: 'Watering every',
        suffixText: 'days',
        icon: Icons.water_drop_outlined,
        validator: validateWateringDays,
        enabled: enabled,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      ),
    ];
  }
}

/// Deux grandes options côte à côte (Male / Female, Dog / Plant…).
/// Re-cliquer sur l'option choisie la désélectionne si [allowNone].
class ChoiceToggle<T> extends StatelessWidget {
  final T? value;
  final List<({T value, String label, IconData icon, Color color})> options;
  final ValueChanged<T?> onChanged;
  final bool enabled;
  final bool allowNone;
  final double height;

  const ChoiceToggle({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.enabled = true,
    this.allowNone = false,
    this.height = 48,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final (i, option) in options.indexed) ...[
          if (i > 0) const SizedBox(width: 10),
          Expanded(child: _option(option)),
        ],
      ],
    );
  }

  Widget _option(({T value, String label, IconData icon, Color color}) o) {
    final selected = value == o.value;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: enabled
          ? () => onChanged(selected && allowNone ? null : o.value)
          : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        height: height,
        decoration: BoxDecoration(
          color: selected ? o.color.withValues(alpha: 0.12) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? o.color : PawColors.border,
            width: selected ? 1.6 : 1,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(o.icon, size: 20, color: o.color),
            const SizedBox(width: 6),
            Text(
              o.label,
              style: TextStyle(
                fontSize: 15,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: PawColors.textDark,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Male / Female, aux couleurs des puces de la carte.
/// Re-cliquer sur le choix actuel le désélectionne (sexe inconnu).
class SexSelector extends StatelessWidget {
  final String? value;
  final bool enabled;
  final ValueChanged<String?> onChanged;

  const SexSelector({
    super.key,
    required this.value,
    required this.enabled,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return ChoiceToggle<String>(
      value: value,
      enabled: enabled,
      allowNone: true,
      onChanged: onChanged,
      options: [
        (
          value: sexes[0],
          label: humanizeEnum(sexes[0]),
          icon: Icons.male,
          color: PawColors.male,
        ),
        (
          value: sexes[1],
          label: humanizeEnum(sexes[1]),
          icon: Icons.female,
          color: PawColors.female,
        ),
      ],
    );
  }
}

/// Bandeau rouge avec le message d'erreur du back.
class FormErrorBanner extends StatelessWidget {
  final String message;

  const FormErrorBanner({super.key, required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: PawColors.error.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: PawColors.error.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: PawColors.error, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(color: PawColors.error, fontSize: 13.5),
            ),
          ),
        ],
      ),
    );
  }
}
