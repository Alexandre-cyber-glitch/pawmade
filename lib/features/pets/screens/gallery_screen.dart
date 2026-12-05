import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/api_exception.dart';
import '../../../core/exif_date.dart';
import '../../../core/theme/paw_colors.dart';
import '../models/gallery_photo.dart';
import '../models/living_detail.dart';
import '../service/living_api.dart';
import '../widgets/common/paw_widgets.dart';
import '../widgets/gallery/photo_grid.dart';
import 'photo_viewer_screen.dart';

/// Choisit plusieurs photos ; remplaçable dans les tests.
typedef PickImages = Future<List<XFile>> Function();

/// Galerie du téléphone, plusieurs photos à la fois. Réduites à 2048 px et
/// recompressées (souvent 5-10 Mo à l'origine) ; la date de prise de vue
/// (EXIF) est conservée pour ranger la photo au bon mois.
Future<List<XFile>> pickManyFromGallery() => ImagePicker().pickMultiImage(
  maxWidth: 2048,
  maxHeight: 2048,
  imageQuality: 85,
  requestFullMetadata: true,
);

/// Ouvre la galerie d'un animal. [onChanged] : une photo a été ajoutée,
/// supprimée, ou choisie comme avatar / cover.
Future<void> openGalleryScreen(
  BuildContext context, {
  required LivingDetail living,
  required LivingApi api,
  VoidCallback? onChanged,
  PickImages pickImages = pickManyFromGallery,
}) {
  return Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => GalleryScreen(
        living: living,
        api: api,
        onChanged: onChanged,
        pickImages: pickImages,
      ),
    ),
  );
}

class GalleryScreen extends StatefulWidget {
  final LivingDetail living;
  final LivingApi api;
  final VoidCallback? onChanged;
  final PickImages pickImages;

  const GalleryScreen({
    super.key,
    required this.living,
    required this.api,
    this.onChanged,
    this.pickImages = pickManyFromGallery,
  });

  @override
  State<GalleryScreen> createState() => _GalleryScreenState();
}

class _GalleryScreenState extends State<GalleryScreen> {
  late Future<List<GalleryPhoto>> _future;
  List<GalleryPhoto> _photos = const [];

  /// Envoi en cours : (envoyées, total). null = rien en cours.
  (int, int)? _upload;

  int get _livingId => widget.living.id;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _future = widget.api.findGallery(_livingId).then((photos) {
      _photos = photos;
      return photos;
    });
    _future.ignore(); // l'erreur est affichée par le FutureBuilder
  }

  Future<void> _refresh() async {
    setState(_load);
    try {
      await _future;
    } catch (_) {}
  }

  void _changed() {
    widget.onChanged?.call();
    _refresh();
  }

  /// Ajout de plusieurs photos : envoyées une par une (une erreur sur l'une
  /// n'empêche pas les autres), avec la date de prise de vue de chacune.
  Future<void> _addPhotos() async {
    if (_upload != null) return;
    final List<XFile> files;
    try {
      files = await widget.pickImages();
    } catch (e) {
      debugPrint('Galerie du téléphone KO : $e');
      if (mounted) showPawSnackBar(context, 'Cannot open the gallery.');
      return;
    }
    if (files.isEmpty || !mounted) return;

    var sent = 0;
    var failed = 0;
    String? lastError;
    setState(() => _upload = (0, files.length));

    for (final file in files) {
      try {
        final bytes = await file.readAsBytes();
        await widget.api.uploadPhoto(
          _livingId,
          bytes: bytes,
          filename: file.name.isEmpty ? 'photo.jpg' : file.name,
          takenAt: photoTakenAt(bytes),
        );
        sent++;
      } on ApiException catch (e) {
        failed++;
        lastError = e.message;
      } catch (e) {
        failed++;
        debugPrint('Photo non envoyée : $e');
      }
      if (mounted) setState(() => _upload = (sent + failed, files.length));
    }

    if (!mounted) return;
    setState(() => _upload = null);
    if (sent > 0) _changed();
    showPawSnackBar(
      context,
      failed == 0
          ? (sent == 1 ? '1 photo added' : '$sent photos added')
          : '$sent added, $failed failed${lastError == null ? '' : ': $lastError'}',
    );
  }

  void _open(int index) {
    openPhotoViewer(
      context,
      photos: _photos,
      initialIndex: index,
      api: widget.api,
      onChanged: _changed,
    );
  }

  @override
  Widget build(BuildContext context) {
    final upload = _upload;
    return Scaffold(
      backgroundColor: PawColors.cream,
      appBar: AppBar(
        backgroundColor: PawColors.cream,
        surfaceTintColor: Colors.transparent,
        foregroundColor: PawColors.textDark,
        title: Text(
          '${widget.living.name} · Photos',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        bottom: upload == null
            ? null
            : PreferredSize(
                preferredSize: const Size.fromHeight(28),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Uploading ${upload.$1} / ${upload.$2}…',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: Colors.grey.shade700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      LinearProgressIndicator(
                        value: upload.$2 == 0 ? null : upload.$1 / upload.$2,
                        color: PawColors.caramel,
                        backgroundColor: PawColors.border,
                      ),
                    ],
                  ),
                ),
              ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: upload == null ? _addPhotos : null,
        backgroundColor: upload == null
            ? PawColors.caramel
            : PawColors.caramel.withValues(alpha: 0.5),
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_photo_alternate_outlined),
        label: const Text(
          'Add photos',
          style: TextStyle(fontWeight: FontWeight.w700),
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
            child: FutureBuilder<List<GalleryPhoto>>(
              future: _future,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done &&
                    _photos.isEmpty) {
                  return const Center(
                    child: CircularProgressIndicator(color: PawColors.caramel),
                  );
                }
                if (snapshot.hasError && _photos.isEmpty) {
                  final error = snapshot.error;
                  return PawMessage(
                    icon: Icons.cloud_off_rounded,
                    title: 'Cannot load the photos',
                    text: error is ApiException
                        ? error.message
                        : 'Check your connection.',
                    action: PawRetryButton(onPressed: () => setState(_load)),
                  );
                }
                return RefreshIndicator(
                  onRefresh: _refresh,
                  color: PawColors.caramel,
                  child: CustomScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    slivers: _photos.isEmpty
                        ? const [
                            SliverFillRemaining(
                              hasScrollBody: false,
                              child: PawMessage(
                                icon: Icons.photo_library_outlined,
                                title: 'No photos yet',
                                text:
                                    'Add photos from your phone: they are '
                                    'sorted by the day they were taken.',
                              ),
                            ),
                          ]
                        : [
                            for (final sliver in photoGridSlivers(
                              photos: _photos,
                              onTap: _open,
                            ))
                              SliverPadding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                ),
                                sliver: sliver,
                              ),
                            const SliverToBoxAdapter(
                              child: SizedBox(height: 100),
                            ),
                          ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
