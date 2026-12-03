import 'package:flutter/material.dart';

import '../../../../core/theme/paw_colors.dart';
import '../../models/health_event.dart';
import '../../service/living_api.dart';

/// Rubrique "Health" sous la carte d'un chien : le rappel le plus urgent
/// (rouge s'il est en retard). Un tap ouvre le carnet de santé ([onTap]).
///
/// Même fonctionnement que la rubrique poids : cache partagé par l'écran,
/// rechargement quand on change d'animal ou que [refreshToken] change.
class HealthSection extends StatefulWidget {
  final int livingId;
  final LivingApi api;
  final VoidCallback onTap;
  final int refreshToken;
  final Map<int, HealthSummary>? cache;

  const HealthSection({
    super.key,
    required this.livingId,
    required this.api,
    required this.onTap,
    this.refreshToken = 0,
    this.cache,
  });

  @override
  State<HealthSection> createState() => _HealthSectionState();
}

class _HealthSectionState extends State<HealthSection> {
  HealthSummary? _summary;

  @override
  void initState() {
    super.initState();
    _summary = widget.cache?[widget.livingId];
    _load();
  }

  @override
  void didUpdateWidget(HealthSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.livingId != widget.livingId) {
      _summary = widget.cache?[widget.livingId];
    }
    if (oldWidget.livingId != widget.livingId ||
        oldWidget.refreshToken != widget.refreshToken) {
      _load();
    }
  }

  Future<void> _load() async {
    final livingId = widget.livingId;
    try {
      final summary = await widget.api.findHealth(livingId);
      widget.cache?[livingId] = summary;
      if (mounted && livingId == widget.livingId) {
        setState(() => _summary = summary);
      }
    } catch (_) {
      // Hors ligne : on garde ce qu'on avait (cache), sinon rien.
    }
  }

  @override
  Widget build(BuildContext context) {
    final summary = _summary;
    final next = (summary == null || summary.upcoming.isEmpty)
        ? null
        : summary.upcoming.first;
    final statusColor = next == null
        ? PawColors.caramel
        : dueStatusColor(dueStatusOf(next.dueOn));

    final String subtitle;
    if (next != null) {
      subtitle = '${next.title} · ${dueLabel(next.dueOn)}';
    } else if (summary != null && summary.history.isNotEmpty) {
      subtitle = 'Up to date · no reminder planned';
    } else {
      subtitle = 'No care recorded · tap to add';
    }

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        key: const ValueKey('health_section'),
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
                  color: statusColor.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  next?.type.icon ?? Icons.health_and_safety_outlined,
                  color: statusColor,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Health',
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
                        fontWeight: next == null
                            ? FontWeight.w400
                            : FontWeight.w600,
                        color: next == null
                            ? Colors.grey.shade600
                            : statusColor,
                      ),
                    ),
                  ],
                ),
              ),
              // Pastille "en retard" bien visible.
              if (next != null && dueStatusOf(next.dueOn) == DueStatus.overdue)
                const Padding(
                  padding: EdgeInsets.only(right: 4),
                  child: Icon(
                    Icons.error_outline,
                    color: PawColors.error,
                    size: 20,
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
