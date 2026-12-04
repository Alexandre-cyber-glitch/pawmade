import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import 'image_disk_cache.dart';

/// Comme `NetworkImage`, mais passe par [ImageDiskCache] :
/// l'image est gardée sur le téléphone et reste visible hors ligne.
@immutable
class PersistentNetworkImage extends ImageProvider<PersistentNetworkImage> {
  final String url;

  /// Remplaçable dans les tests ; par défaut l'instance de l'appli.
  final ImageDiskCache? cache;

  const PersistentNetworkImage(this.url, {this.cache});

  @override
  Future<PersistentNetworkImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    PersistentNetworkImage key,
    ImageDecoderCallback decode,
  ) {
    return MultiFrameImageStreamCompleter(
      codec: _load(key, decode),
      scale: 1,
      debugLabel: url,
    );
  }

  Future<ui.Codec> _load(
    PersistentNetworkImage key,
    ImageDecoderCallback decode,
  ) async {
    final bytes = await (key.cache ?? ImageDiskCache.instance).load(key.url);
    if (bytes.isEmpty) throw StateError('Empty image: $url');
    return decode(await ui.ImmutableBuffer.fromUint8List(bytes));
  }

  @override
  bool operator ==(Object other) =>
      other is PersistentNetworkImage && other.url == url;

  @override
  int get hashCode => url.hashCode;

  @override
  String toString() => 'PersistentNetworkImage("$url")';
}
