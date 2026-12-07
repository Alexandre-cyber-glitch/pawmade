import 'package:flutter/material.dart';

import '../../../core/api_exception.dart';
import '../../../core/theme/paw_colors.dart';
import '../../../core/widgets/safe_network_image.dart';
import '../models/favorite.dart';
import '../models/living_labels.dart';
import '../service/living_api.dart';
import '../widgets/common/paw_widgets.dart';
import '../widgets/edit/edit_form_fields.dart'
    show SectionLabel, formatDisplayDate;
import '../widgets/favorites/favorite_sheet.dart';
import 'gallery_screen.dart' show PickImages, pickManyFromGallery;

/// Ouvre le journal des préférences d'un living.
/// [onChanged] : une entrée a été ajoutée, modifiée ou supprimée.
Future<void> openFavoritesScreen(
  BuildContext context, {
  required LivingApi api,
  required int livingId,
  required String livingName,
  VoidCallback? onChanged,
  PickImages pickImages = pickManyFromGallery,
}) {
  return Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => FavoritesScreen(
        api: api,
        livingId: livingId,
        livingName: livingName,
        onChanged: onChanged,
        pickImages: pickImages,
      ),
    ),
  );
}

/// "today", "yesterday", "3 days ago", sinon la date.
String relativeDay(DateTime day, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final today = DateTime(n.year, n.month, n.day);
  final d = DateTime(day.year, day.month, day.day);
  final diff = today.difference(d).inDays;
  if (diff <= 0) return 'today';
  if (diff == 1) return 'yesterday';
  if (diff < 7) return '$diff days ago';
  return formatDisplayDate(day);
}

class FavoritesScreen extends StatefulWidget {
  final LivingApi api;
  final int livingId;
  final String livingName;
  final VoidCallback? onChanged;
  final PickImages pickImages;

  const FavoritesScreen({
    super.key,
    required this.api,
    required this.livingId,
    required this.livingName,
    this.onChanged,
    this.pickImages = pickManyFromGallery,
  });

  @override
  State<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends State<FavoritesScreen> {
  /// null = toutes les catégories.
  FavoriteCategory? _category;
  late Future<FavoriteJournal> _future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _future = widget.api.findFavorites(widget.livingId);
    _future.ignore();
  }

  Future<void> _refresh() async {
    setState(_load);
    try {
      await _future;
    } catch (_) {}
  }

  void _changed() {
    widget.onChanged?.call();
    if (mounted) _refresh();
  }

  Future<void> _openSheet({
    FavoriteEntry? existing,
    FavoriteSentiment? sentiment,
  }) async {
    final saved = await showFavoriteSheet(
      context,
      api: widget.api,
      livingId: widget.livingId,
      existing: existing,
      category: _category,
      sentiment: sentiment,
      pickImages: widget.pickImages,
    );
    if (saved == null || !mounted) return;
    _changed();
    showPawSnackBar(
      context,
      existing == null ? '${saved.title} added' : '${saved.title} updated',
    );
  }

  Future<void> _delete(FavoriteEntry entry) async {
    try {
      await widget.api.deleteFavorite(widget.livingId, entry.id);
      _changed();
    } on ApiException catch (e) {
      if (mounted) showPawSnackBar(context, e.message);
      _refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PawColors.cream,
      appBar: AppBar(
        backgroundColor: PawColors.cream,
        surfaceTintColor: Colors.transparent,
        foregroundColor: PawColors.textDark,
        title: Text(
          '${widget.livingName}\'s favorites',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const ValueKey('favorite_add'),
        onPressed: () => _openSheet(),
        backgroundColor: PawColors.caramel,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text(
          'New entry',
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
          _buildFilters(),
          Expanded(
            child: FutureBuilder<FavoriteJournal>(
              future: _future,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(
                    child: CircularProgressIndicator(color: PawColors.caramel),
                  );
                }
                if (snapshot.hasError) {
                  final error = snapshot.error;
                  return PawMessage(
                    icon: Icons.cloud_off_rounded,
                    title: 'Cannot load the journal',
                    text: error is ApiException
                        ? error.message
                        : 'Check your connection.',
                    action: PawRetryButton(onPressed: () => setState(_load)),
                  );
                }
                final journal = snapshot.data!;
                return RefreshIndicator(
                  onRefresh: _refresh,
                  color: PawColors.caramel,
                  child: _category == null
                      ? _buildAll(journal)
                      : _buildCategory(journal, _category!),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilters() {
    Widget chip(String label, FavoriteCategory? c) {
      final selected = _category == c;
      final color = c?.color ?? PawColors.caramel;
      return Padding(
        padding: const EdgeInsets.only(right: 6),
        child: ChoiceChip(
          key: ValueKey('favorite_filter_${c?.apiName ?? 'all'}'),
          avatar: c == null ? null : Icon(c.icon, size: 17, color: c.color),
          label: Text(label),
          selected: selected,
          onSelected: (_) => setState(() => _category = c),
          selectedColor: color.withValues(alpha: 0.16),
          backgroundColor: Colors.white,
          showCheckmark: false,
          side: BorderSide(color: selected ? color : PawColors.border),
          labelStyle: TextStyle(
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: PawColors.textDark,
          ),
        ),
      );
    }

    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          chip('All', null),
          for (final c in FavoriteCategory.values) chip(c.label, c),
        ],
      ),
    );
  }

  // ---------- Toutes les catégories ----------

  Widget _buildAll(FavoriteJournal journal) {
    if (journal.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          const SizedBox(height: 60),
          PawMessage(
            icon: Icons.favorite_border,
            title: 'Start ${widget.livingName}\'s journal',
            text:
                'Note a favorite toy, a treat, a place… or what '
                '${widget.livingName} can\'t stand. Watch it change over time.',
          ),
        ],
      );
    }
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 100),
      children: [
        if (journal.current.isNotEmpty) ...[
          const SectionLabel('Right now'),
          SizedBox(
            height: 132,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: journal.current.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (_, i) {
                final r = journal.current[i];
                return _CurrentCard(
                  key: ValueKey('favorite_current_${r.category.apiName}'),
                  reign: r,
                  onTap: () => setState(() => _category = r.category),
                );
              },
            ),
          ),
        ],
        if (journal.dislikes.isNotEmpty) ...[
          const SectionLabel('Dislikes'),
          _DislikesCard(dislikes: journal.dislikes),
        ],
        ..._entryList(journal.entries),
      ],
    );
  }

  // ---------- Une catégorie ----------

  Widget _buildCategory(FavoriteJournal journal, FavoriteCategory c) {
    final current = journal.currentOf(c);
    final reigns = journal.reignsOf(c);
    final dislikes = journal.dislikesOf(c);
    final entries = journal.entriesOf(c);
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 100),
      children: [
        _HeroCard(category: c, current: current),
        if (reigns.length > 1) ...[
          const SectionLabel('How it changed'),
          PawCard(
            child: _ReignTimeline(category: c, reigns: reigns),
          ),
        ] else if (reigns.length == 1) ...[
          const SizedBox(height: 8),
          Text(
            'Add a new favorite ${c.label.toLowerCase()} when it changes '
            'to see how it evolves.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600),
          ),
        ],
        if (dislikes.isNotEmpty) ...[
          const SectionLabel('Dislikes'),
          _DislikesCard(dislikes: dislikes),
        ],
        if (entries.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 24),
            child: Text(
              'No ${c.label.toLowerCase()} entry yet.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey.shade600),
            ),
          )
        else
          ..._entryList(entries),
      ],
    );
  }

  /// Entrées regroupées par mois, plus récentes d'abord.
  List<Widget> _entryList(List<FavoriteEntry> entries) {
    final widgets = <Widget>[];
    DateTime? month;
    for (final e in entries) {
      final m = DateTime(e.notedOn.year, e.notedOn.month);
      if (m != month) {
        month = m;
        widgets.add(SectionLabel(formatMonthYear(m)));
      }
      widgets.add(
        _EntryCard(
          key: ValueKey('favorite_entry_${e.id}'),
          entry: e,
          onTap: () => _openSheet(existing: e),
          confirmDelete: () => confirmDelete(
            context,
            title: 'Delete this entry?',
            content: '${e.title} · its photos stay in the gallery.',
          ),
          onDeleted: () => _delete(e),
        ),
      );
    }
    if (entries.isNotEmpty) {
      widgets.add(
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            'Tap an entry to edit it · swipe left to delete.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
          ),
        ),
      );
    }
    return widgets;
  }
}

/// Petite pastille ronde de catégorie.
class _CategoryDot extends StatelessWidget {
  final FavoriteCategory category;
  final double size;

  const _CategoryDot(this.category, {this.size = 34});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: category.color.withValues(alpha: 0.14),
        shape: BoxShape.circle,
      ),
      child: Icon(category.icon, size: size * 0.52, color: category.color),
    );
  }
}

/// Carte "Right now" : la préférée actuelle d'une catégorie.
class _CurrentCard extends StatelessWidget {
  final FavoriteReign reign;
  final VoidCallback onTap;

  const _CurrentCard({super.key, required this.reign, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = reign.category;
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: SizedBox(
          width: 128,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (reign.photoUrl != null)
                  ClipOval(
                    child: SizedBox(
                      width: 34,
                      height: 34,
                      child: SafeNetworkImage(
                        urls: [reign.photoUrl],
                        fallback: _CategoryDot(c),
                      ),
                    ),
                  )
                else
                  _CategoryDot(c),
                const Spacer(),
                Text(
                  reign.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: PawColors.textDark,
                  ),
                ),
                Text(
                  '${c.label} · ${formatDuration(reign.days)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "Favorite toy right now : Squeaky duck, since 25 Nov · 12 days".
class _HeroCard extends StatelessWidget {
  final FavoriteCategory category;
  final FavoriteReign? current;

  const _HeroCard({required this.category, this.current});

  @override
  Widget build(BuildContext context) {
    final r = current;
    final c = category;
    return Container(
      key: const ValueKey('favorite_hero'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          if (r?.photoUrl != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: SizedBox(
                width: 64,
                height: 64,
                child: SafeNetworkImage(
                  urls: [r!.photoUrl],
                  fallback: _CategoryDot(c, size: 64),
                ),
              ),
            )
          else
            _CategoryDot(c, size: 52),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Favorite ${c.label.toLowerCase()} right now',
                  style: TextStyle(fontSize: 12.5, color: Colors.grey.shade700),
                ),
                Text(
                  r?.title ?? 'Not noted yet',
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: PawColors.textDark,
                  ),
                ),
                if (r != null)
                  Text(
                    'since ${formatDisplayDate(r.since)} · '
                    '${formatDuration(r.days)}',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: Colors.grey.shade700,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Frise (chaque préférée occupe sa durée) + liste des périodes.
class _ReignTimeline extends StatelessWidget {
  final FavoriteCategory category;

  /// Plus récente d'abord.
  final List<FavoriteReign> reigns;

  const _ReignTimeline({required this.category, required this.reigns});

  @override
  Widget build(BuildContext context) {
    final oldestFirst = reigns.reversed.toList();
    final n = oldestFirst.length;
    final first = oldestFirst.first.since;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          key: const ValueKey('favorite_timeline'),
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            height: 22,
            child: Row(
              children: [
                for (var i = 0; i < n; i++)
                  Expanded(
                    flex: oldestFirst[i].days < 1 ? 1 : oldestFirst[i].days,
                    child: Tooltip(
                      message: oldestFirst[i].title,
                      child: Container(
                        margin: EdgeInsets.only(right: i == n - 1 ? 0 : 2),
                        // Plus récente = plus foncée.
                        color: category.color.withValues(
                          alpha: 0.3 + 0.7 * (i + 1) / n,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Text(
              formatMonthYear(first),
              style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
            ),
            const Spacer(),
            Text(
              'now',
              style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
            ),
          ],
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < reigns.length; i++)
          _ReignRow(
            reign: reigns[i],
            color: category.color,
            isFirstEver: i == reigns.length - 1,
            isLast: i == reigns.length - 1,
          ),
      ],
    );
  }
}

class _ReignRow extends StatelessWidget {
  final FavoriteReign reign;
  final Color color;
  final bool isFirstEver;
  final bool isLast;

  const _ReignRow({
    required this.reign,
    required this.color,
    required this.isFirstEver,
    required this.isLast,
  });

  @override
  Widget build(BuildContext context) {
    final until = reign.until;
    final period = until == null
        ? '${formatDisplayDate(reign.since)} → today'
        : '${formatDisplayDate(reign.since)} → ${formatDisplayDate(until)}';
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 18,
            child: Column(
              children: [
                const SizedBox(height: 4),
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: reign.isCurrent ? color : Colors.white,
                    border: Border.all(color: color, width: 2),
                    shape: BoxShape.circle,
                  ),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2,
                      color: color.withValues(alpha: 0.35),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    reign.isCurrent ? '${reign.title} · now' : reign.title,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: PawColors.textDark,
                    ),
                  ),
                  Text(
                    '$period · ${formatDuration(reign.days)}'
                    '${isFirstEver ? ' · first one' : ''}',
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Ce qu'il déteste, en pastilles.
class _DislikesCard extends StatelessWidget {
  final List<FavoriteDislike> dislikes;

  const _DislikesCard({required this.dislikes});

  @override
  Widget build(BuildContext context) {
    return PawCard(
      key: const ValueKey('favorite_dislikes'),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final d in dislikes)
            Chip(
              avatar: Icon(d.category.icon, size: 16, color: d.category.color),
              label: Text(d.title),
              backgroundColor: PawColors.sand,
              side: BorderSide.none,
              visualDensity: VisualDensity.compact,
              labelStyle: const TextStyle(
                fontWeight: FontWeight.w600,
                color: PawColors.textDark,
              ),
            ),
        ],
      ),
    );
  }
}

class _EntryCard extends StatelessWidget {
  final FavoriteEntry entry;
  final VoidCallback onTap;
  final Future<bool> Function() confirmDelete;
  final VoidCallback onDeleted;

  const _EntryCard({
    super.key,
    required this.entry,
    required this.onTap,
    required this.confirmDelete,
    required this.onDeleted,
  });

  @override
  Widget build(BuildContext context) {
    final c = entry.category;
    final s = entry.sentiment;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Dismissible(
        key: ValueKey('dismiss_favorite_${entry.id}'),
        direction: DismissDirection.endToStart,
        confirmDismiss: (_) => confirmDelete(),
        onDismissed: (_) => onDeleted(),
        background: const DeleteSwipeBackground(),
        child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: PawColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      _CategoryDot(c, size: 28),
                      const SizedBox(width: 8),
                      Text(
                        c.label,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: c.color,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Icon(s.icon, size: 15, color: s.color),
                      const Spacer(),
                      Text(
                        relativeDay(entry.notedOn),
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    entry.sentiment == FavoriteSentiment.dislikes
                        ? 'Dislikes: ${entry.title}'
                        : entry.title,
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                      color: PawColors.textDark,
                    ),
                  ),
                  if (entry.note != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        entry.note!,
                        style: TextStyle(
                          fontSize: 13.5,
                          color: Colors.grey.shade800,
                        ),
                      ),
                    ),
                  if (entry.photos.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: SizedBox(
                        height: 72,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: entry.photos.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 6),
                          itemBuilder: (_, i) => ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: SizedBox(
                              width: 96,
                              child: SafeNetworkImage(
                                urls: [entry.photos[i].url],
                                fallback: const ColoredBox(
                                  color: PawColors.sand,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
