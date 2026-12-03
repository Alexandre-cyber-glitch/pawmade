import 'package:flutter/material.dart';

import '../../../core/api_exception.dart';
import '../../../core/theme/paw_colors.dart';
import '../models/living_detail.dart';
import '../models/living_labels.dart';
import '../models/weight_entry.dart';
import '../service/living_api.dart';
import '../widgets/edit/edit_form_fields.dart'
    show SectionLabel, formatDisplayDate;
import '../widgets/weight/add_weight_sheet.dart';
import '../widgets/weight/weight_chart.dart';

/// Ouvre l'écran de suivi du poids. [onChanged] est appelé après chaque
/// ajout / suppression (le poids de la carte a peut-être changé).
Future<void> openWeightScreen(
  BuildContext context, {
  required LivingDetail living,
  required LivingApi api,
  VoidCallback? onChanged,
}) {
  return Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) =>
          WeightScreen(living: living, api: api, onChanged: onChanged),
    ),
  );
}

class WeightScreen extends StatefulWidget {
  final LivingDetail living;
  final LivingApi api;
  final VoidCallback? onChanged;

  const WeightScreen({
    super.key,
    required this.living,
    required this.api,
    this.onChanged,
  });

  @override
  State<WeightScreen> createState() => _WeightScreenState();
}

class _WeightScreenState extends State<WeightScreen> {
  late Future<List<WeightEntry>> _future;

  /// Dernière liste reçue (ancienne -> récente).
  List<WeightEntry> _entries = const [];

  WeightPeriod _period = WeightPeriod.all;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _future = widget.api.findWeights(widget.living.id).then((entries) {
      _entries = entries;
      return entries;
    });
    _future.ignore(); // l'erreur est affichée par le FutureBuilder
  }

  Future<void> _refresh() async {
    setState(_load);
    try {
      await _future;
    } catch (_) {}
  }

  Future<void> _add() async {
    final entry = await showAddWeightSheet(
      context,
      api: widget.api,
      livingId: widget.living.id,
      lastWeight: _entries.isEmpty
          ? widget.living.weight
          : _entries.last.weight,
    );
    if (entry == null || !mounted) return;
    widget.onChanged?.call();
    await _refresh();
    if (!mounted) return;
    _snack('${formatKg(entry.weight)} saved');
  }

  Future<bool> _confirmDelete(WeightEntry entry) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: PawColors.cream,
        title: const Text('Delete this weigh-in?'),
        content: Text(
          '${formatKg(entry.weight)} on ${formatDisplayDate(entry.measuredOn)}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(foregroundColor: PawColors.error),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    return ok ?? false;
  }

  Future<void> _delete(WeightEntry entry) async {
    // Retiré tout de suite de l'écran ; remis si le back refuse.
    final before = _entries;
    setState(() {
      _entries = [
        for (final e in _entries)
          if (e.id != entry.id) e,
      ];
      _future = Future.value(_entries);
    });
    try {
      await widget.api.deleteWeight(widget.living.id, entry.id);
      widget.onChanged?.call();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _entries = before;
        _future = Future.value(before);
      });
      _snack(e.message);
    }
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        backgroundColor: PawColors.textDark,
        duration: const Duration(seconds: 2),
      ),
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
        title: Text(
          '${widget.living.name} · Weight',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        backgroundColor: PawColors.caramel,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text(
          'Add weigh-in',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: FutureBuilder<List<WeightEntry>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(
              child: CircularProgressIndicator(color: PawColors.caramel),
            );
          }
          if (snapshot.hasError) {
            final error = snapshot.error;
            return _Message(
              icon: Icons.cloud_off_rounded,
              title: 'Cannot load the weigh-ins',
              text: error is ApiException
                  ? error.message
                  : 'Check your connection.',
              action: FilledButton.icon(
                onPressed: () => setState(_load),
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('Réessayer'),
                style: FilledButton.styleFrom(
                  backgroundColor: PawColors.caramel,
                ),
              ),
            );
          }
          return RefreshIndicator(
            onRefresh: _refresh,
            color: PawColors.caramel,
            child: _entries.isEmpty ? _buildEmpty() : _buildContent(),
          );
        },
      ),
    );
  }

  Widget _buildEmpty() {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: const [
        SizedBox(height: 80),
        _Message(
          icon: Icons.monitor_weight_outlined,
          title: 'No weigh-ins yet',
          text: 'Add the first one with the button below.',
        ),
      ],
    );
  }

  Widget _buildContent() {
    final latest = _entries.last;
    final change = weightChange(_entries);
    final visible = entriesInPeriod(_entries, _period);
    final newestFirst = _entries.reversed.toList();

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 100),
      children: [
        // ---------- Poids actuel ----------
        _Card(
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Current weight',
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.grey.shade600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      formatKg(latest.weight),
                      key: const ValueKey('current_weight'),
                      style: const TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w800,
                        color: PawColors.textDark,
                      ),
                    ),
                    Text(
                      formatDisplayDate(latest.measuredOn),
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
              if (change != null) _DeltaChip(delta: change),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // ---------- Graphique ----------
        _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                children: [
                  for (final p in WeightPeriod.values)
                    ChoiceChip(
                      label: Text(p.label),
                      selected: _period == p,
                      onSelected: (_) => setState(() => _period = p),
                      selectedColor: PawColors.caramel.withValues(alpha: 0.18),
                      backgroundColor: Colors.white,
                      side: BorderSide(
                        color: _period == p
                            ? PawColors.caramel
                            : PawColors.border,
                      ),
                      showCheckmark: false,
                      labelStyle: TextStyle(
                        fontWeight: _period == p
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: PawColors.textDark,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              if (visible.isEmpty)
                SizedBox(
                  height: 160,
                  child: Center(
                    child: Text(
                      'No weigh-ins in this period',
                      style: TextStyle(color: Colors.grey.shade600),
                    ),
                  ),
                )
              else
                WeightChart(entries: visible),
            ],
          ),
        ),

        // ---------- Historique ----------
        const SectionLabel('History'),
        for (final (i, entry) in newestFirst.indexed)
          _HistoryTile(
            key: ValueKey('weight_${entry.id}'),
            entry: entry,
            // L'écart avec la pesée précédente (plus ancienne).
            previous: i + 1 < newestFirst.length ? newestFirst[i + 1] : null,
            confirmDelete: () => _confirmDelete(entry),
            onDeleted: () => _delete(entry),
          ),
        if (_entries.length > 1)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Swipe a weigh-in to the left to delete it.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
            ),
          ),
      ],
    );
  }
}

class _HistoryTile extends StatelessWidget {
  final WeightEntry entry;
  final WeightEntry? previous;
  final Future<bool> Function() confirmDelete;
  final VoidCallback onDeleted;

  const _HistoryTile({
    super.key,
    required this.entry,
    required this.previous,
    required this.confirmDelete,
    required this.onDeleted,
  });

  @override
  Widget build(BuildContext context) {
    final prev = previous;
    final delta = prev == null
        ? null
        : ((entry.weight - prev.weight) * 100).roundToDouble() / 100;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Dismissible(
        key: ValueKey('dismiss_${entry.id}'),
        direction: DismissDirection.endToStart,
        confirmDismiss: (_) => confirmDelete(),
        onDismissed: (_) => onDeleted(),
        background: Container(
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.only(right: 20),
          decoration: BoxDecoration(
            color: PawColors.error.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(16),
          ),
          child: const Icon(Icons.delete_outline, color: PawColors.error),
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: PawColors.border),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      formatDisplayDate(entry.measuredOn),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: PawColors.textDark,
                      ),
                    ),
                    if (entry.note != null)
                      Text(
                        entry.note!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: Colors.grey.shade600,
                        ),
                      ),
                  ],
                ),
              ),
              if (delta != null) ...[
                _DeltaChip(delta: delta, small: true),
                const SizedBox(width: 10),
              ],
              Text(
                formatKg(entry.weight),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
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

/// "+0.8 kg" (vert-caramel), "−0.4 kg" (bleu), "±0 kg" (gris).
class _DeltaChip extends StatelessWidget {
  final double delta;
  final bool small;

  const _DeltaChip({required this.delta, this.small = false});

  @override
  Widget build(BuildContext context) {
    final color = delta.abs() < 0.005
        ? Colors.grey.shade600
        : delta > 0
        ? PawColors.caramel
        : PawColors.male;
    final icon = delta.abs() < 0.005
        ? Icons.trending_flat
        : delta > 0
        ? Icons.trending_up
        : Icons.trending_down;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: small ? 8 : 10,
        vertical: small ? 3 : 6,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: small ? 14 : 16, color: color),
          const SizedBox(width: 4),
          Text(
            formatKgDelta(delta),
            style: TextStyle(
              fontSize: small ? 12 : 13.5,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _Card extends StatelessWidget {
  final Widget child;

  const _Card({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _Message extends StatelessWidget {
  final IconData icon;
  final String title;
  final String text;
  final Widget? action;

  const _Message({
    required this.icon,
    required this.title,
    required this.text,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: PawColors.caramel),
            const SizedBox(height: 10),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: PawColors.textDark,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey.shade600),
            ),
            if (action != null) ...[const SizedBox(height: 14), action!],
          ],
        ),
      ),
    );
  }
}
