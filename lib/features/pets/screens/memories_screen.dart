import 'package:flutter/material.dart';

import '../../../core/api_exception.dart';
import '../../../core/theme/paw_colors.dart';
import '../../../core/widgets/safe_network_image.dart';
import '../models/app_alert.dart' show memoryColor;
import '../models/memory.dart';
import '../service/living_api.dart';
import '../widgets/common/paw_widgets.dart';
import 'photo_viewer_screen.dart';

/// Ouvre "On this day" pour [date]. [onChanged] : une photo a été modifiée
/// depuis la visionneuse (avatar, suppression…), l'accueil doit se rafraîchir.
Future<void> openMemoriesScreen(
  BuildContext context, {
  required LivingApi api,
  required DateTime date,
  VoidCallback? onChanged,
}) {
  return Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) =>
          MemoriesScreen(api: api, date: date, onChanged: onChanged),
    ),
  );
}

/// "Il y a un an aujourd'hui" : pour chaque année passée (la plus récente
/// d'abord), les photos prises ce jour-là et les entrées du journal des
/// préférences, animal par animal.
class MemoriesScreen extends StatefulWidget {
  final LivingApi api;
  final DateTime date;
  final VoidCallback? onChanged;

  const MemoriesScreen({
    super.key,
    required this.api,
    required this.date,
    this.onChanged,
  });

  @override
  State<MemoriesScreen> createState() => _MemoriesScreenState();
}

class _MemoriesScreenState extends State<MemoriesScreen> {
  late Future<MemoryDay> _future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _future = widget.api.findMemories(widget.date);
    _future.ignore();
  }

  Future<void> _refresh() async {
    setState(_load);
    try {
      await _future;
    } catch (_) {}
  }

  void _openPhoto(MemoryLiving living, int index) {
    openPhotoViewer(
      context,
      photos: List.of(living.photos),
      initialIndex: index,
      api: widget.api,
      onChanged: () {
        widget.onChanged?.call();
        if (mounted) _refresh();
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
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'On this day',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            Text(
              formatDayMonth(widget.date),
              style: const TextStyle(fontSize: 13, color: memoryColor),
            ),
          ],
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
            child: FutureBuilder<MemoryDay>(
              future: _future,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(
                    child: CircularProgressIndicator(color: memoryColor),
                  );
                }
                if (snapshot.hasError) {
                  final error = snapshot.error;
                  return PawMessage(
                    icon: Icons.cloud_off_rounded,
                    title: 'Cannot load the memories',
                    text: error is ApiException
                        ? error.message
                        : 'Check your connection.',
                    action: PawRetryButton(onPressed: () => setState(_load)),
                  );
                }
                final day = snapshot.data!;
                return RefreshIndicator(
                  onRefresh: _refresh,
                  color: memoryColor,
                  child: day.isEmpty
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: const [
                            SizedBox(height: 80),
                            PawMessage(
                              icon: Icons.auto_awesome_outlined,
                              title: 'No memories today',
                              text:
                                  'Photos and journal entries from this day '
                                  'will show up here next year.',
                            ),
                          ],
                        )
                      : _buildList(day),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildList(MemoryDay day) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      children: [
        for (final year in day.years) ...[
          Padding(
            key: ValueKey('memory_year_${year.year}'),
            padding: const EdgeInsets.only(top: 18, bottom: 10),
            child: Row(
              children: [
                const Icon(
                  Icons.auto_awesome_outlined,
                  size: 16,
                  color: memoryColor,
                ),
                const SizedBox(width: 8),
                Text(
                  year.label.toUpperCase(),
                  style: const TextStyle(
                    fontSize: 12,
                    letterSpacing: 1.1,
                    fontWeight: FontWeight.w800,
                    color: memoryColor,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  '· ${year.year}',
                  style: TextStyle(
                    fontSize: 12,
                    color: PawColors.textDark.withValues(alpha: 0.5),
                  ),
                ),
              ],
            ),
          ),
          for (final living in year.livings)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _LivingMemoryCard(
                key: ValueKey('memory_${living.livingId}_${year.year}'),
                living: living,
                onOpenPhoto: (i) => _openPhoto(living, i),
              ),
            ),
        ],
      ],
    );
  }
}

class _LivingMemoryCard extends StatelessWidget {
  final MemoryLiving living;
  final void Function(int index) onOpenPhoto;

  const _LivingMemoryCard({
    super.key,
    required this.living,
    required this.onOpenPhoto,
  });

  @override
  Widget build(BuildContext context) {
    return PawCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            living.livingName,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: PawColors.textDark,
            ),
          ),
          if (living.photos.isNotEmpty) ...[
            const SizedBox(height: 10),
            GridView.count(
              crossAxisCount: 3,
              mainAxisSpacing: 6,
              crossAxisSpacing: 6,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                for (var i = 0; i < living.photos.length; i++)
                  GestureDetector(
                    key: ValueKey('memory_photo_${living.photos[i].id}'),
                    onTap: () => onOpenPhoto(i),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: SafeNetworkImage(
                        urls: [living.photos[i].url],
                        fallback: const ColoredBox(
                          color: PawColors.sand,
                          child: Icon(Icons.photo, color: PawColors.caramel),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
          for (final entry in living.entries) ...[
            const SizedBox(height: 10),
            _EntryRow(key: ValueKey('memory_entry_${entry.id}'), entry: entry),
          ],
        ],
      ),
    );
  }
}

/// "Loves · Toy — Squeaky duck", la note et les photos de l'entrée.
class _EntryRow extends StatelessWidget {
  final MemoryEntry entry;

  const _EntryRow({super.key, required this.entry});

  @override
  Widget build(BuildContext context) {
    final category = entry.category;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: category.color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(category.icon, color: category.color, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      entry.sentiment.icon,
                      size: 13,
                      color: entry.sentiment.color,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '${entry.sentiment.label} · ${category.label}',
                      style: TextStyle(
                        fontSize: 12,
                        color: entry.sentiment.color,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                Text(
                  entry.title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: PawColors.textDark,
                  ),
                ),
                if (entry.note != null)
                  Text(
                    entry.note!,
                    style: TextStyle(
                      fontSize: 13,
                      color: PawColors.textDark.withValues(alpha: 0.7),
                    ),
                  ),
                if (entry.photoUrls.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  SizedBox(
                    height: 48,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: entry.photoUrls.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 6),
                      itemBuilder: (_, i) => ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: SizedBox(
                          width: 48,
                          child: SafeNetworkImage(
                            urls: [entry.photoUrls[i]],
                            fallback: const ColoredBox(color: PawColors.sand),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
