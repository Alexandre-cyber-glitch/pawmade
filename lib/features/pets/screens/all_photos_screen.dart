import 'package:flutter/material.dart';

import '../../../core/api_exception.dart';
import '../../../core/theme/paw_colors.dart';
import '../models/gallery_photo.dart';
import '../models/living_summary.dart';
import '../service/living_api.dart';
import '../widgets/common/paw_widgets.dart';
import '../widgets/gallery/photo_grid.dart';
import 'photo_viewer_screen.dart';

/// Ouvre "All photos" : les photos de tous les animaux.
/// [livings] : pour les filtres par animal.
Future<void> openAllPhotosScreen(
  BuildContext context, {
  required LivingApi api,
  required List<LivingSummary> livings,
  VoidCallback? onChanged,
}) {
  return Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) =>
          AllPhotosScreen(api: api, livings: livings, onChanged: onChanged),
    ),
  );
}

class AllPhotosScreen extends StatefulWidget {
  final LivingApi api;
  final List<LivingSummary> livings;
  final VoidCallback? onChanged;

  /// Photos demandées au back à chaque page.
  final int pageSize;

  const AllPhotosScreen({
    super.key,
    required this.api,
    required this.livings,
    this.onChanged,
    this.pageSize = 60,
  });

  @override
  State<AllPhotosScreen> createState() => _AllPhotosScreenState();
}

class _AllPhotosScreenState extends State<AllPhotosScreen> {
  final _scroll = ScrollController();

  // Filtres (null = tous).
  int? _livingId;
  int? _year;
  List<int> _years = const [];

  // Résultats chargés jusqu'ici (pages 0..._page).
  final List<GalleryPhoto> _photos = [];
  int _page = -1;
  int _total = 0;
  bool _hasMore = true;
  bool _loading = false;
  String? _error;

  /// Augmente à chaque changement de filtre : une réponse d'une ancienne
  /// recherche, arrivée en retard, est ignorée.
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _loadYears();
    _loadNextPage();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Près du bas de la grille : on charge la page suivante.
  void _onScroll() {
    if (_scroll.position.extentAfter < 600) _loadNextPage();
  }

  Future<void> _loadYears() async {
    try {
      final years = await widget.api.photoYears();
      if (mounted) setState(() => _years = years);
    } catch (_) {
      // Pas de filtre par année hors ligne sans mémoire : pas grave.
    }
  }

  Future<void> _loadNextPage() async {
    if (_loading || !_hasMore) return;
    final generation = _generation;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await widget.api.searchPhotos(
        livingId: _livingId,
        year: _year,
        page: _page + 1,
        size: widget.pageSize,
      );
      if (!mounted || generation != _generation) return;
      setState(() {
        _photos.addAll(page.photos);
        _page = page.page;
        _total = page.totalElements;
        _hasMore = page.hasMore;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _loading = false;
        _error = e.message;
      });
    }
  }

  /// Nouveau filtre (ou rafraîchissement) : on repart de la première page.
  Future<void> _restart({int? livingId, int? year}) async {
    setState(() {
      _generation++;
      _livingId = livingId;
      _year = year;
      _photos.clear();
      _page = -1;
      _total = 0;
      _hasMore = true;
      _loading = false;
    });
    await _loadNextPage();
  }

  Future<void> _refresh() {
    _loadYears();
    return _restart(livingId: _livingId, year: _year);
  }

  void _open(int index) {
    openPhotoViewer(
      context,
      photos: List.of(_photos),
      initialIndex: index,
      api: widget.api,
      onChanged: () {
        widget.onChanged?.call();
        _refresh();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PawColors.cream,
      appBar: AppBar(
        backgroundColor: PawColors.cream,
        surfaceTintColor: Colors.transparent,
        foregroundColor: PawColors.textDark,
        title: const Text(
          'All photos',
          style: TextStyle(fontWeight: FontWeight.w800),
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
          _buildFilters(),
          Expanded(child: _buildResults()),
        ],
      ),
    );
  }

  Widget _buildFilters() {
    Widget chip(String label, bool selected, VoidCallback onTap, {Key? key}) {
      return Padding(
        padding: const EdgeInsets.only(right: 6),
        child: ChoiceChip(
          key: key,
          label: Text(label),
          selected: selected,
          onSelected: (_) => onTap(),
          selectedColor: PawColors.caramel.withValues(alpha: 0.18),
          backgroundColor: Colors.white,
          showCheckmark: false,
          side: BorderSide(
            color: selected ? PawColors.caramel : PawColors.border,
          ),
          labelStyle: TextStyle(
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: PawColors.textDark,
          ),
        ),
      );
    }

    Widget row(List<Widget> chips) => SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: chips,
      ),
    );

    return Column(
      children: [
        row([
          chip(
            'All pets',
            _livingId == null,
            () => _restart(livingId: null, year: _year),
          ),
          for (final l in widget.livings)
            chip(
              l.name,
              _livingId == l.id,
              () => _restart(livingId: l.id, year: _year),
              key: ValueKey('pet_filter_${l.id}'),
            ),
        ]),
        if (_years.isNotEmpty)
          row([
            chip(
              'All years',
              _year == null,
              () => _restart(livingId: _livingId, year: null),
            ),
            for (final y in _years)
              chip(
                '$y',
                _year == y,
                () => _restart(livingId: _livingId, year: y),
              ),
          ]),
      ],
    );
  }

  Widget _buildResults() {
    if (_photos.isEmpty) {
      if (_loading) {
        return const Center(
          child: CircularProgressIndicator(color: PawColors.caramel),
        );
      }
      if (_error != null) {
        return PawMessage(
          icon: Icons.cloud_off_rounded,
          title: 'Cannot load the photos',
          text: _error!,
          action: PawRetryButton(onPressed: _refresh),
        );
      }
      return RefreshIndicator(
        onRefresh: _refresh,
        color: PawColors.caramel,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            SizedBox(height: 80),
            PawMessage(
              icon: Icons.photo_library_outlined,
              title: 'No photos here',
              text: 'Try another pet or year, or add photos from a pet page.',
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _refresh,
      color: PawColors.caramel,
      child: CustomScrollView(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
            sliver: SliverToBoxAdapter(
              child: Text(
                _total == 1 ? '1 photo' : '$_total photos',
                style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
              ),
            ),
          ),
          for (final sliver in photoGridSlivers(
            photos: _photos,
            onTap: _open,
            showLivingName: _livingId == null,
          ))
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: sliver,
            ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: _loading
                    ? const CircularProgressIndicator(color: PawColors.caramel)
                    : _error != null
                    ? PawRetryButton(onPressed: _loadNextPage)
                    : _hasMore
                    ? TextButton(
                        onPressed: _loadNextPage,
                        child: const Text('Load more'),
                      )
                    : const SizedBox.shrink(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
