import 'package:flutter/material.dart';

import '../../../../core/theme/paw_colors.dart';
import '../../models/app_alert.dart';

/// Cloche de l'en-tête, à côté de "All photos".
/// Pastille rouge : alertes en retard + du jour. Sinon pastille caramel :
/// alertes de la semaine. Rien à signaler : pas de pastille.
class AlertBell extends StatelessWidget {
  final AlertsSummary? summary;
  final VoidCallback onPressed;

  const AlertBell({super.key, required this.summary, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final s = summary;
    final urgent = s?.urgent ?? 0;
    final soon = s?.soon ?? 0;
    final count = urgent > 0 ? urgent : soon;

    return IconButton(
      tooltip: 'Alerts',
      onPressed: onPressed,
      icon: Badge(
        key: const ValueKey('alert_badge'),
        isLabelVisible: count > 0,
        label: Text('$count'),
        backgroundColor: urgent > 0 ? PawColors.error : PawColors.caramel,
        child: Icon(
          urgent > 0
              ? Icons.notifications_active_outlined
              : Icons.notifications_none_outlined,
          color: PawColors.textDark,
        ),
      ),
    );
  }
}
