import 'package:flutter/material.dart';

import '../../../core/api_exception.dart';
import '../../../core/theme/paw_colors.dart';
import '../../../core/widgets/safe_network_image.dart';
import '../models/app_alert.dart';
import '../models/health_event.dart' show dueLabel;
import '../service/living_api.dart';
import '../widgets/common/paw_widgets.dart';
import '../widgets/health/health_event_sheet.dart';
import '../widgets/watering/water_now.dart';
import 'memories_screen.dart';

/// Ouvre l'écran des alertes. [onChanged] : une alerte a été traitée
/// (soin refait, plante arrosée) : cloche et rubriques à rafraîchir.
Future<void> openAlertsScreen(
  BuildContext context, {
  required LivingApi api,
  VoidCallback? onChanged,
}) {
  return Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => AlertsScreen(api: api, onChanged: onChanged),
    ),
  );
}

/// Toutes les alertes des 30 prochains jours, en sections
/// Overdue / Today / This week / Later, avec une action rapide par ligne.
class AlertsScreen extends StatefulWidget {
  final LivingApi api;
  final VoidCallback? onChanged;

  /// Horizon en jours.
  static const days = LivingApi.alertsHorizonDays;

  const AlertsScreen({super.key, required this.api, this.onChanged});

  @override
  State<AlertsScreen> createState() => _AlertsScreenState();
}

class _AlertsScreenState extends State<AlertsScreen> {
  late Future<AlertsSummary> _future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _future = widget.api.findAlerts(days: AlertsScreen.days);
    _future.ignore();
  }

  Future<void> _refresh() async {
    setState(_load);
    try {
      await _future;
    } catch (_) {}
  }

  void _changed() {
    widget.onChanged?.call();
    if (mounted) _refresh();
  }

  Future<void> _act(AppAlert alert) async {
    switch (alert.action) {
      case AlertAction.water:
        await waterNow(
          context,
          api: widget.api,
          livingId: alert.livingId,
          name: alert.livingName,
          onChanged: _changed,
        );
      case AlertAction.renewCare:
        // Bloc de soin prérempli (même type, même nom, date du jour) :
        // il suffit de valider, ou d'ajuster le produit / la note.
        final saved = await showHealthEventSheet(
          context,
          api: widget.api,
          livingId: alert.livingId,
          renew: alert.upcomingCare,
        );
        if (saved == null || !mounted) return;
        _changed();
        showPawSnackBar(context, '${saved.title} saved');
      case AlertAction.openMemories:
        await openMemoriesScreen(
          context,
          api: widget.api,
          date: alert.dueOn,
          onChanged: widget.onChanged,
        );
      case AlertAction.none:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PawColors.cream,
      appBar: AppBar(
        backgroundColor: PawColors.cream,
        surfaceTintColor: Colors.transparent,
        foregroundColor: PawColors.textDark,
        title: const Text(
          'Alerts',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: OfflineBanner(
              offline: widget.api.offline,
              onRetry: _refresh,
            ),
          ),
          Expanded(
            child: FutureBuilder<AlertsSummary>(
              future: _future,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(
                    child: CircularProgressIndicator(color: PawColors.caramel),
                  );
                }
                if (snapshot.hasError) {
                  final error = snapshot.error;
                  return PawMessage(
                    icon: Icons.cloud_off_rounded,
                    title: 'Cannot load the alerts',
                    text: error is ApiException
                        ? error.message
                        : 'Check your connection.',
                    action: PawRetryButton(onPressed: () => setState(_load)),
                  );
                }
                final alerts = snapshot.data!.alerts;
                return RefreshIndicator(
                  onRefresh: _refresh,
                  color: PawColors.caramel,
                  child: alerts.isEmpty
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: const [
                            SizedBox(height: 80),
                            PawMessage(
                              icon: Icons.check_circle_outline,
                              title: 'All good!',
                              text: 'No upcoming reminders.',
                            ),
                          ],
                        )
                      : _buildList(alerts),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildList(List<AppAlert> alerts) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      children: [
        // Souvenirs d'abord : une bonne nouvelle avant les corvées.
        if (alerts.any((a) => a.isMemory)) ...[
          _sectionTitle('On this day', memoryColor),
          for (final alert in alerts.where((a) => a.isMemory))
            _AlertTile(
              key: ValueKey('alert_${alert.key}'),
              alert: alert,
              onAction: () => _act(alert),
            ),
        ],
        for (final status in AlertStatus.values) ...[
          if (alerts.any((a) => !a.isMemory && a.status == status)) ...[
            _sectionTitle(status.section, status.color),
            for (final alert in alerts.where(
              (a) => !a.isMemory && a.status == status,
            ))
              _AlertTile(
                key: ValueKey('alert_${alert.key}'),
                alert: alert,
                onAction: () => _act(alert),
              ),
          ],
        ],
      ],
    );
  }

  Widget _sectionTitle(String title, Color color) {
    return Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 10),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Text(
            title.toUpperCase(),
            style: TextStyle(
              fontSize: 12,
              letterSpacing: 1.1,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _AlertTile extends StatelessWidget {
  final AppAlert alert;
  final VoidCallback onAction;

  const _AlertTile({super.key, required this.alert, required this.onAction});

  @override
  Widget build(BuildContext context) {
    final color = alert.color;
    final subtitle = [
      alert.livingName,
      // "Today" n'apporte rien sous "1 year ago today".
      if (!alert.isMemory) dueLabel(alert.dueOn),
      ?alert.detail,
    ].join(' · ');

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withValues(alpha: 0.45)),
        ),
        child: Row(
          children: [
            // Avatar de l'animal + petite icône du type d'alerte.
            SizedBox(
              width: 46,
              height: 46,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  ClipOval(
                    child: SizedBox.expand(
                      child: SafeNetworkImage(
                        urls: [alert.avatarUrl],
                        fallback: const ColoredBox(
                          color: PawColors.sand,
                          child: Icon(Icons.pets, color: PawColors.caramel),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    right: -4,
                    bottom: -4,
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                      child: Icon(
                        alert.type.icon,
                        size: 12,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    alert.title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: PawColors.textDark,
                    ),
                  ),
                  Text(
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, color: color),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            switch (alert.action) {
              AlertAction.water => _ActionButton(
                label: 'Watered',
                icon: Icons.water_drop,
                color: PawColors.male,
                onPressed: onAction,
              ),
              AlertAction.renewCare => _ActionButton(
                label: 'Done',
                icon: Icons.check,
                color: PawColors.caramel,
                onPressed: onAction,
              ),
              AlertAction.openMemories => _ActionButton(
                label: 'See',
                icon: Icons.photo_library_outlined,
                color: memoryColor,
                onPressed: onAction,
              ),
              AlertAction.none => Icon(alert.type.icon, color: color),
            },
          ],
        ),
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onPressed;

  const _ActionButton({
    required this.label,
    required this.icon,
    required this.color,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return FilledButton.tonalIcon(
      onPressed: onPressed,
      icon: Icon(icon, size: 16),
      label: Text(label),
      style: FilledButton.styleFrom(
        backgroundColor: color.withValues(alpha: 0.14),
        foregroundColor: color,
        visualDensity: VisualDensity.compact,
      ),
    );
  }
}
