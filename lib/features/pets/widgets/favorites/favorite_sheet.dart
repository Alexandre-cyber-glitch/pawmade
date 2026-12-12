import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../../core/api_exception.dart';
import '../../../../core/exif_date.dart';
import '../../../../core/theme/paw_colors.dart';
import '../../../../core/widgets/safe_network_image.dart';
import '../../models/favorite.dart';
import '../../screens/gallery_screen.dart' show PickImages, pickManyFromGallery;
import '../../service/living_api.dart';
import '../edit/edit_form_fields.dart';
import '../edit/living_form.dart' show FormErrorBanner;
import '../edit/paw_sheet.dart';

/// Photos max par entrée (même limite que le back).
const maxEntryPhotos = 10;

/// Ouvre le bloc "entrée du journal" : nouvelle entrée, ou modification
/// de [existing]. [category] / [sentiment] : valeurs proposées par défaut.
/// Renvoie l'entrée enregistrée, ou `null` si l'utilisateur ferme.
Future<FavoriteEntry?> showFavoriteSheet(
  BuildContext context, {
  required LivingApi api,
  required int livingId,
  FavoriteEntry? existing,
  FavoriteCategory? category,
  FavoriteSentiment? sentiment,
  PickImages pickImages = pickManyFromGallery,
}) {
  return showPawSheet<FavoriteEntry>(
    context,
    (_) => FavoriteSheet(
      api: api,
      livingId: livingId,
      existing: existing,
      category: category,
      sentiment: sentiment,
      pickImages: pickImages,
    ),
  );
}

String? validateFavoriteTitle(String? value) {
  final v = value?.trim() ?? '';
  if (v.isEmpty) return 'Required';
  if (v.length > 100) return 'Max 100 characters';
  return null;
}

String? validateFavoriteNote(String? value) =>
    (value?.trim().length ?? 0) > 1000 ? 'Max 1000 characters' : null;

/// Photo choisie dans le téléphone, pas encore (ou déjà) envoyée.
class _NewPhoto {
  final Uint8List bytes;
  final String name;

  /// Id dans la galerie une fois envoyée (on ne la renvoie pas si
  /// l'enregistrement de l'entrée échoue puis est retenté).
  String? uploadedId;

  _NewPhoto(this.bytes, this.name);
}

class FavoriteSheet extends StatefulWidget {
  final LivingApi api;
  final int livingId;
  final FavoriteEntry? existing;
  final FavoriteCategory? category;
  final FavoriteSentiment? sentiment;
  final PickImages pickImages;

  const FavoriteSheet({
    super.key,
    required this.api,
    required this.livingId,
    this.existing,
    this.category,
    this.sentiment,
    this.pickImages = pickManyFromGallery,
  });

  @override
  State<FavoriteSheet> createState() => _FavoriteSheetState();
}

class _FavoriteSheetState extends State<FavoriteSheet> {
  final _formKey = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.existing?.title);
  late final _note = TextEditingController(text: widget.existing?.note);
  late FavoriteSentiment _sentiment =
      widget.existing?.sentiment ?? widget.sentiment ?? FavoriteSentiment.loves;
  late FavoriteCategory _category =
      widget.existing?.category ?? widget.category ?? FavoriteCategory.toy;
  late DateTime _notedOn = widget.existing?.notedOn ?? _today;

  /// Photos déjà reliées (modification) puis nouvelles photos.
  late final List<EntryPhoto> _kept = [...?widget.existing?.photos];
  final List<_NewPhoto> _added = [];

  bool _saving = false;
  String? _error;

  bool get _isEdit => widget.existing != null;
  int get _photoCount => _kept.length + _added.length;

  static DateTime get _today {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  @override
  void dispose() {
    _title.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickPhotos() async {
    try {
      final files = await widget.pickImages();
      final room = maxEntryPhotos - _photoCount;
      final photos = <_NewPhoto>[];
      for (final f in files.take(room)) {
        photos.add(
          _NewPhoto(
            await f.readAsBytes(),
            f.name.isEmpty ? 'photo.jpg' : f.name,
          ),
        );
      }
      if (!mounted || photos.isEmpty) return;
      setState(() => _added.addAll(photos));
    } catch (e) {
      debugPrint('Galerie du téléphone KO : $e');
      if (mounted) setState(() => _error = 'Cannot open the gallery.');
    }
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      // 1. Les nouvelles photos vont dans la galerie de l'animal…
      for (final photo in _added) {
        photo.uploadedId ??= (await widget.api.uploadPhoto(
          widget.livingId,
          bytes: photo.bytes,
          filename: photo.name,
          takenAt: photoTakenAt(photo.bytes),
        )).id;
      }
      // 2. … puis l'entrée les relie.
      final saved = await widget.api.saveFavorite(
        widget.livingId,
        SaveFavoriteRequest(
          category: _category,
          sentiment: _sentiment,
          title: _title.text.trim(),
          note: blankToNull(_note.text),
          notedOn: _notedOn,
          photoIds: [
            for (final p in _kept) p.id,
            for (final p in _added) p.uploadedId!,
          ],
        ),
        entryId: widget.existing?.id,
      );
      if (!mounted) return;
      Navigator.of(context).pop(saved);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final loves = _sentiment == FavoriteSentiment.loves;
    return PawSheet(
      title: _isEdit ? 'Edit entry' : 'New entry',
      formKey: _formKey,
      actionLabel: _isEdit ? 'Save changes' : 'Save entry',
      onAction: _saving ? null : _save,
      loading: _saving,
      children: [
        if (_error != null) FormErrorBanner(message: _error!),
        SegmentedButton<FavoriteSentiment>(
          key: const ValueKey('favorite_sentiment'),
          segments: [
            for (final s in FavoriteSentiment.values)
              ButtonSegment(
                value: s,
                icon: Icon(s.icon, size: 18, color: s.color),
                label: Text(s.label),
              ),
          ],
          selected: {_sentiment},
          showSelectedIcon: false,
          onSelectionChanged: _saving
              ? null
              : (s) => setState(() => _sentiment = s.first),
          style: SegmentedButton.styleFrom(
            selectedBackgroundColor: _sentiment.color.withValues(alpha: 0.14),
            selectedForegroundColor: PawColors.textDark,
            foregroundColor: PawColors.textDark,
            side: const BorderSide(color: PawColors.border),
          ),
        ),
        const SectionLabel('Category'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final c in FavoriteCategory.values)
              ChoiceChip(
                key: ValueKey('favorite_category_${c.apiName}'),
                avatar: Icon(c.icon, size: 18, color: c.color),
                label: Text(c.label),
                selected: c == _category,
                onSelected: _saving
                    ? null
                    : (_) => setState(() => _category = c),
                selectedColor: c.color.withValues(alpha: 0.16),
                backgroundColor: Colors.white,
                showCheckmark: false,
                side: BorderSide(
                  color: c == _category ? c.color : PawColors.border,
                ),
                labelStyle: TextStyle(
                  fontWeight: c == _category
                      ? FontWeight.w700
                      : FontWeight.w500,
                  color: PawColors.textDark,
                ),
              ),
          ],
        ),
        SectionLabel(loves ? 'Favorite' : 'Dislikes'),
        PawTextField(
          key: const ValueKey('favorite_title'),
          controller: _title,
          label: loves
              ? 'Favorite ${_category.label.toLowerCase()}'
              : 'What does he dislike?',
          hint: loves ? 'Squeaky duck, the beach…' : 'Vacuum, carrots…',
          icon: loves ? Icons.favorite_border : Icons.thumb_down_alt_outlined,
          validator: validateFavoriteTitle,
          enabled: !_saving,
        ),
        PawTextField(
          key: const ValueKey('favorite_note'),
          controller: _note,
          label: 'Note (optional)',
          hint: 'Won\'t let go of it, even sleeps with it.',
          icon: Icons.edit_note_outlined,
          validator: validateFavoriteNote,
          enabled: !_saving,
          maxLines: 4,
        ),
        PawDateField(
          label: 'Date',
          value: _notedOn,
          enabled: !_saving,
          clearable: false,
          onChanged: (d) => setState(() => _notedOn = d ?? _today),
        ),
        const SectionLabel('Photos'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final p in _kept)
              _Thumb(
                key: ValueKey('favorite_photo_${p.id}'),
                image: SafeNetworkImage(
                  urls: [p.url],
                  fallback: const ColoredBox(color: PawColors.sand),
                ),
                onRemove: _saving
                    ? null
                    : () => setState(() => _kept.remove(p)),
              ),
            for (final p in _added)
              _Thumb(
                image: Image.memory(
                  p.bytes,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) =>
                      const ColoredBox(color: PawColors.sand),
                ),
                onRemove: _saving
                    ? null
                    : () => setState(() => _added.remove(p)),
              ),
            if (_photoCount < maxEntryPhotos)
              InkWell(
                key: const ValueKey('favorite_add_photo'),
                borderRadius: BorderRadius.circular(12),
                onTap: _saving ? null : _pickPhotos,
                child: Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: PawColors.caramel, width: 1.5),
                  ),
                  child: const Icon(
                    Icons.add_a_photo_outlined,
                    color: PawColors.caramel,
                  ),
                ),
              ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            'Photos are also added to the gallery.',
            style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
          ),
        ),
      ],
    );
  }
}

class _Thumb extends StatelessWidget {
  final Widget image;
  final VoidCallback? onRemove;

  const _Thumb({super.key, required this.image, this.onRemove});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 64,
      height: 64,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipRRect(borderRadius: BorderRadius.circular(12), child: image),
          Positioned(
            top: 2,
            right: 2,
            child: GestureDetector(
              onTap: onRemove,
              child: Container(
                decoration: const BoxDecoration(
                  color: Colors.black54,
                  shape: BoxShape.circle,
                ),
                padding: const EdgeInsets.all(2),
                child: const Icon(Icons.close, size: 14, color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
