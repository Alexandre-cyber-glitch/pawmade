import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import '../cache/persistent_network_image.dart';
import '../image_url.dart';

/// Image réseau qui ne casse jamais (et reste visible hors ligne) :
/// URL nulle, vide, invalide, 404, pas une image, CORS bloqué…
/// -> on affiche [fallback] à la place.
///
/// [urls] : liste de candidates essayées dans l'ordre
/// (ex. cover puis avatar). La première URL valide est utilisée.
class SafeNetworkImage extends StatelessWidget {
  final List<String?> urls;
  final Widget fallback;
  final BoxFit fit;
  final Alignment alignment;

  const SafeNetworkImage({
    super.key,
    required this.urls,
    required this.fallback,
    this.fit = BoxFit.cover,
    this.alignment = Alignment.center,
  });

  @override
  Widget build(BuildContext context) {
    final resolved = urls.map(resolveImageUrl).whereType<String>().toList();
    if (resolved.isEmpty) return fallback;

    final pixelRatio = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1;
    return LayoutBuilder(
      builder: (context, constraints) =>
          _build(resolved, 0, decodeWidthFor(constraints.biggest, pixelRatio)),
    );
  }

  /// Largeur (en pixels) à laquelle décoder l'image pour cette zone.
  ///
  /// Sans ça, une photo de 1600 px est décodée en entier pour un cercle
  /// de 88 px : beaucoup de mémoire et de temps de décodage pour rien
  /// (source de lag sur téléphone).
  ///
  /// Avec `BoxFit.cover`, une image plus large que la zone est agrandie
  /// jusqu'à remplir la hauteur : on prévoit donc une image jusqu'à 2x
  /// plus large que haute (format de nos covers), sinon elle serait floue.
  /// `null` = taille inconnue (zone infinie) : décodage normal.
  @visibleForTesting
  static int? decodeWidthFor(Size box, double pixelRatio) {
    if (!box.width.isFinite || !box.height.isFinite || box.isEmpty) {
      return null;
    }
    final logical = box.width > box.height * 2 ? box.width : box.height * 2;
    return (logical * pixelRatio).ceil();
  }

  Widget _build(List<String> resolved, int index, int? cacheWidth) {
    if (index >= resolved.length) return fallback;

    return Image(
      // Gardée sur le téléphone (visible hors ligne), puis décodée à la
      // taille d'affichage.
      image: ResizeImage.resizeIfNeeded(
        cacheWidth,
        null,
        // Web : le navigateur garde déjà les photos (Cache-Control immutable).
        kIsWeb
            ? NetworkImage(resolved[index]) as ImageProvider
            : PersistentNetworkImage(resolved[index]),
      ),
      fit: fit,
      alignment: alignment,
      width: double.infinity,
      height: double.infinity,
      filterQuality: FilterQuality.medium,
      gaplessPlayback: true,
      // Tant que la première image n'est pas décodée : fallback.
      frameBuilder: (context, child, frame, wasSynchronouslyLoaded) =>
          (frame == null && !wasSynchronouslyLoaded) ? fallback : child,
      // Échec de chargement : on tente l'URL suivante, sinon fallback.
      errorBuilder: (context, error, stackTrace) {
        debugPrint('Image KO (${resolved[index]}) : $error');
        return _build(resolved, index + 1, cacheWidth);
      },
    );
  }
}
