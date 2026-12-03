import 'living_labels.dart';
import 'update_living_request.dart' show formatApiDate;

/// Une pesée (`GET /api/living/{id}/weights`).
class WeightEntry {
  final int id;
  final double weight;
  final DateTime measuredOn;
  final String? note;

  const WeightEntry({
    required this.id,
    required this.weight,
    required this.measuredOn,
    this.note,
  });

  factory WeightEntry.fromJson(Map<String, dynamic> json) => WeightEntry(
    id: (json['id'] as num).toInt(),
    weight: (json['weight'] as num).toDouble(),
    measuredOn:
        DateTime.tryParse(readString(json, 'measuredOn') ?? '') ??
        DateTime.fromMillisecondsSinceEpoch(0),
    note: readString(json, 'note'),
  );
}

/// Corps du `POST /api/living/{id}/weights`.
class CreateWeightEntryRequest {
  final double weight;
  final DateTime measuredOn;
  final String? note;

  const CreateWeightEntryRequest({
    required this.weight,
    required this.measuredOn,
    this.note,
  });

  Map<String, dynamic> toJson() => {
    'weight': weight,
    'measuredOn': formatApiDate(measuredOn),
    'note': note,
  };
}

/// Filtre de période du graphique.
enum WeightPeriod {
  threeMonths('3M', 3),
  sixMonths('6M', 6),
  year('1Y', 12),
  all('All', null);

  final String label;

  /// `null` = tout l'historique.
  final int? months;

  const WeightPeriod(this.label, this.months);
}

/// Pesées de la période (la liste doit être triée, ancienne -> récente).
List<WeightEntry> entriesInPeriod(
  List<WeightEntry> entries,
  WeightPeriod period, {
  DateTime? now,
}) {
  final months = period.months;
  if (months == null) return entries;
  final today = now ?? DateTime.now();
  final from = DateTime(today.year, today.month - months, today.day);
  return [
    for (final e in entries)
      if (!e.measuredOn.isBefore(from)) e,
  ];
}

/// Écart entre les deux dernières pesées (null s'il y en a moins de 2).
/// Arrondi au centième pour éviter les 0.30000000000000004.
double? weightChange(List<WeightEntry> entries) {
  if (entries.length < 2) return null;
  final diff = entries.last.weight - entries[entries.length - 2].weight;
  return (diff * 100).roundToDouble() / 100;
}
