import 'package:flutter/material.dart';

import '../../../core/api_exception.dart';
import '../../../core/theme/paw_colors.dart';
import '../models/health_event.dart' show dueLabel, dueStatusOf, dueStatusColor;
import '../models/living_detail.dart';
import '../models/watering.dart';
import '../service/living_api.dart';
import '../widgets/common/paw_widgets.dart';
import '../widgets/edit/edit_form_fields.dart'
    show SectionLabel, formatDisplayDate;
import '../widgets/watering/water_now.dart';

/// Ouvre l'historique d'arrosage d'une plante. [onChanged] : un arrosage
/// a été ajouté ou supprimé (rubrique et alertes à rafraîchir).
Future<void> openWateringScreen(
  BuildContext context, {
  required LivingDetail living,
  required LivingApi api,
  VoidCallback? onChanged,
}) {
  return Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) =>
          WateringScreen(living: living, api: api, onChanged: onChanged),
    ),
  );
}

class WateringScreen extends StatefulWidget {
  final LivingDetail living;
  final LivingApi api;
  final VoidCallback? onChanged;

  const WateringScreen({
    super.key,
    required this.living,
    required this.api,
    this.onChanged,
  });

  @override
  State<WateringScreen> createState() => _WateringScreenState();
}

class _WateringScreenState extends State<WateringScreen> {
  late Future<WateringHistory> _future;
  WateringHistory _history = WateringHistory.empty;

  int get _livingId => widget.living.id;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _future = widget.api.findWaterings(_livingId).then((h) => _history = h);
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

  Future<void> _waterToday() => waterNow(
    context,
    api: widget.api,
    livingId: _livingId,
    name: widget.living.name,
    onChanged: _changed,
  );

  /// Arrosage oublié de noter : on choisit la date.
  Future<void> _addPast() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final date = await showDatePicker(
      context: context,
      initialDate: today.subtract(const Duration(days: 1)),
      firstDate: DateTime(today.year - 2),
      lastDate: today,
      helpText: 'Watered on',
    );
    if (date == null || !mounted) return;
    try {
      await widget.api.addWatering(_livingId, date);
      _changed();
    } on ApiException catch (e) {
      if (mounted) showPawSnackBar(context, e.message);
    }
  }

  Future<void> _delete(Watering watering) async {
    try {
      await widget.api.deleteWatering(_livingId, watering.id);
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
          '${widget.living.name} · Watering',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            tooltip: 'Add a past watering',
            onPressed: _addPast,
            icon: const Icon(Icons.edit_calendar_outlined),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _waterToday,
        backgroundColor: PawColors.male,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.water_drop),
        label: const Text(
          'Watered today',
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
            child: FutureBuilder<WateringHistory>(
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
                    title: 'Cannot load the waterings',
                    text: error is ApiException
                        ? error.message
                        : 'Check your connection.',
                    action: PawRetryButton(onPressed: () => setState(_load)),
                  );
                }
                return RefreshIndicator(
                  onRefresh: _refresh,
                  color: PawColors.caramel,
                  child: _buildContent(),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContent() {
    final next = _history.nextDueOn;
    final frequency = _history.frequencyDays;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 100),
      children: [
        PawCard(
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Next watering',
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.grey.shade600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      next == null
                          ? 'Not planned'
                          : _history.lastWateredOn == null
                          ? 'Today (not tracked yet)'
                          : dueLabel(next),
                      key: const ValueKey('next_watering'),
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: next == null
                            ? PawColors.textDark
                            : dueStatusColor(dueStatusOf(next)),
                      ),
                    ),
                    Text(
                      frequency == null
                          ? 'Set a watering frequency in Edit'
                          : 'Every $frequency days',
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.water_drop_outlined,
                size: 36,
                color: PawColors.male,
              ),
            ],
          ),
        ),
        const SectionLabel('History'),
        if (_history.entries.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Text(
              'No watering recorded yet.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey.shade600),
            ),
          )
        else
          for (final w in _history.entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Dismissible(
                key: ValueKey('watering_${w.id}'),
                direction: DismissDirection.endToStart,
                confirmDismiss: (_) => confirmDelete(
                  context,
                  title: 'Delete this watering?',
                  content: formatDisplayDate(w.wateredOn),
                ),
                onDismissed: (_) => _delete(w),
                background: const DeleteSwipeBackground(),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: PawColors.border),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.water_drop,
                        size: 18,
                        color: PawColors.male,
                      ),
                      const SizedBox(width: 10),
                      Text(
                        formatDisplayDate(w.wateredOn),
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: PawColors.textDark,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
      ],
    );
  }
}
