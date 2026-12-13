import 'package:flutter/material.dart';

import '../../../../core/theme/paw_colors.dart';
import '../../models/app_alert.dart';

/// Cloche de l'en-tête, à côté de "All photos".
///
/// La pastille compte toutes les alertes, et prend la couleur de la plus
/// urgente : rouge en retard, caramel aujourd'hui, caramel clair cette
/// semaine, vert plus tard. Seulement des souvenirs du jour : pastille
/// violette. Aucune alerte : pas de pastille.
class AlertBell extends StatelessWidget {
  final AlertsSummary? summary;
  final VoidCallback onPressed;

  const AlertBell({super.key, required this.summary, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final count = summary?.total ?? 0;
    final status = summary?.mostUrgent;
    final urgent = status == AlertStatus.overdue || status == AlertStatus.today;

    return IconButton(
      tooltip: 'Alerts',
      onPressed: onPressed,
      icon: Badge(
        key: const ValueKey('alert_badge'),
        isLabelVisible: count > 0,
        label: Text('$count'),
        backgroundColor:
            status?.color ??
            ((summary?.memoryAlerts.isNotEmpty ?? false)
                ? memoryColor
                : PawColors.caramel),
        child: Icon(
          urgent
              ? Icons.notifications_active_outlined
              : Icons.notifications_none_outlined,
          color: PawColors.textDark,
        ),
      ),
    );
  }
}
