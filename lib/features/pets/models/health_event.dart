import 'package:flutter/material.dart';

import '../../../core/theme/paw_colors.dart';
import 'living_labels.dart';
import 'update_living_request.dart' show formatApiDate;

/// Type de soin (enum `HealthCareType` côté back).
///
/// [defaultIntervalMonths] : rappel proposé par défaut dans le formulaire
/// (modifiable). Valeurs usuelles pour un chien adulte : à ajuster avec
/// le vétérinaire.
enum HealthCareType {
  vaccine('VACCINE', 'Vaccine', Icons.vaccines_outlined, Color(0xFF4A8FE2), 12),
  deworming(
    'DEWORMING',
    'Deworming',
    Icons.medication_outlined,
    Color(0xFF5E9E6E),
    3,
  ),
  fleaTick(
    'FLEA_TICK',
    'Flea & tick',
    Icons.bug_report_outlined,
    Color(0xFFB58A62),
    1,
  ),
  vetVisit(
    'VET_VISIT',
    'Vet visit',
    Icons.local_hospital_outlined,
    Color(0xFFE07A9B),
    12,
  ),
  other('OTHER', 'Other', Icons.healing_outlined, Color(0xFF8A817C), null);

  final String apiName;
  final String label;
  final IconData icon;
  final Color color;
  final int? defaultIntervalMonths;

  const HealthCareType(
    this.apiName,
    this.label,
    this.icon,
    this.color,
    this.defaultIntervalMonths,
  );

  static HealthCareType fromApi(String? value) => HealthCareType.values
      .firstWhere((t) => t.apiName == value, orElse: () => other);
}

/// Un soin fait (`history` de `GET /api/living/{id}/health`).
class HealthEvent {
  final int id;
  final HealthCareType type;
  final String? label;
  final DateTime doneOn;
  final DateTime? nextDueOn;
  final String? note;

  const HealthEvent({
    required this.id,
    required this.type,
    required this.doneOn,
    this.label,
    this.nextDueOn,
    this.note,
  });

  /// "Vaccine · Rabies" ou "Deworming".
  String get title => label == null ? type.label : '${type.label} · $label';

  factory HealthEvent.fromJson(Map<String, dynamic> json) => HealthEvent(
    id: (json['id'] as num).toInt(),
    type: HealthCareType.fromApi(readString(json, 'type')),
    label: readString(json, 'label'),
    doneOn: _date(json, 'doneOn') ?? DateTime.fromMillisecondsSinceEpoch(0),
    nextDueOn: _date(json, 'nextDueOn'),
    note: readString(json, 'note'),
  );
}

/// Un rappel actif (`upcoming`) : la prochaine date du dernier soin de ce type.
class UpcomingCare {
  final int eventId;
  final HealthCareType type;
  final String? label;
  final DateTime dueOn;

  const UpcomingCare({
    required this.eventId,
    required this.type,
    required this.dueOn,
    this.label,
  });

  String get title => label == null ? type.label : '${type.label} · $label';

  factory UpcomingCare.fromJson(Map<String, dynamic> json) => UpcomingCare(
    eventId: (json['eventId'] as num).toInt(),
    type: HealthCareType.fromApi(readString(json, 'type')),
    label: readString(json, 'label'),
    dueOn: _date(json, 'dueOn') ?? DateTime.fromMillisecondsSinceEpoch(0),
  );
}

/// Carnet de santé complet.
class HealthSummary {
  /// Du plus urgent au plus lointain.
  final List<UpcomingCare> upcoming;

  /// Du plus récent au plus ancien.
  final List<HealthEvent> history;

  const HealthSummary({required this.upcoming, required this.history});

  static const empty = HealthSummary(upcoming: [], history: []);

  factory HealthSummary.fromJson(Map<String, dynamic> json) => HealthSummary(
    upcoming: [
      for (final e in (json['upcoming'] as List? ?? const []))
        UpcomingCare.fromJson(e as Map<String, dynamic>),
    ],
    history: [
      for (final e in (json['history'] as List? ?? const []))
        HealthEvent.fromJson(e as Map<String, dynamic>),
    ],
  );
}

/// Corps du POST / PUT d'un soin.
class SaveHealthEventRequest {
  final HealthCareType type;
  final String? label;
  final DateTime doneOn;
  final DateTime? nextDueOn;
  final String? note;

  const SaveHealthEventRequest({
    required this.type,
    required this.doneOn,
    this.label,
    this.nextDueOn,
    this.note,
  });

  Map<String, dynamic> toJson() => {
    'type': type.apiName,
    'label': label,
    'doneOn': formatApiDate(doneOn),
    'nextDueOn': formatApiDate(nextDueOn),
    'note': note,
  };
}

DateTime? _date(Map<String, dynamic> json, String key) {
  final raw = readString(json, key);
  return raw == null ? null : DateTime.tryParse(raw);
}

// =====================================================================
// Calculs des rappels.
// =====================================================================

/// Ajoute [months] mois en restant sur une vraie date :
/// 31 janvier + 1 mois = 28 (ou 29) février, pas 3 mars.
DateTime addMonths(DateTime date, int months) {
  final firstOfTarget = DateTime(date.year, date.month + months);
  final lastDay = DateTime(firstOfTarget.year, firstOfTarget.month + 1, 0).day;
  return DateTime(
    firstOfTarget.year,
    firstOfTarget.month,
    date.day > lastDay ? lastDay : date.day,
  );
}

/// Jours entre aujourd'hui et [dueOn] (négatif = en retard).
int daysUntil(DateTime dueOn, {DateTime? now}) {
  final n = now ?? DateTime.now();
  // En UTC : un jour fait toujours 24 h (pas de changement d'heure).
  final today = DateTime.utc(n.year, n.month, n.day);
  final due = DateTime.utc(dueOn.year, dueOn.month, dueOn.day);
  return due.difference(today).inDays;
}

/// Urgence d'un rappel, pour la couleur.
enum DueStatus { overdue, soon, later }

/// "Bientôt" = dans les 14 jours.
DueStatus dueStatusOf(DateTime dueOn, {DateTime? now}) {
  final days = daysUntil(dueOn, now: now);
  if (days < 0) return DueStatus.overdue;
  if (days <= 14) return DueStatus.soon;
  return DueStatus.later;
}

Color dueStatusColor(DueStatus status) => switch (status) {
  DueStatus.overdue => PawColors.error,
  DueStatus.soon => PawColors.caramel,
  DueStatus.later => const Color(0xFF5E9E6E),
};

/// "Overdue by 3 days", "Today", "Tomorrow", "In 12 days", "In 3 months".
String dueLabel(DateTime dueOn, {DateTime? now}) {
  final days = daysUntil(dueOn, now: now);
  if (days < -1) return 'Overdue by ${-days} days';
  if (days == -1) return 'Overdue by 1 day';
  if (days == 0) return 'Today';
  if (days == 1) return 'Tomorrow';
  if (days < 60) return 'In $days days';
  final months = (days / 30.4).round();
  return 'In $months months';
}
