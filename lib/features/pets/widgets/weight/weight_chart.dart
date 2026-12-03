import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/paw_colors.dart';
import '../../models/living_labels.dart';
import '../../models/weight_entry.dart';
import '../edit/edit_form_fields.dart' show formatDisplayDate;

// =====================================================================
// Géométrie du graphique (sans dessin : testable à part).
// =====================================================================

/// Position de chaque pesée dans la zone de dessin.
///
/// - axe X : proportionnel au temps (2 pesées à 1 mois d'écart sont plus
///   éloignées que 2 pesées à 1 semaine) ;
/// - axe Y : entre [minKg] et [maxKg], avec une marge pour ne pas coller
///   aux bords, et au moins 1 kg d'amplitude (sinon un poids stable
///   ferait une courbe qui saute pour 100 g).
class WeightChartGeometry {
  final Rect plot;
  final double minKg;
  final double maxKg;
  final List<Offset> points;

  const WeightChartGeometry._(this.plot, this.minKg, this.maxKg, this.points);

  factory WeightChartGeometry.compute(
    List<WeightEntry> entries,
    Size size, {
    EdgeInsets padding = EdgeInsets.zero,
  }) {
    final plot = padding.deflateRect(Offset.zero & size);
    if (entries.isEmpty) return WeightChartGeometry._(plot, 0, 1, const []);

    final weights = entries.map((e) => e.weight);
    var low = weights.reduce(math.min);
    var high = weights.reduce(math.max);
    if (high - low < 1) {
      final middle = (high + low) / 2;
      low = middle - 0.5;
      high = middle + 0.5;
    }
    final margin = (high - low) * 0.15;
    low = math.max(0, low - margin);
    high += margin;

    final first = entries.first.measuredOn;
    final totalDays = entries.last.measuredOn.difference(first).inHours / 24;

    final points = [
      for (final e in entries)
        Offset(
          totalDays <= 0
              ? plot.center.dx
              : plot.left +
                    plot.width *
                        (e.measuredOn.difference(first).inHours / 24) /
                        totalDays,
          plot.bottom - plot.height * (e.weight - low) / (high - low),
        ),
    ];
    return WeightChartGeometry._(plot, low, high, points);
  }

  /// Index du point le plus proche horizontalement de [dx] (-1 si vide).
  int nearestIndex(double dx) {
    var best = -1;
    var bestDistance = double.infinity;
    for (final (i, p) in points.indexed) {
      final distance = (p.dx - dx).abs();
      // "<=" : à égalité (même jour), on prend la pesée la plus récente.
      if (distance <= bestDistance) {
        best = i;
        bestDistance = distance;
      }
    }
    return best;
  }
}

// =====================================================================
// Widget
// =====================================================================

/// Courbe de poids. [entries] triées de la plus ancienne à la plus récente.
///
/// - mode normal : axes, dates, et on touche / glisse pour lire une pesée ;
/// - [compact] : petite courbe sans texte ni interaction (aperçu).
class WeightChart extends StatefulWidget {
  final List<WeightEntry> entries;
  final double height;
  final bool compact;

  const WeightChart({
    super.key,
    required this.entries,
    this.height = 220,
    this.compact = false,
  });

  @override
  State<WeightChart> createState() => _WeightChartState();
}

class _WeightChartState extends State<WeightChart> {
  /// Pesée mise en avant (par défaut : la plus récente).
  int? _selected;

  static const _padding = EdgeInsets.fromLTRB(44, 12, 14, 26);
  static const _compactPadding = EdgeInsets.all(5);

  @override
  void didUpdateWidget(WeightChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.entries != widget.entries) _selected = null;
  }

  int get _selectedIndex => (_selected ?? widget.entries.length - 1).clamp(
    0,
    math.max(0, widget.entries.length - 1),
  );

  void _select(Offset position, WeightChartGeometry geometry) {
    final index = geometry.nearestIndex(position.dx);
    if (index >= 0 && index != _selected) setState(() => _selected = index);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.entries.isEmpty) {
      return SizedBox(height: widget.height);
    }

    final chart = LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, widget.height);
        final geometry = WeightChartGeometry.compute(
          widget.entries,
          size,
          padding: widget.compact ? _compactPadding : _padding,
        );
        final painter = _WeightChartPainter(
          geometry: geometry,
          entries: widget.entries,
          selected: widget.compact ? null : _selectedIndex,
          compact: widget.compact,
        );
        if (widget.compact) {
          return CustomPaint(size: size, painter: painter);
        }
        return GestureDetector(
          key: const ValueKey('weight_chart_touch'),
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => _select(d.localPosition, geometry),
          onHorizontalDragUpdate: (d) => _select(d.localPosition, geometry),
          child: CustomPaint(size: size, painter: painter),
        );
      },
    );

    if (widget.compact) return chart;

    final entry = widget.entries[_selectedIndex];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Pesée sélectionnée, au-dessus de la courbe.
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 6),
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: formatKg(entry.weight),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: PawColors.textDark,
                  ),
                ),
                TextSpan(
                  text: '  ·  ${formatDisplayDate(entry.measuredOn)}',
                  style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
                ),
              ],
            ),
            key: const ValueKey('weight_chart_selection'),
          ),
        ),
        chart,
      ],
    );
  }
}

class _WeightChartPainter extends CustomPainter {
  final WeightChartGeometry geometry;
  final List<WeightEntry> entries;
  final int? selected;
  final bool compact;

  _WeightChartPainter({
    required this.geometry,
    required this.entries,
    required this.selected,
    required this.compact,
  });

  static const _line = PawColors.caramel;

  @override
  void paint(Canvas canvas, Size size) {
    final plot = geometry.plot;
    final points = geometry.points;

    if (!compact) _paintGrid(canvas, plot);

    // Aire sous la courbe (dégradé caramel -> transparent).
    if (points.length > 1) {
      final area = Path()..moveTo(points.first.dx, plot.bottom);
      for (final p in points) {
        area.lineTo(p.dx, p.dy);
      }
      area
        ..lineTo(points.last.dx, plot.bottom)
        ..close();
      canvas.drawPath(
        area,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              _line.withValues(alpha: 0.28),
              _line.withValues(alpha: 0.02),
            ],
          ).createShader(plot),
      );

      final line = Path()..moveTo(points.first.dx, points.first.dy);
      for (final p in points.skip(1)) {
        line.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(
        line,
        Paint()
          ..color = _line
          ..style = PaintingStyle.stroke
          ..strokeWidth = compact ? 2 : 2.5
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round,
      );
    }

    // Points (en compact : seulement le dernier).
    final dot = Paint()..color = _line;
    final hole = Paint()..color = Colors.white;
    for (final (i, p) in points.indexed) {
      if (compact && i != points.length - 1) continue;
      canvas.drawCircle(p, compact ? 3 : 4, dot);
      canvas.drawCircle(p, compact ? 1.4 : 2, hole);
    }

    // Pesée sélectionnée : trait vertical + gros point.
    final s = selected;
    if (s != null && s < points.length) {
      final p = points[s];
      canvas.drawLine(
        Offset(p.dx, plot.top),
        Offset(p.dx, plot.bottom),
        Paint()
          ..color = _line.withValues(alpha: 0.35)
          ..strokeWidth = 1,
      );
      canvas.drawCircle(p, 7, Paint()..color = _line.withValues(alpha: 0.25));
      canvas.drawCircle(p, 5, dot);
      canvas.drawCircle(p, 2.2, hole);
    }
  }

  void _paintGrid(Canvas canvas, Rect plot) {
    final gridPaint = Paint()
      ..color = PawColors.border
      ..strokeWidth = 1;
    final labelStyle = TextStyle(fontSize: 11, color: Colors.grey.shade600);

    // 3 lignes horizontales : bas, milieu, haut.
    for (var i = 0; i < 3; i++) {
      final ratio = i / 2;
      final y = plot.bottom - plot.height * ratio;
      canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), gridPaint);
      final kg = geometry.minKg + (geometry.maxKg - geometry.minKg) * ratio;
      _text(
        canvas,
        kg.toStringAsFixed(1),
        labelStyle,
        Offset(plot.left - 6, y),
        alignRight: true,
      );
    }

    // Dates : première et dernière pesée.
    String short(DateTime d) => formatDisplayDate(d).substring(0, 5);
    final dateY = plot.bottom + 8;
    _text(
      canvas,
      short(entries.first.measuredOn),
      labelStyle,
      Offset(plot.left, dateY),
      top: true,
    );
    if (entries.length > 1) {
      _text(
        canvas,
        short(entries.last.measuredOn),
        labelStyle,
        Offset(plot.right, dateY),
        top: true,
        alignRight: true,
      );
    }
  }

  /// Texte ancré à [anchor] (centré verticalement, ou en haut si [top]).
  void _text(
    Canvas canvas,
    String text,
    TextStyle style,
    Offset anchor, {
    bool alignRight = false,
    bool top = false,
  }) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    final dx = alignRight ? anchor.dx - painter.width : anchor.dx;
    final dy = top ? anchor.dy : anchor.dy - painter.height / 2;
    painter.paint(canvas, Offset(dx, dy));
  }

  @override
  bool shouldRepaint(covariant _WeightChartPainter old) =>
      old.geometry.points != geometry.points ||
      old.selected != selected ||
      old.compact != compact;
}
