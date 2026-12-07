import 'package:flutter/material.dart';

import '../models/app_alert.dart';
import '../models/expense.dart';
import '../models/favorite.dart';
import '../models/gallery_photo.dart';
import '../models/health_event.dart';
import '../models/living_detail.dart';
import '../models/living_summary.dart';
import '../models/watering.dart';
import '../models/weight_entry.dart';
import '../service/living_api.dart';
import '../widgets/living_avatar_item.dart';
import '../widgets/living_detail_card.dart';
import '../../../core/api_exception.dart';
import '../../../core/theme/paw_colors.dart';
import '../widgets/common/paw_widgets.dart';
import '../widgets/edit/add_living_sheet.dart';
import '../widgets/edit/edit_living_sheet.dart';
import '../widgets/alerts/alert_bell.dart';
import '../widgets/expenses/expense_section.dart';
import '../widgets/favorites/favorite_section.dart';
import '../widgets/gallery/gallery_section.dart';
import '../widgets/health/health_section.dart';
import '../widgets/watering/water_now.dart';
import '../widgets/watering/watering_section.dart';
import '../widgets/weight/weight_section.dart';
import 'alerts_screen.dart';
import 'all_photos_screen.dart';
import 'expenses_screen.dart';
import 'favorites_screen.dart';
import 'gallery_screen.dart';
import 'health_screen.dart';
import 'watering_screen.dart';
import 'weight_screen.dart';

class MyLivingsScreen extends StatefulWidget {
  /// Optionnel : les tests injectent une fausse API.
  final LivingApi? api;

  const MyLivingsScreen({super.key, this.api});

  @override
  State<MyLivingsScreen> createState() => _MyLivingsScreenState();
}

class _MyLivingsScreenState extends State<MyLivingsScreen> {
  static const _textDark = Color(0xFF2D2A26);

  late final LivingApi _livingApi = widget.api ?? LivingApi();

  /// Liste légère pour les cercles (GET /api/living).
  late Future<List<LivingSummary>> _livingsFuture;

  /// Copie locale de la liste, modifiable après une édition
  /// (pour mettre à jour un cercle sans recharger toute la liste).
  List<LivingSummary>? _livings;

  /// Id du cercle sélectionné.
  int? _selectedId;

  /// Détail du living sélectionné (GET /api/living/{id}).
  /// Re-fetché à chaque clic pour avoir les infos à jour.
  Future<LivingDetail>? _detailFuture;

  /// Derniers détails reçus, par id (voir [_selectLiving]).
  final _detailCache = <int, LivingDetail>{};

  /// Dernier historique de poids reçu, par id : la rubrique poids
  /// l'affiche tout de suite au lieu d'être vide pendant le chargement.
  final _weightCache = <int, List<WeightEntry>>{};

  /// Incrémenté pour que la rubrique poids recharge son historique.
  int _weightRefresh = 0;

  /// Même principe pour la rubrique santé.
  final _healthCache = <int, HealthSummary>{};
  int _healthRefresh = 0;

  /// Et pour la rubrique photos.
  final _galleryCache = <int, List<GalleryPhoto>>{};
  int _galleryRefresh = 0;

  /// Arrosage des plantes (même principe que les autres rubriques).
  final _wateringCache = <int, WateringHistory>{};
  int _wateringRefresh = 0;

  /// Dépenses (même principe que les autres rubriques).
  final _expenseCache = <int, ExpenseStats>{};
  int _expenseRefresh = 0;

  /// Journal des préférences (même principe que les autres rubriques).
  final _favoriteCache = <int, FavoriteJournal>{};
  int _favoriteRefresh = 0;

  /// Alertes : compteurs de la cloche et points rouges des cercles.
  /// null tant qu'elles ne sont pas chargées.
  AlertsSummary? _alerts;

  /// Défilement de la rangée de cercles.
  final _circlesController = ScrollController();

  static const _circleSpacing = 12.0;

  /// Distance (px) ou vitesse (px/s) à partir de laquelle un glissement
  /// sur la carte compte comme un swipe.
  static const _swipeDistance = 80.0;
  static const _swipeVelocity = 300.0;

  double _dragDistance = 0;

  @override
  void initState() {
    super.initState();
    _loadLivings();
  }

  @override
  void dispose() {
    _circlesController.dispose();
    super.dispose();
  }

  void _onCardDragEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    // La vitesse prime : un coup sec en sens inverse annule le glissement.
    final movement = velocity.abs() >= _swipeVelocity
        ? velocity
        : (_dragDistance.abs() >= _swipeDistance ? _dragDistance : 0.0);
    if (movement == 0) return;
    _selectNeighbour(movement < 0 ? 1 : -1);
  }

  /// Sélectionne le living suivant (+1) ou précédent (-1).
  /// Aux extrémités, il ne se passe rien.
  void _selectNeighbour(int step) {
    final livings = _livings ?? const <LivingSummary>[];
    final current = livings.indexWhere((l) => l.id == _selectedId);
    final target = current + step;
    if (current < 0 || target < 0 || target >= livings.length) return;

    _selectLiving(livings[target].id);
    _scrollToCircle(target);
  }

  /// Centre autant que possible le cercle [index] dans la rangée.
  void _scrollToCircle(int index) {
    if (!_circlesController.hasClients) return;
    final position = _circlesController.position;
    const width = LivingAvatarItem.size + 8;
    final offset =
        index * (width + _circleSpacing) -
        (position.viewportDimension - width) / 2;
    _circlesController.animateTo(
      offset.clamp(0.0, position.maxScrollExtent),
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  /// Charge les summaries, puis le détail du sélectionné
  /// (le premier par défaut, ou celui déjà choisi s'il existe encore).
  void _loadLivings() {
    _livingsFuture = _livingApi.findAll().then((livings) {
      _livings = livings;
      if (livings.isNotEmpty && mounted) {
        final stillExists = livings.any((l) => l.id == _selectedId);
        _selectLiving(stillExists ? _selectedId! : livings.first.id);
      }
      return livings;
    });
    _livingsFuture.ignore(); // même raison que dans _selectLiving
    _loadAlerts();
  }

  /// Sélectionne un living et va chercher son détail à jour.
  ///
  /// Déjà vu ? On affiche tout de suite la version en cache (pas de carte
  /// vide pendant l'appel réseau, d'où une app plus fluide), puis on la
  /// remplace par la version fraîche du serveur dès qu'elle arrive.
  void _selectLiving(int id) {
    final cached = _detailCache[id];
    final fresh = _livingApi.findById(id).then(_remember);
    // L'erreur peut arriver avant que le FutureBuilder ne s'abonne :
    // on la marque comme "gérée" (le FutureBuilder la reçoit quand même
    // et affiche le message + Réessayer).
    fresh.ignore();

    setState(() {
      _selectedId = id;
      _detailFuture = cached == null ? fresh : Future.value(cached);
    });

    if (cached != null) {
      fresh.then(
        (detail) {
          if (_selectedId == id) _applyDetail(detail);
        },
        onError: (_) {
          // Hors ligne : on garde la version en cache, sans message.
        },
      );
    }
  }

  LivingDetail _remember(LivingDetail detail) =>
      _detailCache[detail.id] = detail;

  Future<void> _refresh() async {
    setState(_loadLivings);
    try {
      await _livingsFuture;
    } catch (_) {
      // Erreur déjà affichée par le FutureBuilder (vue Réessayer).
    }
  }

  /// Ouvre le bloc d'édition. Au retour, on utilise directement le détail
  /// renvoyé par le back : la carte ET le cercle sont mis à jour sans
  /// nouvel appel réseau.
  Future<void> _openEdit(LivingDetail detail) async {
    final updated = await showEditLivingSheet(
      context,
      living: detail,
      api: _livingApi,
      // Une photo changée est déjà enregistrée : on rafraîchit tout de suite.
      onPhotoChanged: _applyDetail,
      // Bouton "Delete" en bas du bloc : le bloc se ferme, puis confirmation.
      onDelete: () => _deleteLiving(detail.id, detail.name),
    );
    if (updated == null || !mounted) return;

    _applyDetail(updated);
    _loadAlerts(); // fréquence d'arrosage ou naissance ont pu changer

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${updated.name} updated'),
        behavior: SnackBarBehavior.floating,
        backgroundColor: PawColors.textDark,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  /// Écran de suivi du poids. Après un ajout / une suppression, le poids
  /// de la carte peut changer : on recharge le détail sans clignotement
  /// et on rafraîchit la mini-courbe.
  Future<void> _openWeight(LivingDetail living) {
    return openWeightScreen(
      context,
      living: living,
      api: _livingApi,
      onChanged: () async {
        if (mounted) setState(() => _weightRefresh++);
        try {
          final fresh = await _livingApi.findById(living.id);
          _applyDetail(fresh);
        } catch (_) {
          // Pas grave : la carte garde l'ancien poids jusqu'au prochain refresh.
        }
      },
    );
  }

  /// Carnet de santé ; au retour, la rubrique Health recharge ses rappels.
  Future<void> _openHealth(LivingDetail living) {
    return openHealthScreen(
      context,
      living: living,
      api: _livingApi,
      onChanged: () {
        if (mounted) setState(() => _healthRefresh++);
        _loadAlerts();
      },
    );
  }

  /// Galerie d'un animal. Au retour d'un changement : rubrique Photos
  /// rechargée, et la fiche aussi (l'avatar ou la cover a pu changer).
  Future<void> _openGallery(LivingDetail living) {
    return openGalleryScreen(
      context,
      living: living,
      api: _livingApi,
      onChanged: () => _photosChanged(living.id),
    );
  }

  /// Toutes les photos, avec les filtres par animal.
  Future<void> _openAllPhotos() {
    return openAllPhotosScreen(
      context,
      api: _livingApi,
      livings: _livings ?? const [],
      onChanged: () {
        final id = _selectedId;
        if (id != null) _photosChanged(id);
      },
    );
  }

  Future<void> _photosChanged(int livingId) async {
    if (mounted) setState(() => _galleryRefresh++);
    try {
      _applyDetail(await _livingApi.findById(livingId));
    } catch (_) {
      // Hors ligne : la carte sera à jour au prochain chargement.
    }
  }

  /// Supprime un animal après confirmation : son cercle disparaît et la
  /// sélection passe à son voisin (ou à l'écran vide s'il n'en reste aucun).
  Future<void> _deleteLiving(int id, String name) async {
    final ok = await confirmDelete(
      context,
      title: 'Delete $name?',
      content:
          '$name and all its photos, weigh-ins and health records '
          'will be deleted for good.',
    );
    if (!ok || !mounted) return;

    try {
      await _livingApi.deleteLiving(id);
    } on ApiException catch (e) {
      if (mounted) showPawSnackBar(context, e.message);
      return;
    }
    if (!mounted) return;

    final livings = _livings ?? const <LivingSummary>[];
    final index = livings.indexWhere((l) => l.id == id);
    final remaining = [
      for (final l in livings)
        if (l.id != id) l,
    ];
    for (final cache in <Map<int, Object>>[
      _detailCache,
      _weightCache,
      _healthCache,
      _galleryCache,
      _wateringCache,
      _expenseCache,
      _favoriteCache,
    ]) {
      cache.remove(id);
    }

    setState(() {
      _livings = remaining;
      if (_selectedId == id && remaining.isEmpty) {
        _selectedId = null;
        _detailFuture = null;
      }
    });
    if (_selectedId == id && remaining.isNotEmpty) {
      // Le voisin de droite prend sa place, sinon celui de gauche.
      _selectLiving(remaining[index.clamp(0, remaining.length - 1)].id);
    }
    showPawSnackBar(context, '$name deleted');
    _loadAlerts();
  }

  /// Écran des dépenses, filtré sur cet animal (avec "All pets" pour voir
  /// la somme de tous). Au retour d'un changement : rubrique rechargée.
  Future<void> _openExpenses(int livingId) => openExpensesScreen(
    context,
    api: _livingApi,
    livings: _livings ?? const [],
    livingId: livingId,
    onChanged: () {
      if (mounted) setState(() => _expenseRefresh++);
    },
  );

  /// Journal des préférences de cet animal. Les photos d'une entrée vont
  /// aussi dans sa galerie : les deux rubriques sont rechargées.
  Future<void> _openFavorites(LivingDetail living) => openFavoritesScreen(
    context,
    api: _livingApi,
    livingId: living.id,
    livingName: living.name,
    onChanged: () {
      if (mounted) {
        setState(() {
          _favoriteRefresh++;
          _galleryRefresh++;
        });
      }
    },
  );

  /// Recharge les alertes (cloche + points rouges). Appelé après chaque
  /// action qui peut en créer ou en faire disparaître.
  Future<void> _loadAlerts() async {
    try {
      final alerts = await _livingApi.findAlerts();
      if (mounted) setState(() => _alerts = alerts);
    } catch (_) {
      // Pas d'alertes (hors ligne sans mémoire) : la cloche reste neutre.
    }
  }

  /// Écran des alertes ; une alerte traitée rafraîchit la cloche et les
  /// rubriques santé / arrosage de l'animal affiché.
  Future<void> _openAlerts() {
    return openAlertsScreen(
      context,
      api: _livingApi,
      onChanged: () {
        if (mounted) {
          setState(() {
            _healthRefresh++;
            _wateringRefresh++;
          });
        }
        _loadAlerts();
      },
    );
  }

  /// Arrosage changé (rubrique, historique ou alerte).
  void _wateringChanged() {
    if (mounted) setState(() => _wateringRefresh++);
    _loadAlerts();
  }

  Future<void> _waterNow(LivingDetail plant) => waterNow(
    context,
    api: _livingApi,
    livingId: plant.id,
    name: plant.name,
    onChanged: _wateringChanged,
  );

  Future<void> _openWatering(LivingDetail plant) => openWateringScreen(
    context,
    living: plant,
    api: _livingApi,
    onChanged: _wateringChanged,
  );

  /// Remplace le détail affiché et met à jour le cercle correspondant.
  void _applyDetail(LivingDetail updated) {
    if (!mounted) return;
    final previous = _detailCache[updated.id];
    _remember(updated);
    setState(() {
      if (updated.id == _selectedId) {
        _detailFuture = Future.value(updated);
        // Poids changé (pesée créée côté back) : mini-courbe à recharger.
        if (previous?.weight != updated.weight) _weightRefresh++;
      }
      _livings = [
        for (final l in _livings ?? <LivingSummary>[])
          l.id == updated.id ? LivingSummary.fromDetail(updated) : l,
      ];
    });
  }

  /// "Add Pet" : bloc de création, puis le nouveau living est ajouté
  /// en fin de rangée (le back trie par date de création) et sélectionné.
  Future<void> _onAddLiving() async {
    final created = await showAddLivingSheet(context, api: _livingApi);
    if (created == null || !mounted) return;

    final livings = _livings;
    if (livings == null) {
      // La liste n'avait pas pu être chargée : on la recharge,
      // en sélectionnant le nouveau.
      _selectedId = created.id;
      setState(_loadLivings);
    } else {
      setState(() {
        _livings = [...livings, LivingSummary.fromDetail(created)];
        _selectedId = created.id;
        _detailFuture = Future.value(_remember(created)); // pas de GET
      });
      final index = livings.length;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _scrollToCircle(index),
      );
    }
    _loadAlerts(); // nouvel animal : peut-être une plante à arroser

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${created.name} added'),
        behavior: SnackBarBehavior.floating,
        backgroundColor: PawColors.textDark,
        duration: const Duration(seconds: 4),
        action: SnackBarAction(
          label: 'Add photo',
          textColor: PawColors.caramel,
          onPressed: () => _openEdit(created),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFAF7F2),
      body: SafeArea(
        child: FutureBuilder<List<LivingSummary>>(
          future: _livingsFuture,
          builder: (context, snapshot) {
            // 1. Chargement : le "template" de l'écran (cercles pointillés
            //    qui pulsent + carte vide avec loader).
            if (snapshot.connectionState == ConnectionState.waiting &&
                !snapshot.hasData) {
              return _buildLayout(
                circles: _placeholderCircles(animate: true),
                card: const LivingDetailCardSkeleton(),
              );
            }

            // 2. Erreur (serveur éteint, pas de réseau…) : même template,
            //    la carte explique le problème et propose de réessayer.
            if (snapshot.hasError) {
              return _buildLayout(
                circles: _placeholderCircles(animate: false),
                card: LivingDetailCardSkeleton(
                  message: 'Impossible de joindre le serveur',
                  hint: 'Vérifie ta connexion, puis réessaie.',
                  onRetry: () => setState(_loadLivings),
                ),
              );
            }

            // 3. Données récupérées
            final livings = _livings ?? snapshot.data ?? [];

            if (livings.isEmpty) {
              return _buildLayout(
                circles: const [],
                card: const LivingDetailCardSkeleton(
                  icon: Icons.pets,
                  message: 'Aucun compagnon pour l\'instant',
                  hint: 'Ajoute ton premier avec « Add Pet ».',
                ),
              );
            }

            return _buildLayout(
              circles: [
                for (final living in livings)
                  LivingAvatarItem(
                    living: living,
                    isSelected: living.id == _selectedId,
                    alertColor: _alerts?.statusByLiving[living.id]?.color,
                    onTap: () => _selectLiving(living.id),
                    onLongPress: () => _deleteLiving(living.id, living.name),
                  ),
              ],
              // Glisser la carte : animal suivant / précédent.
              card: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onHorizontalDragStart: (_) => _dragDistance = 0,
                onHorizontalDragUpdate: (d) =>
                    _dragDistance += d.primaryDelta ?? 0,
                onHorizontalDragEnd: _onCardDragEnd,
                child: _buildDetail(),
              ),
            );
          },
        ),
      ),
    );
  }

  /// Mise en page commune à tous les états : en-tête, cercles + "Add Pet",
  /// puis la carte. Tirer vers le bas recharge toujours la liste.
  Widget _buildLayout({required List<Widget> circles, required Widget card}) {
    return RefreshIndicator(
      onRefresh: _refresh,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // En-tête + accès à toutes les photos
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'My Pets',
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      color: _textDark,
                    ),
                  ),
                ),
                AlertBell(summary: _alerts, onPressed: _openAlerts),
                IconButton(
                  tooltip: 'All photos',
                  onPressed: _openAllPhotos,
                  icon: const Icon(
                    Icons.photo_library_outlined,
                    color: _textDark,
                  ),
                ),
              ],
            ),

            const SizedBox(height: 16),

            // Hors ligne : on montre les dernières données gardées.
            OfflineBanner(offline: _livingApi.offline, onRetry: _refresh),

            // Cercles (stories)
            SizedBox(
              height: 140,
              child: ListView(
                controller: _circlesController,
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                children: [
                  for (final circle in circles)
                    Padding(
                      padding: const EdgeInsets.only(right: _circleSpacing),
                      child: circle,
                    ),
                  AddLivingAvatar(onTap: _onAddLiving),
                ],
              ),
            ),

            const SizedBox(height: 12),

            // Carte du milieu
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: card,
            ),
          ],
        ),
      ),
    );
  }

  /// 3 cercles fantômes en pointillés.
  List<Widget> _placeholderCircles({required bool animate}) => [
    for (var i = 0; i < 3; i++)
      PlaceholderAvatar(key: ValueKey('placeholder_$i'), animate: animate),
  ];

  Widget _buildDetail() {
    return FutureBuilder<LivingDetail>(
      future: _detailFuture,
      builder: (context, snapshot) {
        final Widget child;
        final waiting = snapshot.connectionState != ConnectionState.done;
        // Si le FutureBuilder montre encore l'ancien living (première image
        // après un changement), on prend la version en cache du nouveau.
        final data = snapshot.data?.id == _selectedId
            ? snapshot.data
            : _detailCache[_selectedId];

        if (!waiting && snapshot.hasError) {
          child = LivingDetailCardSkeleton(
            key: const ValueKey('detail_error'),
            message: 'Impossible de charger le détail',
            hint: 'Vérifie ta connexion, puis réessaie.',
            onRetry: () {
              if (_selectedId != null) _selectLiving(_selectedId!);
            },
          );
        } else if (data != null && data.id == _selectedId) {
          // On garde la carte affichée tant que c'est le même living
          // (ex. juste après une édition) : pas de clignotement.
          final editable = data.isDog || data.isPlant;
          child = Column(
            key: ValueKey('detail_${data.id}'),
            children: [
              LivingDetailCard(
                living: data,
                onEdit: editable ? () => _openEdit(data) : null,
              ),
              // Rubrique suivi du poids (animaux uniquement).
              if (data.isDog) ...[
                const SizedBox(height: 12),
                WeightSection(
                  livingId: data.id,
                  api: _livingApi,
                  currentWeight: data.weight,
                  refreshToken: _weightRefresh,
                  cache: _weightCache,
                  onTap: () => _openWeight(data),
                ),
                const SizedBox(height: 10),
                HealthSection(
                  livingId: data.id,
                  api: _livingApi,
                  refreshToken: _healthRefresh,
                  cache: _healthCache,
                  onTap: () => _openHealth(data),
                ),
              ],
              // Arrosage (plantes uniquement).
              if (data.isPlant) ...[
                const SizedBox(height: 12),
                WateringSection(
                  livingId: data.id,
                  api: _livingApi,
                  frequencyDays: data.wateringFrequencyDays,
                  refreshToken: _wateringRefresh,
                  cache: _wateringCache,
                  onTap: () => _openWatering(data),
                  onWater: () => _waterNow(data),
                ),
              ],
              // Dépenses (chiens et plantes).
              const SizedBox(height: 10),
              ExpenseSection(
                livingId: data.id,
                api: _livingApi,
                refreshToken: _expenseRefresh,
                cache: _expenseCache,
                onTap: () => _openExpenses(data.id),
              ),
              // Journal des préférences (chiens et plantes).
              const SizedBox(height: 10),
              FavoriteSection(
                livingId: data.id,
                api: _livingApi,
                refreshToken: _favoriteRefresh,
                cache: _favoriteCache,
                onTap: () => _openFavorites(data),
              ),
              // Galerie photo (chiens et plantes).
              const SizedBox(height: 10),
              GallerySection(
                livingId: data.id,
                api: _livingApi,
                refreshToken: _galleryRefresh,
                cache: _galleryCache,
                onTap: () => _openGallery(data),
              ),
            ],
          );
        } else {
          child = const LivingDetailCardSkeleton(
            key: ValueKey('detail_loading'),
          );
        }

        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 250),
          child: child,
        );
      },
    );
  }
}
