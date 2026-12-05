import 'living_labels.dart';
import 'update_living_request.dart' show formatApiDate;

/// Un arrosage (`GET /api/living/{id}/waterings`).
class Watering {
  final int id;
  final DateTime wateredOn;

  const Watering({required this.id, required this.wateredOn});

  factory Watering.fromJson(Map<String, dynamic> json) => Watering(
    id: (json['id'] as num).toInt(),
    wateredOn:
        _date(json, 'wateredOn') ?? DateTime.fromMillisecondsSinceEpoch(0),
  );
}

/// Suivi d'arrosage d'une plante.
class WateringHistory {
  /// Du plus récent au plus ancien.
  final List<Watering> entries;
  final int? frequencyDays;
  final DateTime? lastWateredOn;

  /// Prochain arrosage (null si pas de fréquence).
  final DateTime? nextDueOn;

  const WateringHistory({
    required this.entries,
    this.frequencyDays,
    this.lastWateredOn,
    this.nextDueOn,
  });

  static const empty = WateringHistory(entries: []);

  factory WateringHistory.fromJson(Map<String, dynamic> json) =>
      WateringHistory(
        entries: [
          for (final e in (json['entries'] as List? ?? const []))
            Watering.fromJson(e as Map<String, dynamic>),
        ],
        frequencyDays: (json['frequencyDays'] as num?)?.toInt(),
        lastWateredOn: _date(json, 'lastWateredOn'),
        nextDueOn: _date(json, 'nextDueOn'),
      );
}

/// Corps du `POST /api/living/{id}/waterings`.
Map<String, dynamic> wateringRequest(DateTime wateredOn) => {
  'wateredOn': formatApiDate(wateredOn),
};

DateTime? _date(Map<String, dynamic> json, String key) {
  final raw = readString(json, key);
  return raw == null ? null : DateTime.tryParse(raw);
}
