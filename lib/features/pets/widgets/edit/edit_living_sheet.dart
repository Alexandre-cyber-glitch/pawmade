import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/api_exception.dart';
import '../../../../core/theme/paw_colors.dart';
import '../../../../core/widgets/safe_network_image.dart';
import '../../models/living_detail.dart';
import '../../models/photo_upload.dart';
import '../../service/living_api.dart';
import 'edit_form_fields.dart';
import 'living_form.dart';
import 'paw_sheet.dart';
import 'photo_crop_screen.dart';

/// Ouvre un sélecteur d'image et renvoie le fichier choisi
/// (`null` si l'utilisateur annule). Remplaçable dans les tests.
typedef PickImage = Future<XFile?> Function();

/// Recadre l'image choisie et renvoie les octets à envoyer
/// (`null` si l'utilisateur annule). Remplaçable dans les tests.
typedef CropImage =
    Future<Uint8List?> Function(
      BuildContext context,
      Uint8List bytes,
      PhotoSlot slot,
    );

/// Galerie du téléphone (ou sélecteur de fichier sur web / desktop).
/// Redimensionnée et compressée avant l'envoi : une photo de téléphone
/// fait souvent 5-10 Mo, inutile pour un avatar ou une carte.
/// La compression convertit aussi le HEIC des iPhone en JPEG
/// (le back n'accepte que JPEG / PNG / WEBP).
Future<XFile?> pickFromGallery() => ImagePicker().pickImage(
  source: ImageSource.gallery,
  maxWidth: 2048,
  maxHeight: 2048,
  imageQuality: 85,
);

/// Ouvre le bloc d'édition qui monte du bas.
/// Renvoie le [LivingDetail] à jour si l'utilisateur a enregistré,
/// `null` s'il a fermé sans enregistrer.
///
/// Un changement de photo est enregistré tout de suite côté back
/// (indépendamment du bouton Save) : [onPhotoChanged] est alors appelé
/// avec le détail à jour pour rafraîchir la carte et le cercle.
Future<LivingDetail?> showEditLivingSheet(
  BuildContext context, {
  required LivingDetail living,
  required LivingApi api,
  ValueChanged<LivingDetail>? onPhotoChanged,
  PickImage pickImage = pickFromGallery,
  CropImage cropImage = showPhotoCropper,
  VoidCallback? onDelete,
}) {
  return showPawSheet<LivingDetail>(
    context,
    (_) => EditLivingSheet(
      living: living,
      api: api,
      onPhotoChanged: onPhotoChanged,
      pickImage: pickImage,
      cropImage: cropImage,
      onDelete: onDelete,
    ),
  );
}

class EditLivingSheet extends StatefulWidget {
  final LivingDetail living;
  final LivingApi api;
  final ValueChanged<LivingDetail>? onPhotoChanged;
  final PickImage pickImage;
  final CropImage cropImage;

  /// Si fourni : bouton "Delete" en bas du bloc (le bloc se ferme d'abord).
  final VoidCallback? onDelete;

  const EditLivingSheet({
    super.key,
    required this.living,
    required this.api,
    this.onPhotoChanged,
    this.pickImage = pickFromGallery,
    this.cropImage = showPhotoCropper,
    this.onDelete,
  });

  @override
  State<EditLivingSheet> createState() => _EditLivingSheetState();
}

class _EditLivingSheetState extends State<EditLivingSheet> {
  final _formKey = GlobalKey<FormState>();

  /// Valeurs du formulaire (partagées avec le bloc "Add Pet").
  late final LivingFormData _form = LivingFormData.fromDetail(_living);

  /// Photos affichées en haut du bloc (changent après un upload).
  late String? _avatarUrl = _living.avatarUrl;
  late String? _coverUrl = _living.coverUrl;

  /// Photo en cours d'envoi (pour afficher le loader au bon endroit).
  PhotoSlot? _uploading;

  bool _saving = false;
  String? _error;

  LivingDetail get _living => widget.living;

  /// Pendant un envoi (formulaire ou photo), on bloque les autres actions.
  bool get _busy => _saving || _uploading != null;

  @override
  void dispose() {
    _form.dispose();
    super.dispose();
  }

  /// Galerie -> upload -> set avatar/cover, en une action.
  Future<void> _changePhoto(PhotoSlot slot) async {
    if (_busy) return;
    setState(() => _error = null);

    final XFile? file;
    try {
      file = await widget.pickImage();
    } catch (e) {
      debugPrint('Image picker KO : $e');
      if (mounted) setState(() => _error = 'Cannot open the gallery.');
      return;
    }
    if (file == null || !mounted) return; // annulé

    // Recadrage : l'utilisateur choisit ce qui apparaîtra dans le cadre.
    final Uint8List? cropped;
    try {
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      cropped = await widget.cropImage(context, bytes, slot);
    } catch (e) {
      debugPrint('Recadrage KO : $e');
      if (mounted) setState(() => _error = 'Cannot read this image.');
      return;
    }
    if (cropped == null || !mounted) return; // annulé

    setState(() => _uploading = slot);
    try {
      final updated = await widget.api.changePhoto(
        _living.id,
        slot,
        bytes: cropped,
        // Le recadrage produit toujours un JPEG. Le nom sert juste à avoir
        // une part multipart "fichier" (le back lit le vrai format).
        filename: _jpegName(file.name),
      );
      // Prévenir l'écran même si le bloc a été fermé entre-temps :
      // la photo est déjà enregistrée côté back.
      widget.onPhotoChanged?.call(updated);
      if (!mounted) return;
      setState(() {
        _uploading = null;
        _avatarUrl = updated.avatarUrl;
        _coverUrl = updated.coverUrl;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _uploading = null;
        _error = e.message;
      });
    }
  }

  /// "IMG_42.HEIC" -> "IMG_42.jpg", "" -> "photo.jpg"
  static String _jpegName(String name) {
    final base = name.replaceFirst(RegExp(r'\.[^.]*$'), '');
    return '${base.isEmpty ? 'photo' : base}.jpg';
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final updated = await widget.api.update(
        _living.id,
        _form.toUpdateRequest(isPlant: _living.isPlant),
      );
      if (!mounted) return;
      Navigator.of(context).pop(updated);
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
    return PawSheet(
      title: 'Edit ${_living.name}',
      formKey: _formKey,
      actionLabel: 'Save changes',
      onAction: _busy ? null : _save,
      loading: _saving,
      children: [
        // Photos actuelles + boutons pour les changer
        // (enregistré tout de suite, sans attendre Save).
        _PhotoPreview(
          avatarUrl: _avatarUrl,
          coverUrl: _coverUrl,
          isPlant: _living.isPlant,
          uploading: _uploading,
          onChange: _busy ? null : _changePhoto,
        ),
        if (_error != null) FormErrorBanner(message: _error!),
        const SectionLabel('Informations'),
        LivingFormFields(
          data: _form,
          isPlant: _living.isPlant,
          enabled: !_saving,
          onChanged: () => setState(() {}),
        ),
        if (widget.onDelete != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: TextButton.icon(
              onPressed: _busy
                  ? null
                  : () {
                      Navigator.of(context).pop();
                      widget.onDelete!();
                    },
              style: TextButton.styleFrom(foregroundColor: PawColors.error),
              icon: const Icon(Icons.delete_outline),
              label: Text('Delete ${_living.name}'),
            ),
          ),
      ],
    );
  }
}

/// Photos actuelles : cover en fond + avatar rond par-dessus,
/// chacune avec un bouton pour la changer depuis la galerie.
class _PhotoPreview extends StatelessWidget {
  final String? avatarUrl;
  final String? coverUrl;
  final bool isPlant;

  /// Photo en cours d'envoi (loader affiché dessus).
  final PhotoSlot? uploading;

  /// `null` = boutons désactivés (envoi en cours).
  final ValueChanged<PhotoSlot>? onChange;

  const _PhotoPreview({
    required this.avatarUrl,
    required this.coverUrl,
    required this.isPlant,
    required this.uploading,
    required this.onChange,
  });

  @override
  Widget build(BuildContext context) {
    final icon = isPlant ? Icons.local_florist : Icons.pets;

    Widget placeholder(double size) => Container(
      color: PawColors.sand,
      alignment: Alignment.center,
      child: Icon(icon, size: size, color: PawColors.caramel),
    );

    // Voile + loader pendant l'envoi.
    Widget loaderOverlay() => Positioned.fill(
      child: ColoredBox(
        color: Colors.black.withValues(alpha: 0.35),
        child: const Center(
          child: SizedBox(
            width: 26,
            height: 26,
            child: CircularProgressIndicator(
              strokeWidth: 2.5,
              color: Colors.white,
            ),
          ),
        ),
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 30),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // ---------- Cover ----------
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: SizedBox(
              height: 130,
              width: double.infinity,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  SafeNetworkImage(
                    key: ValueKey(coverUrl),
                    urls: [coverUrl],
                    fallback: placeholder(40),
                    alignment: Alignment.center,
                  ),
                  if (uploading == PhotoSlot.cover) loaderOverlay(),
                ],
              ),
            ),
          ),
          Positioned(
            right: 10,
            top: 10,
            child: _ChangePhotoPill(
              label: 'Change cover',
              onTap: onChange == null ? null : () => onChange!(PhotoSlot.cover),
            ),
          ),

          // ---------- Avatar ----------
          Positioned(
            left: 16,
            bottom: -28,
            child: Tooltip(
              message: 'Change avatar',
              child: GestureDetector(
                onTap: onChange == null
                    ? null
                    : () => onChange!(PhotoSlot.avatar),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: 72,
                      height: 72,
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white,
                        border: Border.all(
                          color: PawColors.caramel,
                          width: 2.5,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.1),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: ClipOval(
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            SafeNetworkImage(
                              key: ValueKey(avatarUrl),
                              urls: [avatarUrl],
                              fallback: placeholder(26),
                            ),
                            if (uploading == PhotoSlot.avatar) loaderOverlay(),
                          ],
                        ),
                      ),
                    ),
                    // Petite pastille appareil photo.
                    Positioned(
                      right: -2,
                      bottom: -2,
                      child: Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          color: onChange == null
                              ? PawColors.caramel.withValues(alpha: 0.6)
                              : PawColors.caramel,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                        ),
                        child: const Icon(
                          Icons.photo_camera,
                          size: 13,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Bouton blanc arrondi posé sur la cover.
class _ChangePhotoPill extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;

  const _ChangePhotoPill({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: onTap == null ? 0.6 : 0.92),
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.photo_camera_outlined,
                size: 15,
                color: PawColors.textDark,
              ),
              const SizedBox(width: 5),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: PawColors.textDark,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
