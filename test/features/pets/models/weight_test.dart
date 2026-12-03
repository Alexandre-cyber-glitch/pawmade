import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pawmade/features/pets/models/living_labels.dart';
import 'package:pawmade/features/pets/models/weight_entry.dart';
import 'package:pawmade/features/pets/widgets/weight/weight_chart.dart';

WeightEntry w(int id, double kg, DateTime day) =>
    WeightEntry(id: id, weight: kg, measuredOn: day);

void main() {
  group('WeightEntry / requête', () {
    test('fromJson avec la réponse du back (BigDecimal -> nombre)', () {
      final e = WeightEntry.fromJson({
        'id': 3,
        'weight': 12.50,
        'measuredOn': '2026-11-15',
        'note': 'Chez le véto',
      });
      expect(e.id, 3);
      expect(e.weight, 12.5);
      expect(e.measuredOn, DateTime(2026, 11, 15));
      expect(e.note, 'Chez le véto');
    });

    test('poids entier et note absente', () {
      final e = WeightEntry.fromJson({
        'id': 1,
        'weight': 28,
        'measuredOn': '2026-01-02',
      });
      expect(e.weight, 28.0);
      expect(e.note, isNull);
    });

    test('toJson : format attendu par le back', () {
      expect(
        CreateWeightEntryRequest(
          weight: 29.4,
          measuredOn: DateTime(2026, 12, 3),
        ).toJson(),
        {'weight': 29.4, 'measuredOn': '2026-12-03', 'note': null},
      );
    });
  });

  group('formatKg / formatKgDelta', () {
    test('pas de zéros inutiles', () {
      expect(formatKg(28), '28 kg');
      expect(formatKg(12.5), '12.5 kg');
      expect(formatKg(12.55), '12.55 kg');
      expect(formatKg(12.50), '12.5 kg');
    });

    test('écart signé', () {
      expect(formatKgDelta(1.2), '+1.2 kg');
      expect(formatKgDelta(-0.4), '−0.4 kg');
      expect(formatKgDelta(0), '±0 kg');
      expect(formatKgDelta(0.001), '±0 kg');
    });
  });

  group('calculs', () {
    final entries = [
      w(1, 10, DateTime(2026, 1, 10)),
      w(2, 12, DateTime(2026, 6, 10)),
      w(3, 12.3, DateTime(2026, 10, 1)),
      w(4, 12.1, DateTime(2026, 11, 20)),
    ];
    final now = DateTime(2026, 12, 3);

    test('période : 3M / 6M / 1Y / All', () {
      List<int> ids(WeightPeriod p) => [
        for (final e in entriesInPeriod(entries, p, now: now)) e.id,
      ];
      expect(ids(WeightPeriod.threeMonths), [3, 4]); // depuis le 03/09
      expect(ids(WeightPeriod.sixMonths), [2, 3, 4]); // depuis le 03/06
      expect(ids(WeightPeriod.year), [1, 2, 3, 4]);
      expect(ids(WeightPeriod.all), [1, 2, 3, 4]);
    });

    test('écart entre les deux dernières pesées, arrondi', () {
      expect(weightChange(entries), -0.2); // 12.1 - 12.3, pas -0.19999…
      expect(weightChange([entries.first]), isNull);
      expect(weightChange(const []), isNull);
    });
  });

  group('géométrie du graphique', () {
    const size = Size(300, 200);

    test('axe X proportionnel au temps', () {
      final g = WeightChartGeometry.compute([
        w(1, 10, DateTime(2026, 1, 1)),
        w(2, 11, DateTime(2026, 1, 4)), // 3 jours après
        w(3, 12, DateTime(2026, 1, 13)), // 12 jours après le début
      ], size);
      expect(g.points[0].dx, closeTo(0, 0.01));
      expect(g.points[1].dx, closeTo(75, 0.01)); // 3/12 de 300
      expect(g.points[2].dx, closeTo(300, 0.01));
    });

    test('poids plus lourd = plus haut, rien ne sort de la zone', () {
      final g = WeightChartGeometry.compute([
        w(1, 10, DateTime(2026, 1, 1)),
        w(2, 30, DateTime(2026, 2, 1)),
      ], size);
      expect(g.points[1].dy, lessThan(g.points[0].dy));
      for (final p in g.points) {
        expect(g.plot.inflate(0.01).contains(p), isTrue);
      }
      expect(g.minKg, lessThan(10));
      expect(g.maxKg, greaterThan(30));
    });

    test('poids stable : au moins 1 kg d\'amplitude (pas de faux zigzag)', () {
      final g = WeightChartGeometry.compute([
        w(1, 12.0, DateTime(2026, 1, 1)),
        w(2, 12.1, DateTime(2026, 2, 1)),
      ], size);
      expect(g.maxKg - g.minKg, greaterThanOrEqualTo(1));
      expect((g.points[0].dy - g.points[1].dy).abs(), lessThan(30));
    });

    test('une seule pesée : point centré', () {
      final g = WeightChartGeometry.compute([
        w(1, 12, DateTime(2026, 1, 1)),
      ], size);
      expect(g.points.single.dx, closeTo(150, 0.01));
    });

    test('padding : la zone de dessin est réduite', () {
      final g = WeightChartGeometry.compute(
        [w(1, 10, DateTime(2026, 1, 1)), w(2, 11, DateTime(2026, 2, 1))],
        size,
        padding: const EdgeInsets.fromLTRB(40, 10, 10, 20),
      );
      expect(g.plot, const Rect.fromLTRB(40, 10, 290, 180));
      expect(g.points.first.dx, closeTo(40, 0.01));
    });

    test('point le plus proche du doigt', () {
      final g = WeightChartGeometry.compute([
        w(1, 10, DateTime(2026, 1, 1)),
        w(2, 11, DateTime(2026, 1, 11)),
        w(3, 12, DateTime(2026, 1, 21)),
      ], size);
      expect(g.nearestIndex(0), 0);
      expect(g.nearestIndex(140), 1);
      expect(g.nearestIndex(500), 2);
      expect(WeightChartGeometry.compute(const [], size).nearestIndex(10), -1);
    });
  });
}
