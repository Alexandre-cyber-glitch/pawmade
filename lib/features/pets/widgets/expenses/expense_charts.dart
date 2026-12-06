import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/paw_colors.dart';
import '../../models/expense.dart';
import '../../models/living_labels.dart';

/// 42.9 -> "43 €" (étiquettes courtes des graphiques).
String formatEuroShort(double amount) => '${amount.round()} €';

// =====================================================================
// Barres : total de chaque mois
// =====================================================================

/// Un mois = une barre. La barre du mois sélectionné est pleine, avec son
/// montant au-dessus ; un tap sur une barre sélectionne ce mois.
class MonthlyBarChart extends StatelessWidget {
  final List<(DateTime, double)> monthly;
  final DateTime? selected;
  final ValueChanged<DateTime>? onSelect;
  final double height;

  /// Petite version sans texte (aperçu de la rubrique).
  final bool compact;

  const MonthlyBarChart({
    super.key,
    required this.monthly,
    this.selected,
    this.onSelect,
    this.height = 170,
    this.compact = false,
  });

  /// Index de la barre sous le doigt.
  @visibleForTesting
  static int barIndexAt(double dx, double width, int count) {
    if (count == 0 || width <= 0) return -1;
    return (dx / (width / count)).floor().clamp(0, count - 1);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, height);
        final paint = CustomPaint(
          size: size,
          painter: _BarsPainter(
            monthly: monthly,
            selected: selected,
            compact: compact,
          ),
        );
        if (onSelect == null || monthly.isEmpty) return paint;
        return GestureDetector(
          key: const ValueKey('monthly_bars'),
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) {
            final i = barIndexAt(
              d.localPosition.dx,
              size.width,
              monthly.length,
            );
            if (i >= 0) onSelect!(monthly[i].$1);
          },
          child: paint,
        );
      },
    );
  }
}

class _BarsPainter extends CustomPainter {
  final List<(DateTime, double)> monthly;
  final DateTime? selected;
  final bool compact;

  _BarsPainter({
    required this.monthly,
    required this.selected,
    required this.compact,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (monthly.isEmpty) return;
    final top = compact ? 2.0 : 20.0;
    final bottom = compact ? 0.0 : 20.0;
    final plotHeight = size.height - top - bottom;
    final slot = size.width / monthly.length;
    final barWidth = slot * (compact ? 0.6 : 0.62);
    final max = monthly.map((m) => m.$2).fold<double>(0, math.max);

    for (final (i, (month, total)) in monthly.indexed) {
      final isSelected =
          selected != null &&
          month.year == selected!.year &&
          month.month == selected!.month;
      final h = max <= 0 ? 0.0 : plotHeight * total / max;
      final left = i * slot + (slot - barWidth) / 2;
      final barTop = top + plotHeight - math.max(h, 2); // 2 px : mois vide
      final rect = RRect.fromRectAndCorners(
        Rect.fromLTWH(left, barTop, barWidth, size.height - bottom - barTop),
        topLeft: const Radius.circular(5),
        topRight: const Radius.circular(5),
      );
      canvas.drawRRect(
        rect,
        Paint()
          ..color = isSelected || selected == null
              ? PawColors.caramel
              : PawColors.caramel.withValues(alpha: total > 0 ? 0.35 : 0.18),
      );

      if (compact) continue;

      // Initiale du mois sous la barre.
      _text(
        canvas,
        monthNames[month.month - 1].substring(0, 1),
        Offset(left + barWidth / 2, size.height - bottom + 4),
        TextStyle(
          fontSize: 11,
          fontWeight: isSelected ? FontWeight.w800 : FontWeight.w500,
          color: isSelected ? PawColors.textDark : Colors.grey.shade600,
        ),
      );
      // Montant au-dessus de la barre sélectionnée.
      if (isSelected && total > 0) {
        _text(
          canvas,
          formatEuroShort(total),
          Offset(left + barWidth / 2, barTop - 16),
          const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            color: PawColors.textDark,
          ),
        );
      }
    }
  }

  /// Texte centré horizontalement sur [anchor].
  void _text(Canvas canvas, String text, Offset anchor, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(canvas, Offset(anchor.dx - painter.width / 2, anchor.dy));
  }

  @override
  bool shouldRepaint(covariant _BarsPainter old) =>
      old.monthly != monthly ||
      old.selected != selected ||
      old.compact != compact;
}

// =====================================================================
// Anneau : répartition par catégorie
// =====================================================================

/// Anneau coloré par catégorie (couleurs de [ExpenseCategory]) avec le total
/// au centre, et la légende à côté (montant + pourcentage).
class CategoryDonut extends StatelessWidget {
  final List<(ExpenseCategory, double)> byCategory;
  final double total;

  const CategoryDonut({
    super.key,
    required this.byCategory,
    required this.total,
  });

  @override
  Widget build(BuildContext context) {
    // Anneau centré, légende en dessous sur toute la largeur (à côté de
    // l'anneau, elle débordait sur les téléphones étroits).
    return Column(
      children: [
        SizedBox(
          width: 130,
          height: 130,
          child: Stack(
            alignment: Alignment.center,
            children: [
              CustomPaint(
                size: const Size(130, 130),
                painter: _DonutPainter(byCategory: byCategory, total: total),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    formatEuroShort(total),
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: PawColors.textDark,
                    ),
                  ),
                  Text(
                    'this month',
                    style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (category, amount) in byCategory)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: category.color,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          category.label,
                          style: const TextStyle(
                            fontSize: 13,
                            color: PawColors.textDark,
                          ),
                        ),
                      ),
                      Text(
                        '${total <= 0 ? 0 : (amount / total * 100).round()} %',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade600,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        formatEuro(amount),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: PawColors.textDark,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DonutPainter extends CustomPainter {
  final List<(ExpenseCategory, double)> byCategory;
  final double total;

  _DonutPainter({required this.byCategory, required this.total});

  static const _stroke = 20.0;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: size.shortestSide / 2 - _stroke / 2,
    );
    if (total <= 0 || byCategory.isEmpty) {
      canvas.drawArc(
        rect,
        0,
        2 * math.pi,
        false,
        Paint()
          ..color = PawColors.border
          ..style = PaintingStyle.stroke
          ..strokeWidth = _stroke,
      );
      return;
    }
    // Petit espace entre les parts quand il y en a plusieurs.
    final gap = byCategory.length > 1 ? 0.04 : 0.0;
    var start = -math.pi / 2;
    for (final (category, amount) in byCategory) {
      final sweep = 2 * math.pi * amount / total;
      canvas.drawArc(
        rect,
        start + gap / 2,
        math.max(sweep - gap, 0.01),
        false,
        Paint()
          ..color = category.color
          ..style = PaintingStyle.stroke
          ..strokeWidth = _stroke,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter old) =>
      old.byCategory != byCategory || old.total != total;
}
