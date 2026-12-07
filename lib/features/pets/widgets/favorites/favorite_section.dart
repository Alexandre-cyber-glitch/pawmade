import 'package:flutter/material.dart';

import '../../../../core/theme/paw_colors.dart';
import '../../models/favorite.dart';
import '../../screens/favorites_screen.dart' show relativeDay;
import '../../service/living_api.dart';

/// Rubrique "Favorites" sous la carte : nombre d'entrées, dernière entrée
/// et les préférées actuelles en pastilles. Un tap ouvre le journal.
///
/// Même fonctionnement que les autres rubriques : cache partagé par
/// l'écran, rechargement au changement d'animal ou de [refreshToken].
class FavoriteSection extends StatefulWidget {
  final int livingId;
  final LivingApi api;
  final VoidCallback onTap;
  final int refreshToken;
  final Map<int, FavoriteJournal>? cache;

  /// Pastilles affichées au plus.
  static const maxChips = 3;

  const FavoriteSection({
    super.key,
    required this.livingId,
    required this.api,
    required this.onTap,
    this.refreshToken = 0,
    this.cache,
  });

  @override
  State<FavoriteSection> createState() => _FavoriteSectionState();
}

class _FavoriteSectionState extends State<FavoriteSection> {
  FavoriteJournal? _journal;

  @override
  void initState() {
    super.initState();
    _journal = widget.cache?[widget.livingId];
    _load();
  }

  @override
  void didUpdateWidget(FavoriteSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.livingId != widget.livingId) {
      _journal = widget.cache?[widget.livingId];
    }
    if (oldWidget.livingId != widget.livingId ||
        oldWidget.refreshToken != widget.refreshToken) {
      _load();
    }
  }

  Future<void> _load() async {
    final livingId = widget.livingId;
    try {
      final journal = await widget.api.findFavorites(livingId);
      widget.cache?[livingId] = journal;
      if (mounted && livingId == widget.livingId) {
        setState(() => _journal = journal);
      }
    } catch (_) {
      // Hors ligne sans mémoire : on garde ce qu'on avait.
    }
  }

  @override
  Widget build(BuildContext context) {
    final journal = _journal;
    final count = journal?.entries.length ?? 0;
    final subtitle = journal == null || journal.isEmpty
        ? 'No entries yet · tap to start'
        : '${count == 1 ? '1 entry' : '$count entries'} · last '
              '${relativeDay(journal.entries.first.notedOn)}';
    final chips =
        journal?.current.take(FavoriteSection.maxChips).toList() ??
        const <FavoriteReign>[];

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        key: const ValueKey('favorite_section'),
        borderRadius: BorderRadius.circular(20),
        onTap: widget.onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: FavoriteSentiment.loves.color.withValues(
                        alpha: 0.12,
                      ),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.favorite_border,
                      color: FavoriteSentiment.loves.color,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Favorites',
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
                            color: Colors.grey.shade600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right, color: PawColors.textDark),
                ],
              ),
              if (chips.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 10, right: 4),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final r in chips)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: r.category.color.withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                r.category.icon,
                                size: 15,
                                color: r.category.color,
                              ),
                              const SizedBox(width: 4),
                              ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 140,
                                ),
                                child: Text(
                                  r.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: PawColors.textDark,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
