import 'package:flutter/material.dart';

import '../../../core/api_exception.dart';
import '../../../core/theme/paw_colors.dart';
import '../models/health_event.dart';
import '../models/living_detail.dart';
import '../service/living_api.dart';
import '../widgets/common/paw_widgets.dart';
import '../widgets/edit/edit_form_fields.dart'
    show SectionLabel, formatDisplayDate;
import '../widgets/health/health_event_sheet.dart';

/// Ouvre le carnet de santé. [onChanged] est appelé après chaque
/// ajout / modification / suppression (pour rafraîchir la rubrique).
Future<void> openHealthScreen(
  BuildContext context, {
  required LivingDetail living,
  required LivingApi api,
  VoidCallback? onChanged,
}) {
  return Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) =>
          HealthScreen(living: living, api: api, onChanged: onChanged),
    ),
  );
}

class HealthScreen extends StatefulWidget {
  final LivingDetail living;
  final LivingApi api;
  final VoidCallback? onChanged;

  const HealthScreen({
    super.key,
    required this.living,
    required this.api,
    this.onChanged,
  });

  @override
  State<HealthScreen> createState() => _HealthScreenState();
}

class _HealthScreenState extends State<HealthScreen> {
  late Future<HealthSummary> _future;
  HealthSummary _summary = HealthSummary.empty;

  int get _livingId => widget.living.id;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _future = widget.api.findHealth(_livingId).then((summary) {
      _summary = summary;
      return summary;
    });
    _future.ignore(); // l'erreur est affichée par le FutureBuilder
  }

  Future<void> _refresh() async {
    setState(_load);
    try {
      await _future;
    } catch (_) {}
  }

  /// Ouvre le bloc (nouveau soin, renouvellement d'un rappel ou édition),
  /// puis recharge : les rappels sont recalculés par le back.
  Future<void> _openSheet({HealthEvent? existing, UpcomingCare? renew}) async {
    final saved = await showHealthEventSheet(
      context,
      api: widget.api,
      livingId: _livingId,
      existing: existing,
      renew: renew,
    );
    if (saved == null || !mounted) return;
    widget.onChanged?.call();
    await _refresh();
    if (!mounted) return;
    showPawSnackBar(
      context,
      existing == null ? '${saved.title} saved' : '${saved.title} updated',
    );
  }

  Future<void> _delete(HealthEvent event) async {
    // Retiré tout de suite de l'écran ; rechargé ensuite (rappels recalculés).
    final before = _summary;
    setState(() {
      _summary = HealthSummary(
        upcoming: [
          for (final u in _summary.upcoming)
            if (u.eventId != event.id) u,
        ],
        history: [
          for (final e in _summary.history)
            if (e.id != event.id) e,
        ],
      );
      _future = Future.value(_summary);
    });
    try {
      await widget.api.deleteHealthEvent(_livingId, event.id);
      widget.onChanged?.call();
      // Le rappel d'un soin plus ancien du même type peut redevenir actif.
      await _refresh();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _summary = before;
        _future = Future.value(before);
      });
      showPawSnackBar(context, e.message);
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
          '${widget.living.name} · Health',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openSheet(),
        backgroundColor: PawColors.caramel,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text(
          'Add care',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: Column(
        children: [
          // Hors ligne : dernières données gardées sur le téléphone.
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
            child: OfflineBanner(
              offline: widget.api.offline,
              onRetry: _refresh,
            ),
          ),
          Expanded(
            child: FutureBuilder<HealthSummary>(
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
                    title: 'Cannot load the health record',
                    text: error is ApiException
                        ? error.message
                        : 'Check your connection.',
                    action: PawRetryButton(onPressed: () => setState(_load)),
                  );
                }
                return RefreshIndicator(
                  onRefresh: _refresh,
                  color: PawColors.caramel,
                  child: _summary.history.isEmpty
                      ? _buildEmpty()
                      : _buildContent(),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmpty() {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: const [
        SizedBox(height: 80),
        PawMessage(
          icon: Icons.health_and_safety_outlined,
          title: 'No care recorded yet',
          text:
              'Add vaccines, dewormers, flea treatments or vet visits: '
              'reminders are suggested automatically.',
        ),
      ],
    );
  }

  Widget _buildContent() {
    final upcoming = _summary.upcoming;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 100),
      children: [
        // ---------- Rappels ----------
        const SectionLabel('Upcoming'),
        if (upcoming.isEmpty)
          PawCard(
            child: Row(
              children: [
                const Icon(
                  Icons.check_circle_outline,
                  color: Color(0xFF5E9E6E),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'No reminder planned.',
                    style: TextStyle(color: Colors.grey.shade700),
                  ),
                ),
              ],
            ),
          )
        else
          for (final care in upcoming)
            _UpcomingTile(
              key: ValueKey('upcoming_${care.eventId}'),
              care: care,
              onTap: () => _openSheet(renew: care),
            ),

        // ---------- Historique ----------
        const SectionLabel('History'),
        for (final event in _summary.history)
          _HistoryTile(
            key: ValueKey('health_${event.id}'),
            event: event,
            onTap: () => _openSheet(existing: event),
            confirmDelete: () => confirmDelete(
              context,
              title: 'Delete this care?',
              content: '${event.title} on ${formatDisplayDate(event.doneOn)}',
            ),
            onDeleted: () => _delete(event),
          ),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            'Tap a reminder to mark it as done · '
            'tap a care to edit it · swipe left to delete.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
          ),
        ),
      ],
    );
  }
}

/// Rappel : couleur selon l'urgence (rouge en retard, caramel bientôt).
class _UpcomingTile extends StatelessWidget {
  final UpcomingCare care;
  final VoidCallback onTap;

  const _UpcomingTile({super.key, required this.care, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final color = dueStatusColor(dueStatusOf(care.dueOn));
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: color.withValues(alpha: 0.5)),
            ),
            child: Row(
              children: [
                _TypeIcon(type: care.type),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        care.title,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: PawColors.textDark,
                        ),
                      ),
                      Text(
                        formatDisplayDate(care.dueOn),
                        style: TextStyle(
                          fontSize: 12.5,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    dueLabel(care.dueOn),
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: color,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HistoryTile extends StatelessWidget {
  final HealthEvent event;
  final VoidCallback onTap;
  final Future<bool> Function() confirmDelete;
  final VoidCallback onDeleted;

  const _HistoryTile({
    super.key,
    required this.event,
    required this.onTap,
    required this.confirmDelete,
    required this.onDeleted,
  });

  @override
  Widget build(BuildContext context) {
    final next = event.nextDueOn;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Dismissible(
        key: ValueKey('dismiss_health_${event.id}'),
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
              padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: PawColors.border),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _TypeIcon(type: event.type),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          event.title,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: PawColors.textDark,
                          ),
                        ),
                        Text(
                          next == null
                              ? formatDisplayDate(event.doneOn)
                              : '${formatDisplayDate(event.doneOn)}'
                                    '  →  next ${formatDisplayDate(next)}',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: Colors.grey.shade600,
                          ),
                        ),
                        if (event.note != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              event.note!,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontStyle: FontStyle.italic,
                                color: Colors.grey.shade600,
                              ),
                            ),
                          ),
                      ],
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

class _TypeIcon extends StatelessWidget {
  final HealthCareType type;

  const _TypeIcon({required this.type});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: type.color.withValues(alpha: 0.14),
        shape: BoxShape.circle,
      ),
      child: Icon(type.icon, size: 20, color: type.color),
    );
  }
}
