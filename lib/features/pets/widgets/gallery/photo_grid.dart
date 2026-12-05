import 'package:flutter/material.dart';

import '../../../../core/theme/paw_colors.dart';
import '../../../../core/widgets/safe_network_image.dart';
import '../../models/gallery_photo.dart';

/// Grille de photos rangée par mois ("December 2026"), en slivers pour
/// rester fluide même avec beaucoup de photos (seules les cases visibles
/// sont construites).
///
/// [onTap] reçoit l'index de la photo dans [photos].
/// [showLivingName] : petit nom de l'animal sur chaque photo ("All photos").
List<Widget> photoGridSlivers({
  required List<GalleryPhoto> photos,
  required ValueChanged<int> onTap,
  bool showLivingName = false,
}) {
  final slivers = <Widget>[];
  var offset = 0; // index de la 1re photo du mois dans [photos]
  for (final month in groupByMonth(photos)) {
    final start = offset;
    slivers
      ..add(
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 18, 4, 10),
            child: Row(
              children: [
                Text(
                  month.label,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: PawColors.textDark,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${month.photos.length}',
                  style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
                ),
              ],
            ),
          ),
        ),
      )
      ..add(
        SliverGrid.builder(
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            mainAxisSpacing: 4,
            crossAxisSpacing: 4,
          ),
          itemCount: month.photos.length,
          itemBuilder: (context, i) => PhotoTile(
            key: ValueKey('photo_${month.photos[i].id}'),
            photo: month.photos[i],
            showLivingName: showLivingName,
            onTap: () => onTap(start + i),
          ),
        ),
      );
    offset += month.photos.length;
  }
  return slivers;
}

/// Une case carrée de la grille.
class PhotoTile extends StatelessWidget {
  final GalleryPhoto photo;
  final VoidCallback onTap;
  final bool showLivingName;

  const PhotoTile({
    super.key,
    required this.photo,
    required this.onTap,
    this.showLivingName = false,
  });

  @override
  Widget build(BuildContext context) {
    final name = photo.livingName;
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Material(
        color: PawColors.sand,
        child: InkWell(
          onTap: onTap,
          child: Stack(
            fit: StackFit.expand,
            children: [
              SafeNetworkImage(
                urls: [photo.url],
                fallback: const ColoredBox(
                  color: PawColors.sand,
                  child: Icon(Icons.photo_outlined, color: PawColors.caramel),
                ),
              ),
              if (showLivingName && name != null)
                Positioned(
                  left: 5,
                  bottom: 5,
                  right: 5,
                  child: Align(
                    alignment: Alignment.bottomLeft,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
