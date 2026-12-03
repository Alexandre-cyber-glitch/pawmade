import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pawmade/core/api_exception.dart';
import 'package:pawmade/features/pets/models/living_detail.dart';
import 'package:pawmade/features/pets/models/weight_entry.dart';
import 'package:pawmade/features/pets/screens/weight_screen.dart';
import 'package:pawmade/features/pets/service/living_api.dart';
import 'package:pawmade/features/pets/widgets/weight/weight_chart.dart';

/// Faux back en mémoire pour les pesées.
class FakeWeightApi extends LivingApi {
  final entries = <WeightEntry>[];
  final added = <CreateWeightEntryRequest>[];
  final deleted = <int>[];
  ApiException? loadError;
  ApiException? deleteError;
  var _nextId = 100;

  @override
  Future<List<WeightEntry>> findWeights(int livingId) async {
    if (loadError != null) throw loadError!;
    final sorted = [...entries]
      ..sort((a, b) => a.measuredOn.compareTo(b.measuredOn));
    return sorted;
  }

  @override
  Future<WeightEntry> addWeight(
    int livingId,
    CreateWeightEntryRequest request,
  ) async {
    added.add(request);
    final entry = WeightEntry(
      id: _nextId++,
      weight: request.weight,
      measuredOn: request.measuredOn,
      note: request.note,
    );
    entries.add(entry);
    return entry;
  }

  @override
  Future<void> deleteWeight(int livingId, int entryId) async {
    if (deleteError != null) throw deleteError!;
    deleted.add(entryId);
    entries.removeWhere((e) => e.id == entryId);
  }
}

const rex = LivingDetail(id: 1, name: 'Rex', type: 'DOG', weight: 12.1);

WeightEntry w(int id, double kg, DateTime day, [String? note]) =>
    WeightEntry(id: id, weight: kg, measuredOn: day, note: note);

DateTime daysAgo(int days) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day - days);
}

Future<List<int>> pumpWeightScreen(
  WidgetTester tester,
  FakeWeightApi api,
) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);

  final changes = <int>[];
  await tester.pumpWidget(
    MaterialApp(
      home: WeightScreen(
        living: rex,
        api: api,
        onChanged: () => changes.add(1),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return changes;
}

void main() {
  testWidgets('aucune pesée : message + bouton d\'ajout', (tester) async {
    await pumpWeightScreen(tester, FakeWeightApi());

    expect(find.text('Rex · Weight'), findsOneWidget);
    expect(find.text('No weigh-ins yet'), findsOneWidget);
    expect(find.text('Add weigh-in'), findsOneWidget);
    expect(find.byType(WeightChart), findsNothing);
  });

  testWidgets('poids actuel, écart, graphique et historique', (tester) async {
    final api = FakeWeightApi()
      ..entries.addAll([
        w(1, 10, daysAgo(60)),
        w(2, 12.3, daysAgo(30), 'Chez le véto'),
        w(3, 12.1, daysAgo(2)),
      ]);
    await pumpWeightScreen(tester, api);

    expect(
      tester.widget<Text>(find.byKey(const ValueKey('current_weight'))).data,
      '12.1 kg',
    );
    expect(find.text('−0.2 kg'), findsNWidgets(2)); // en-tête + historique
    expect(find.text('+2.3 kg'), findsOneWidget); // 10 -> 12.3
    expect(find.text('Chez le véto'), findsOneWidget);
    expect(find.byType(WeightChart), findsOneWidget);
  });

  testWidgets('toucher le graphique sélectionne une pesée', (tester) async {
    final api = FakeWeightApi()
      ..entries.addAll([w(1, 10, daysAgo(60)), w(2, 14, daysAgo(1))]);
    await pumpWeightScreen(tester, api);

    String selection() => (tester
        .widget<Text>(find.byKey(const ValueKey('weight_chart_selection')))
        .textSpan!
        .toPlainText());

    expect(selection(), startsWith('14 kg')); // la plus récente par défaut

    final chart = tester.getRect(
      find.byKey(const ValueKey('weight_chart_touch')),
    );
    await tester.tapAt(chart.centerLeft + const Offset(50, 0));
    await tester.pump();
    expect(selection(), startsWith('10 kg'));
  });

  testWidgets('période sans pesée : message', (tester) async {
    final api = FakeWeightApi()..entries.add(w(1, 10, daysAgo(400)));
    await pumpWeightScreen(tester, api);

    await tester.tap(find.text('3M'));
    await tester.pumpAndSettle();
    expect(find.text('No weigh-ins in this period'), findsOneWidget);

    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();
    expect(find.byType(WeightChart), findsOneWidget);
  });

  testWidgets('ajouter une pesée : envoyée, liste et carte prévenues', (
    tester,
  ) async {
    final api = FakeWeightApi()..entries.add(w(1, 12.1, daysAgo(10)));
    final changes = await pumpWeightScreen(tester, api);

    await tester.tap(find.text('Add weigh-in'));
    await tester.pumpAndSettle();
    expect(find.text('New weigh-in'), findsOneWidget);
    expect(find.text('Last weigh-in: 12.1 kg'), findsOneWidget);

    // Poids obligatoire.
    await tester.tap(find.text('Save weigh-in'));
    await tester.pumpAndSettle();
    expect(find.text('Weight is required'), findsOneWidget);
    expect(api.added, isEmpty);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Weight'),
      '12,8',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Note (optional)'),
      '  Après la balade ',
    );
    await tester.tap(find.text('Save weigh-in'));
    await tester.pumpAndSettle();

    final req = api.added.single;
    expect(req.weight, 12.8);
    expect(req.measuredOn, daysAgo(0)); // aujourd'hui par défaut
    expect(req.note, 'Après la balade');

    expect(find.text('New weigh-in'), findsNothing); // bloc fermé
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('current_weight'))).data,
      '12.8 kg',
    );
    expect(find.text('12.8 kg saved'), findsOneWidget);
    expect(changes, [1]);
  });

  testWidgets('supprimer : confirmation, puis retirée', (tester) async {
    final api = FakeWeightApi()
      ..entries.addAll([w(1, 10, daysAgo(30)), w(2, 11, daysAgo(1))]);
    final changes = await pumpWeightScreen(tester, api);

    // Annuler : rien ne bouge.
    await tester.drag(
      find.byKey(const ValueKey('weight_1')),
      const Offset(-500, 0),
    );
    await tester.pumpAndSettle();
    expect(find.text('Delete this weigh-in?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('weight_1')), findsOneWidget);
    expect(api.deleted, isEmpty);

    // Confirmer.
    await tester.drag(
      find.byKey(const ValueKey('weight_1')),
      const Offset(-500, 0),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    expect(api.deleted, [1]);
    expect(find.byKey(const ValueKey('weight_1')), findsNothing);
    expect(changes, [1]);
  });

  testWidgets('suppression refusée par le back : pesée remise', (tester) async {
    final api = FakeWeightApi()
      ..entries.addAll([w(1, 10, daysAgo(30)), w(2, 11, daysAgo(1))])
      ..deleteError = const ApiException('Server error (500).');
    await pumpWeightScreen(tester, api);

    await tester.drag(
      find.byKey(const ValueKey('weight_1')),
      const Offset(-500, 0),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('weight_1')), findsOneWidget);
    expect(find.text('Server error (500).'), findsOneWidget);
  });

  testWidgets('erreur de chargement : message + Réessayer', (tester) async {
    final api = FakeWeightApi()
      ..loadError = const ApiException('Server unreachable.');
    await pumpWeightScreen(tester, api);

    expect(find.text('Cannot load the weigh-ins'), findsOneWidget);
    expect(find.text('Server unreachable.'), findsOneWidget);

    api.loadError = null;
    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();
    expect(find.text('No weigh-ins yet'), findsOneWidget);
  });
}
