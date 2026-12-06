import 'package:flutter/material.dart';

import '../../../../core/theme/paw_colors.dart';
import '../../models/expense.dart';
import '../../models/living_labels.dart';
import '../../service/living_api.dart';
import 'expense_charts.dart';

/// Rubrique "Expenses" sous la carte : total du mois en cours et mini
/// barres des 6 derniers mois. Un tap ouvre l'écran des dépenses ([onTap]).
///
/// Même fonctionnement que les autres rubriques : cache partagé par
/// l'écran, rechargement au changement d'animal ou de [refreshToken].
class ExpenseSection extends StatefulWidget {
  final int livingId;
  final LivingApi api;
  final VoidCallback onTap;
  final int refreshToken;
  final Map<int, ExpenseStats>? cache;

  /// Mois des mini barres.
  static const previewMonths = 6;

  const ExpenseSection({
    super.key,
    required this.livingId,
    required this.api,
    required this.onTap,
    this.refreshToken = 0,
    this.cache,
  });

  @override
  State<ExpenseSection> createState() => _ExpenseSectionState();
}

class _ExpenseSectionState extends State<ExpenseSection> {
  ExpenseStats? _stats;

  @override
  void initState() {
    super.initState();
    _stats = widget.cache?[widget.livingId];
    _load();
  }

  @override
  void didUpdateWidget(ExpenseSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.livingId != widget.livingId) {
      _stats = widget.cache?[widget.livingId];
    }
    if (oldWidget.livingId != widget.livingId ||
        oldWidget.refreshToken != widget.refreshToken) {
      _load();
    }
  }

  Future<void> _load() async {
    final livingId = widget.livingId;
    final now = DateTime.now();
    try {
      final stats = await widget.api.expenseStats(
        livingId: livingId,
        month: DateTime(now.year, now.month),
        months: ExpenseSection.previewMonths,
      );
      widget.cache?[livingId] = stats;
      if (mounted && livingId == widget.livingId) {
        setState(() => _stats = stats);
      }
    } catch (_) {
      // Hors ligne sans mémoire : on garde ce qu'on avait.
    }
  }

  @override
  Widget build(BuildContext context) {
    final stats = _stats;
    final hasAny = stats != null && stats.monthly.any((m) => m.$2 > 0);
    final subtitle = stats == null || !hasAny
        ? 'No expenses yet · tap to add'
        : 'This month: ${formatEuro(stats.monthTotal)}';

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        key: const ValueKey('expense_section'),
        borderRadius: BorderRadius.circular(20),
        onTap: widget.onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: PawColors.caramel.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.account_balance_wallet_outlined,
                  color: PawColors.caramel,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Expenses',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: PawColors.textDark,
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
              if (hasAny)
                SizedBox(
                  width: 72,
                  child: MonthlyBarChart(
                    monthly: stats.monthly,
                    height: 34,
                    compact: true,
                  ),
                ),
              const Icon(Icons.chevron_right, color: PawColors.textDark),
            ],
          ),
        ),
      ),
    );
  }
}
