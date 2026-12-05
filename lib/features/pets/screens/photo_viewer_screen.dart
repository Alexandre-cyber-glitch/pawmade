import 'package:flutter/material.dart';

import '../../../core/api_exception.dart';
import '../../../core/theme/paw_colors.dart';
import '../../../core/widgets/safe_network_image.dart';
import '../models/gallery_photo.dart';
import '../models/photo_upload.dart';
import '../service/living_api.dart';
import '../widgets/common/paw_widgets.dart';
import '../widgets/edit/edit_form_fields.dart' show formatDisplayDate;

/// Ouvre la visionneuse plein écran sur [photos][initialIndex].
/// [onChanged] : appelé après "avatar", "cover" ou une suppression
/// (la carte et les galeries doivent se rafraîchir).
Future<void> openPhotoViewer(
  BuildContext context, {
  required List<GalleryPhoto> photos,
  required int initialIndex,
  required LivingApi api,
  VoidCallback? onChanged,
}) {
  return Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => PhotoViewerScreen(
        photos: photos,
        initialIndex: initialIndex,
        api: api,
        onChanged: onChanged,
      ),
    ),
  );
}

class PhotoViewerScreen extends StatefulWidget {
  final List<GalleryPhoto> photos;
  final int initialIndex;
  final LivingApi api;
  final VoidCallback? onChanged;

  const PhotoViewerScreen({
    super.key,
    required this.photos,
    required this.initialIndex,
    required this.api,
    this.onChanged,
  });

  @override
  State<PhotoViewerScreen> createState() => _PhotoViewerScreenState();
}

class _PhotoViewerScreenState extends State<PhotoViewerScreen> {
  late final List<GalleryPhoto> _photos = [...widget.photos];
  late final PageController _pages = PageController(
    initialPage: widget.initialIndex,
  );
  late int _index = widget.initialIndex;

  /// Zoom de la photo affichée. Zoomée, on bloque le glissement entre
  /// photos pour pouvoir se déplacer dans l'image.
  final _zoom = TransformationController();
  bool _zoomed = false;
  bool _busy = false;

  GalleryPhoto get _current => _photos[_index];

  @override
  void dispose() {
    _pages.dispose();
    _zoom.dispose();
    super.dispose();
  }

  void _onPageChanged(int index) {
    setState(() {
      _index = index;
      _zoom.value = Matrix4.identity();
      _zoomed = false;
    });
  }

  Future<void> _setAs(PhotoSlot slot) async {
    final livingId = _current.livingId;
    if (livingId == null || _busy) return;
    setState(() => _busy = true);
    try {
      await widget.api.setPhoto(livingId, slot, _current.id);
      widget.onChanged?.call();
      if (!mounted) return;
      showPawSnackBar(
        context,
        slot == PhotoSlot.avatar ? 'Set as avatar' : 'Set as cover',
      );
    } on ApiException catch (e) {
      if (mounted) showPawSnackBar(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    final photo = _current;
    final livingId = photo.livingId;
    if (livingId == null || _busy) return;

    final ok = await confirmDelete(
      context,
      title: 'Delete this photo?',
      content: 'It will be removed from the gallery for good.',
    );
    if (!ok || !mounted) return;

    setState(() => _busy = true);
    try {
      await widget.api.deletePhoto(livingId, photo.id);
      widget.onChanged?.call();
      if (!mounted) return;
      if (_photos.length == 1) {
        Navigator.of(context).pop();
        return;
      }
      setState(() {
        _photos.removeAt(_index);
        if (_index >= _photos.length) _index = _photos.length - 1;
        _busy = false;
      });
      _pages.jumpToPage(_index);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showPawSnackBar(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final photo = _current;
    final name = photo.livingName;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              formatDisplayDate(photo.takenAt),
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            Text(
              [?name, '${_index + 1} / ${_photos.length}'].join(' · '),
              style: const TextStyle(fontSize: 12.5, color: Colors.white70),
            ),
          ],
        ),
      ),
      // Boutons dans la barre du bas : une SnackBar s'affiche au-dessus
      // au lieu de les cacher.
      bottomNavigationBar: photo.livingId == null
          ? null
          : ColoredBox(color: Colors.black, child: _buildActions()),
      body: Column(
        children: [
          Expanded(
            child: PageView.builder(
              controller: _pages,
              itemCount: _photos.length,
              onPageChanged: _onPageChanged,
              physics: _zoomed
                  ? const NeverScrollableScrollPhysics()
                  : const PageScrollPhysics(),
              itemBuilder: (context, i) => InteractiveViewer(
                key: ValueKey('viewer_${_photos[i].id}'),
                transformationController: i == _index ? _zoom : null,
                minScale: 1,
                maxScale: 5,
                onInteractionEnd: (_) => setState(
                  () => _zoomed = _zoom.value.getMaxScaleOnAxis() > 1.01,
                ),
                child: SafeNetworkImage(
                  urls: [_photos[i].url],
                  fit: BoxFit.contain,
                  fallback: const Center(
                    child: Icon(
                      Icons.broken_image_outlined,
                      color: Colors.white38,
                      size: 48,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActions() {
    Widget action(
      IconData icon,
      String label,
      VoidCallback onTap, {
      Color color = Colors.white,
    }) {
      return Expanded(
        child: InkWell(
          onTap: _busy ? null : onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, color: _busy ? Colors.white30 : color),
                const SizedBox(height: 4),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    color: _busy ? Colors.white30 : color,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return SafeArea(
      top: false,
      child: Row(
        children: [
          action(
            Icons.account_circle_outlined,
            'Avatar',
            () => _setAs(PhotoSlot.avatar),
          ),
          action(
            Icons.panorama_outlined,
            'Cover',
            () => _setAs(PhotoSlot.cover),
          ),
          action(
            Icons.delete_outline,
            'Delete',
            _delete,
            color: PawColors.female,
          ),
        ],
      ),
    );
  }
}
