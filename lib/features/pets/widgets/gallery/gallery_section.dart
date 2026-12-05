import 'package:flutter/material.dart';

import '../../../../core/theme/paw_colors.dart';
import '../../../../core/widgets/safe_network_image.dart';
import '../../models/gallery_photo.dart';
import '../../service/living_api.dart';

/// Rubrique "Photos" sous la carte : nombre de photos + les 4 dernières.
/// Un tap ouvre la galerie ([onTap]).
///
/// Même fonctionnement que les rubriques poids et santé : cache partagé
/// par l'écran, rechargement au changement d'animal ou de [refreshToken].
class GallerySection extends StatefulWidget {
  final int livingId;
  final LivingApi api;
  final VoidCallback onTap;
  final int refreshToken;
  final Map<int, List<GalleryPhoto>>? cache;

  const GallerySection({
    super.key,
    required this.livingId,
    required this.api,
    required this.onTap,
    this.refreshToken = 0,
    this.cache,
  });

  @override
  State<GallerySection> createState() => _GallerySectionState();
}

class _GallerySectionState extends State<GallerySection> {
  List<GalleryPhoto>? _photos;

  static const _previewCount = 4;

  @override
  void initState() {
    super.initState();
    _photos = widget.cache?[widget.livingId];
    _load();
  }

  @override
  void didUpdateWidget(GallerySection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.livingId != widget.livingId) {
      _photos = widget.cache?[widget.livingId];
    }
    if (oldWidget.livingId != widget.livingId ||
        oldWidget.refreshToken != widget.refreshToken) {
      _load();
    }
  }

  Future<void> _load() async {
    final livingId = widget.livingId;
    try {
      final photos = await widget.api.findGallery(livingId);
      widget.cache?[livingId] = photos;
      if (mounted && livingId == widget.livingId) {
        setState(() => _photos = photos);
      }
    } catch (_) {
      // Hors ligne sans mémoire : on garde ce qu'on avait.
    }
  }

  @override
  Widget build(BuildContext context) {
    final photos = _photos ?? const <GalleryPhoto>[];
    final count = photos.length;
    final subtitle = switch (count) {
      0 => 'No photos yet · tap to add',
      1 => '1 photo',
      _ => '$count photos',
    };

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        key: const ValueKey('gallery_section'),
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
                      color: PawColors.caramel.withValues(alpha: 0.14),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.photo_library_outlined,
                      color: PawColors.caramel,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Photos',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: PawColors.textDark,
                          ),
                        ),
                        Text(
                          subtitle,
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
              if (count > 0) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    for (final (i, photo)
                        in photos.take(_previewCount).indexed) ...[
                      if (i > 0) const SizedBox(width: 6),
                      Expanded(
                        child: AspectRatio(
                          aspectRatio: 1,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                SafeNetworkImage(
                                  urls: [photo.url],
                                  fallback: const ColoredBox(
                                    color: PawColors.sand,
                                  ),
                                ),
                                // "+12" sur la dernière vignette.
                                if (i == _previewCount - 1 &&
                                    count > _previewCount)
                                  ColoredBox(
                                    color: Colors.black.withValues(alpha: 0.45),
                                    child: Center(
                                      child: Text(
                                        '+${count - _previewCount + 1}',
                                        style: const TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w800,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                    // Garde des vignettes de taille constante.
                    for (var i = count; i < _previewCount; i++) ...[
                      const SizedBox(width: 6),
                      const Expanded(child: SizedBox()),
                    ],
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
