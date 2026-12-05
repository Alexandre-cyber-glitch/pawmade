import 'package:flutter/material.dart';

import '../../../../core/theme/paw_colors.dart';
import '../../models/health_event.dart' show dueLabel, dueStatusOf, DueStatus;
import '../../models/watering.dart';
import '../../service/living_api.dart';

/// Rubrique "Watering" sous la carte d'une plante : prochain arrosage,
/// fréquence, et un bouton "Watered" (un tap). Un tap sur la rubrique
/// ouvre l'historique ([onTap]).
///
/// Même fonctionnement que les autres rubriques : cache partagé par
/// l'écran, rechargement au changement de plante ou de [refreshToken].
class WateringSection extends StatefulWidget {
  final int livingId;
  final LivingApi api;
  final VoidCallback onTap;
  final VoidCallback onWater;
  final int refreshToken;
  final Map<int, WateringHistory>? cache;

  /// Fréquence de la fiche, affichée tant que l'historique n'est pas chargé.
  final int? frequencyDays;

  const WateringSection({
    super.key,
    required this.livingId,
    required this.api,
    required this.onTap,
    required this.onWater,
    this.frequencyDays,
    this.refreshToken = 0,
    this.cache,
  });

  @override
  State<WateringSection> createState() => _WateringSectionState();
}

class _WateringSectionState extends State<WateringSection> {
  WateringHistory? _history;

  @override
  void initState() {
    super.initState();
    _history = widget.cache?[widget.livingId];
    _load();
  }

  @override
  void didUpdateWidget(WateringSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.livingId != widget.livingId) {
      _history = widget.cache?[widget.livingId];
    }
    if (oldWidget.livingId != widget.livingId ||
        oldWidget.refreshToken != widget.refreshToken) {
      _load();
    }
  }

  Future<void> _load() async {
    final livingId = widget.livingId;
    try {
      final history = await widget.api.findWaterings(livingId);
      widget.cache?[livingId] = history;
      if (mounted && livingId == widget.livingId) {
        setState(() => _history = history);
      }
    } catch (_) {
      // Hors ligne sans mémoire : on garde ce qu'on avait.
    }
  }

  @override
  Widget build(BuildContext context) {
    final history = _history;
    final frequency = history?.frequencyDays ?? widget.frequencyDays;
    final next = history?.nextDueOn;

    final String subtitle;
    var color = Colors.grey.shade600;
    if (frequency == null) {
      subtitle = 'Set a watering frequency in Edit';
    } else if (next == null) {
      subtitle = 'Every $frequency days';
    } else {
      final status = dueStatusOf(next);
      color = switch (status) {
        DueStatus.overdue => PawColors.error,
        DueStatus.soon => PawColors.caramel,
        DueStatus.later => const Color(0xFF5E9E6E),
      };
      final when = history!.lastWateredOn == null
          ? 'Not tracked yet'
          : dueLabel(next);
      subtitle = '$when · every $frequency days';
    }

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        key: const ValueKey('watering_section'),
        borderRadius: BorderRadius.circular(20),
        onTap: widget.onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: const BoxDecoration(
                  color: Color(0x244A8FE2),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.water_drop_outlined,
                  color: PawColors.male,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Watering',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: PawColors.textDark,
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: color == Colors.grey.shade600
                            ? FontWeight.w400
                            : FontWeight.w600,
                        color: color,
                      ),
                    ),
                  ],
                ),
              ),
              if (frequency != null)
                FilledButton.tonalIcon(
                  key: const ValueKey('water_now_button'),
                  onPressed: widget.onWater,
                  icon: const Icon(Icons.water_drop, size: 16),
                  label: const Text('Watered'),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0x244A8FE2),
                    foregroundColor: PawColors.male,
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              const Icon(Icons.chevron_right, color: PawColors.textDark),
            ],
          ),
        ),
      ),
    );
  }
}
