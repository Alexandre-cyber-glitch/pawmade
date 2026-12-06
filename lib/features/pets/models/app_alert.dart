import 'package:flutter/material.dart';

import '../../../core/theme/paw_colors.dart';
import 'health_event.dart';
import 'living_labels.dart';

/// D'où vient l'alerte (`AlertType` côté back).
enum AlertType {
  health('HEALTH', Icons.health_and_safety_outlined),
  watering('WATERING', Icons.water_drop_outlined),
  birthday('BIRTHDAY', Icons.cake_outlined);

  final String apiName;
  final IconData icon;

  const AlertType(this.apiName, this.icon);

  static AlertType? fromApi(String? value) {
    for (final t in values) {
      if (t.apiName == value) return t;
    }
    return null;
  }
}

/// Urgence (`AlertStatus` côté back).
enum AlertStatus {
  overdue('OVERDUE', 'Overdue', PawColors.error),
  today('TODAY', 'Today', PawColors.caramel),
  soon('SOON', 'This week', Color(0xFFD9A05B)),
  later('LATER', 'Later', Color(0xFF5E9E6E));

  final String apiName;

  /// Titre de section dans l'écran Alerts.
  final String section;
  final Color color;

  const AlertStatus(this.apiName, this.section, this.color);

  static AlertStatus fromApi(String? value) =>
      values.firstWhere((s) => s.apiName == value, orElse: () => later);
}

/// Action rapide (`AlertAction` côté back).
enum AlertAction {
  renewCare('RENEW_CARE'),
  water('WATER'),
  none('NONE');

  final String apiName;

  const AlertAction(this.apiName);

  static AlertAction fromApi(String? value) =>
      values.firstWhere((a) => a.apiName == value, orElse: () => none);
}

/// Une alerte calculée par le back (`GET /api/alerts`).
class AppAlert {
  final String key;
  final AlertType type;
  final AlertStatus status;
  final DateTime dueOn;
  final int livingId;
  final String livingName;
  final String? avatarUrl;
  final String title;
  final String? detail;
  final AlertAction action;

  // Pour "Done" sur un soin : préremplir le bloc de soin.
  final int? healthEventId;
  final HealthCareType? careType;
  final String? careLabel;

  const AppAlert({
    required this.key,
    required this.type,
    required this.status,
    required this.dueOn,
    required this.livingId,
    required this.livingName,
    required this.title,
    this.avatarUrl,
    this.detail,
    this.action = AlertAction.none,
    this.healthEventId,
    this.careType,
    this.careLabel,
  });

  /// Le rappel de santé correspondant (pour rouvrir le bloc prérempli).
  UpcomingCare? get upcomingCare {
    final eventId = healthEventId;
    final type = careType;
    if (eventId == null || type == null) return null;
    return UpcomingCare(
      eventId: eventId,
      type: type,
      label: careLabel,
      dueOn: dueOn,
    );
  }

  /// Renvoie null si le type est inconnu (back plus récent que l'appli) :
  /// l'alerte est alors ignorée au lieu de faire planter l'écran.
  static AppAlert? tryFromJson(Map<String, dynamic> json) {
    final type = AlertType.fromApi(readString(json, 'type'));
    final due = DateTime.tryParse(readString(json, 'dueOn') ?? '');
    if (type == null || due == null) return null;
    final careType = readString(json, 'careType');
    return AppAlert(
      key: readString(json, 'key') ?? '',
      type: type,
      status: AlertStatus.fromApi(readString(json, 'status')),
      dueOn: due,
      livingId: (json['livingId'] as num).toInt(),
      livingName: readString(json, 'livingName') ?? '',
      avatarUrl: readString(json, 'avatarUrl'),
      title: readString(json, 'title') ?? '',
      detail: readString(json, 'detail'),
      action: AlertAction.fromApi(readString(json, 'action')),
      healthEventId: (json['healthEventId'] as num?)?.toInt(),
      careType: careType == null ? null : HealthCareType.fromApi(careType),
      careLabel: readString(json, 'careLabel'),
    );
  }
}

/// Toutes les alertes + compteurs de la cloche.
class AlertsSummary {
  final List<AppAlert> alerts;
  final int overdue;
  final int today;
  final int soon;

  const AlertsSummary({
    required this.alerts,
    this.overdue = 0,
    this.today = 0,
    this.soon = 0,
  });

  static const empty = AlertsSummary(alerts: []);

  /// Pastille rouge de la cloche : en retard + aujourd'hui.
  int get urgent => overdue + today;

  /// Nombre total d'alertes (pastille de la cloche).
  int get total => alerts.length;

  /// Urgence de l'alerte la plus urgente (couleur de la pastille),
  /// null s'il n'y en a aucune.
  AlertStatus? get mostUrgent => _mostUrgent(alerts);

  /// Urgence la plus forte de chaque animal (couleur du point sur son cercle).
  Map<int, AlertStatus> get statusByLiving {
    final result = <int, AlertStatus>{};
    for (final a in alerts) {
      final current = result[a.livingId];
      if (current == null || a.status.index < current.index) {
        result[a.livingId] = a.status;
      }
    }
    return result;
  }

  /// Les statuts sont déclarés du plus urgent au moins urgent :
  /// le plus petit index gagne.
  static AlertStatus? _mostUrgent(List<AppAlert> alerts) {
    AlertStatus? best;
    for (final a in alerts) {
      if (best == null || a.status.index < best.index) best = a.status;
    }
    return best;
  }

  factory AlertsSummary.fromJson(Map<String, dynamic> json) => AlertsSummary(
    alerts: [
      for (final a in (json['alerts'] as List? ?? const []))
        ?AppAlert.tryFromJson(a as Map<String, dynamic>),
    ],
    overdue: (json['overdue'] as num?)?.toInt() ?? 0,
    today: (json['today'] as num?)?.toInt() ?? 0,
    soon: (json['soon'] as num?)?.toInt() ?? 0,
  );
}
