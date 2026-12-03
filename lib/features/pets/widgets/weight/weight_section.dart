import 'package:flutter/material.dart';

import '../../../../core/theme/paw_colors.dart';
import '../../models/living_labels.dart';
import '../../models/weight_entry.dart';
import '../../service/living_api.dart';
import 'weight_chart.dart';

/// Rubrique "Weight" sous la carte d'un chien :
/// dernier poids, écart avec la pesée d'avant et mini-courbe.
/// Un tap ouvre l'écran complet ([onTap]).
///
/// Recharge l'historique quand on change d'animal ou quand
/// [refreshToken] change (après un ajout / une suppression).
class WeightSection extends StatefulWidget {
  final int livingId;
  final LivingApi api;
  final VoidCallback onTap;

  /// Poids de la fiche, affiché tant qu'il n'y a aucune pesée.
  final double? currentWeight;
  final int refreshToken;

  /// Historiques déjà reçus, par id de living (partagé par l'écran) :
  /// affichés tout de suite, puis rafraîchis en arrière-plan.
  final Map<int, List<WeightEntry>>? cache;

  const WeightSection({
    super.key,
    required this.livingId,
    required this.api,
    required this.onTap,
    this.currentWeight,
    this.refreshToken = 0,
    this.cache,
  });

  @override
  State<WeightSection> createState() => _WeightSectionState();
}

class _WeightSectionState extends State<WeightSection> {
  /// null = pas encore reçu, ou erreur (la rubrique reste cliquable).
  List<WeightEntry>? _entries;

  @override
  void initState() {
    super.initState();
    _entries = widget.cache?[widget.livingId];
    _load();
  }

  @override
  void didUpdateWidget(WeightSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.livingId != widget.livingId) {
      _entries = widget.cache?[widget.livingId];
    }
    if (oldWidget.livingId != widget.livingId ||
        oldWidget.refreshToken != widget.refreshToken) {
      _load();
    }
  }

  Future<void> _load() async {
    final livingId = widget.livingId;
    try {
      final entries = await widget.api.findWeights(livingId);
      widget.cache?[livingId] = entries;
      // Ignore une réponse arrivée après un changement d'animal.
      if (mounted && livingId == widget.livingId) {
        setState(() => _entries = entries);
      }
    } catch (_) {
      // Hors ligne : on garde ce qu'on avait (cache), sinon rien.
    }
  }

  String get _subtitle {
    final entries = _entries;
    if (entries == null || entries.isEmpty) {
      final current = widget.currentWeight;
      return current == null
          ? 'No weigh-ins yet · tap to add'
          : '${formatKg(current)} · tap to track';
    }
    final change = weightChange(entries);
    final last = formatKg(entries.last.weight);
    return change == null ? last : '$last · ${formatKgDelta(change)}';
  }

  @override
  Widget build(BuildContext context) {
    final entries = _entries;
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        key: const ValueKey('weight_section'),
        borderRadius: BorderRadius.circular(20),
        onTap: widget.onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: PawColors.caramel.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.monitor_weight_outlined,
                  color: PawColors.caramel,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Weight',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: PawColors.textDark,
                      ),
                    ),
                    Text(
                      _subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
              if (entries != null && entries.length > 1)
                SizedBox(
                  width: 96,
                  child: WeightChart(
                    entries: entries,
                    height: 40,
                    compact: true,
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
