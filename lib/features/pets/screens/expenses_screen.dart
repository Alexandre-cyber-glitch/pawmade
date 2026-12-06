import 'package:flutter/material.dart';

import '../../../core/api_exception.dart';
import '../../../core/theme/paw_colors.dart';
import '../models/expense.dart';
import '../models/living_labels.dart';
import '../models/living_summary.dart';
import '../service/living_api.dart';
import '../widgets/common/paw_widgets.dart';
import '../widgets/edit/edit_form_fields.dart'
    show SectionLabel, formatDisplayDate;
import '../widgets/expenses/expense_charts.dart';
import '../widgets/expenses/expense_sheet.dart';

/// Ouvre l'écran des dépenses, filtré sur [livingId] (null = tous).
/// [onChanged] : une dépense a été ajoutée, modifiée ou supprimée.
Future<void> openExpensesScreen(
  BuildContext context, {
  required LivingApi api,
  required List<LivingSummary> livings,
  int? livingId,
  VoidCallback? onChanged,
}) {
  return Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => ExpensesScreen(
        api: api,
        livings: livings,
        initialLivingId: livingId,
        onChanged: onChanged,
      ),
    ),
  );
}

class ExpensesScreen extends StatefulWidget {
  final LivingApi api;
  final List<LivingSummary> livings;
  final int? initialLivingId;
  final VoidCallback? onChanged;

  /// Mois du graphique en barres.
  static const chartMonths = 12;

  const ExpensesScreen({
    super.key,
    required this.api,
    required this.livings,
    this.initialLivingId,
    this.onChanged,
  });

  @override
  State<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends State<ExpensesScreen> {
  late int? _livingId = widget.initialLivingId;
  DateTime _month = _currentMonth;

  late Future<(ExpenseStats, List<Expense>)> _future;

  static DateTime get _currentMonth {
    final now = DateTime.now();
    return DateTime(now.year, now.month);
  }

  bool get _isCurrentMonth => _month == _currentMonth;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Graphiques et liste du mois, chargés en parallèle.
  void _load() {
    final livingId = _livingId;
    final month = _month;
    _future = () async {
      final stats = widget.api.expenseStats(
        livingId: livingId,
        month: month,
        months: ExpensesScreen.chartMonths,
      );
      final list = widget.api.findExpenses(livingId: livingId, month: month);
      return (await stats, await list);
    }();
    _future.ignore();
  }

  Future<void> _refresh() async {
    setState(_load);
    try {
      await _future;
    } catch (_) {}
  }

  void _setMonth(DateTime month) {
    if (month.isAfter(_currentMonth)) return; // pas de futur
    setState(() {
      _month = DateTime(month.year, month.month);
      _load();
    });
  }

  void _setLiving(int? livingId) {
    setState(() {
      _livingId = livingId;
      _load();
    });
  }

  void _changed() {
    widget.onChanged?.call();
    if (mounted) _refresh();
  }

  Future<void> _openSheet([Expense? existing]) async {
    final saved = await showExpenseSheet(
      context,
      api: widget.api,
      livings: widget.livings,
      livingId: _livingId,
      existing: existing,
    );
    if (saved == null || !mounted) return;
    // On affiche le mois de la dépense (utile pour une date passée).
    final month = DateTime(saved.spentOn.year, saved.spentOn.month);
    if (month != _month) _month = month;
    _changed();
    showPawSnackBar(
      context,
      '${formatEuro(saved.amount)} ${existing == null ? 'added' : 'updated'}',
    );
  }

  Future<void> _delete(Expense expense) async {
    try {
      await widget.api.deleteExpense(expense.id);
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
        title: const Text(
          'Expenses',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      floatingActionButton: widget.livings.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _openSheet(),
              backgroundColor: PawColors.caramel,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add),
              label: const Text(
                'Add expense',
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
          _buildMonthSelector(),
          Expanded(
            child: FutureBuilder<(ExpenseStats, List<Expense>)>(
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
                    title: 'Cannot load the expenses',
                    text: error is ApiException
                        ? error.message
                        : 'Check your connection.',
                    action: PawRetryButton(onPressed: () => setState(_load)),
                  );
                }
                final (stats, expenses) = snapshot.data!;
                return RefreshIndicator(
                  onRefresh: _refresh,
                  color: PawColors.caramel,
                  child: _buildContent(stats, expenses),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilters() {
    Widget chip(String label, int? id) {
      final selected = _livingId == id;
      return Padding(
        padding: const EdgeInsets.only(right: 6),
        child: ChoiceChip(
          key: ValueKey('expense_filter_${id ?? 'all'}'),
          label: Text(label),
          selected: selected,
          onSelected: (_) => _setLiving(id),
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

    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          chip('All pets', null),
          for (final l in widget.livings) chip(l.name, l.id),
        ],
      ),
    );
  }

  Widget _buildMonthSelector() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Previous month',
            onPressed: () => _setMonth(DateTime(_month.year, _month.month - 1)),
            icon: const Icon(Icons.chevron_left, color: PawColors.textDark),
          ),
          Expanded(
            child: Text(
              formatMonthYear(_month),
              key: const ValueKey('expense_month'),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: PawColors.textDark,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Next month',
            onPressed: _isCurrentMonth
                ? null
                : () => _setMonth(DateTime(_month.year, _month.month + 1)),
            icon: const Icon(Icons.chevron_right),
            color: PawColors.textDark,
          ),
        ],
      ),
    );
  }

  Widget _buildContent(ExpenseStats stats, List<Expense> expenses) {
    final previous = stats.previousMonthTotal;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 100),
      children: [
        // ---------- Total du mois ----------
        PawCard(
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Total',
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.grey.shade600,
                      ),
                    ),
                    Text(
                      formatEuro(stats.monthTotal),
                      key: const ValueKey('expense_total'),
                      style: const TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w800,
                        color: PawColors.textDark,
                      ),
                    ),
                    Text(
                      expenses.length == 1
                          ? '1 expense'
                          : '${expenses.length} expenses',
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
              if (previous != null)
                _VsLastMonth(now: stats.monthTotal, before: previous),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // ---------- 12 derniers mois ----------
        PawCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Last 12 months',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: PawColors.textDark,
                ),
              ),
              const SizedBox(height: 10),
              MonthlyBarChart(
                monthly: stats.monthly,
                selected: _month,
                onSelect: _setMonth,
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // ---------- Par catégorie ----------
        PawCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'By category',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: PawColors.textDark,
                ),
              ),
              const SizedBox(height: 12),
              if (stats.byCategory.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Center(
                    child: Text(
                      'No expenses this month',
                      style: TextStyle(color: Colors.grey.shade600),
                    ),
                  ),
                )
              else
                CategoryDonut(
                  byCategory: stats.byCategory,
                  total: stats.monthTotal,
                ),
            ],
          ),
        ),

        // ---------- Liste ----------
        const SectionLabel('Expenses'),
        if (expenses.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Text(
              'Nothing spent in ${formatMonthYear(_month)}.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey.shade600),
            ),
          )
        else
          for (final e in expenses)
            _ExpenseTile(
              key: ValueKey('expense_${e.id}'),
              expense: e,
              showPet: _livingId == null,
              onTap: () => _openSheet(e),
              confirmDelete: () => confirmDelete(
                context,
                title: 'Delete this expense?',
                content: '${e.title} · ${formatEuro(e.amount)}',
              ),
              onDeleted: () => _delete(e),
            ),
        if (expenses.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Tap an expense to edit it · swipe left to delete.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
            ),
          ),
      ],
    );
  }
}

/// "+12 % vs last month" (plus cher = caramel, moins cher = vert).
class _VsLastMonth extends StatelessWidget {
  final double now;
  final double before;

  const _VsLastMonth({required this.now, required this.before});

  @override
  Widget build(BuildContext context) {
    if (before <= 0) return const SizedBox.shrink();
    final percent = ((now - before) / before * 100).round();
    final up = percent > 0;
    final color = percent == 0
        ? Colors.grey.shade600
        : up
        ? PawColors.caramel
        : const Color(0xFF5E9E6E);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          '${up
              ? '+'
              : percent < 0
              ? '−'
              : '±'}${percent.abs()} %',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
        Text(
          'vs last month',
          style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
        ),
      ],
    );
  }
}

class _ExpenseTile extends StatelessWidget {
  final Expense expense;
  final bool showPet;
  final VoidCallback onTap;
  final Future<bool> Function() confirmDelete;
  final VoidCallback onDeleted;

  const _ExpenseTile({
    super.key,
    required this.expense,
    required this.showPet,
    required this.onTap,
    required this.confirmDelete,
    required this.onDeleted,
  });

  @override
  Widget build(BuildContext context) {
    final c = expense.category;
    final subtitle = [
      formatDisplayDate(expense.spentOn),
      if (expense.label != null) c.label,
      if (showPet) expense.livingName,
    ].join(' · ');

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Dismissible(
        key: ValueKey('dismiss_expense_${expense.id}'),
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
              padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: PawColors.border),
              ),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: c.color.withValues(alpha: 0.14),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(c.icon, size: 19, color: c.color),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          expense.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: PawColors.textDark,
                          ),
                        ),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: Colors.grey.shade600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    formatEuro(expense.amount),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: PawColors.textDark,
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
