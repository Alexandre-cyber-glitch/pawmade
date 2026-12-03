import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pawmade/core/api_exception.dart';
import 'package:pawmade/features/pets/models/health_event.dart';
import 'package:pawmade/features/pets/models/living_detail.dart';
import 'package:pawmade/features/pets/screens/health_screen.dart';
import 'package:pawmade/features/pets/service/living_api.dart';

/// Faux back en mémoire. Les rappels sont recalculés comme côté Spring :
/// seul le soin le plus récent de chaque (type, nom) compte.
class FakeHealthApi extends LivingApi {
  final events = <HealthEvent>[];
  final added = <SaveHealthEventRequest>[];
  final updated = <(int, SaveHealthEventRequest)>[];
  final deleted = <int>[];
  ApiException? saveError;
  var _nextId = 100;

  @override
  Future<HealthSummary> findHealth(int livingId) async {
    final history = [...events]
      ..sort((a, b) {
        final byDate = b.doneOn.compareTo(a.doneOn);
        return byDate != 0 ? byDate : b.id.compareTo(a.id);
      });
    final seen = <String>{};
    final upcoming = <UpcomingCare>[];
    for (final e in history) {
      if (!seen.add('${e.type}|${(e.label ?? '').toLowerCase()}')) continue;
      if (e.nextDueOn == null) continue;
      upcoming.add(
        UpcomingCare(
          eventId: e.id,
          type: e.type,
          label: e.label,
          dueOn: e.nextDueOn!,
        ),
      );
    }
    upcoming.sort((a, b) => a.dueOn.compareTo(b.dueOn));
    return HealthSummary(upcoming: upcoming, history: history);
  }

  HealthEvent _toEvent(int id, SaveHealthEventRequest r) => HealthEvent(
    id: id,
    type: r.type,
    label: r.label,
    doneOn: r.doneOn,
    nextDueOn: r.nextDueOn,
    note: r.note,
  );

  @override
  Future<HealthEvent> addHealthEvent(
    int livingId,
    SaveHealthEventRequest request,
  ) async {
    if (saveError != null) throw saveError!;
    added.add(request);
    final event = _toEvent(_nextId++, request);
    events.add(event);
    return event;
  }

  @override
  Future<HealthEvent> updateHealthEvent(
    int livingId,
    int eventId,
    SaveHealthEventRequest request,
  ) async {
    updated.add((eventId, request));
    final event = _toEvent(eventId, request);
    events
      ..removeWhere((e) => e.id == eventId)
      ..add(event);
    return event;
  }

  @override
  Future<void> deleteHealthEvent(int livingId, int eventId) async {
    deleted.add(eventId);
    events.removeWhere((e) => e.id == eventId);
  }
}

const rex = LivingDetail(id: 1, name: 'Rex', type: 'DOG');

DateTime today() {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

DateTime daysFromToday(int days) {
  final t = today();
  return DateTime(t.year, t.month, t.day + days);
}

Future<List<int>> pumpHealth(WidgetTester tester, FakeHealthApi api) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);

  final changes = <int>[];
  await tester.pumpWidget(
    MaterialApp(
      home: HealthScreen(
        living: rex,
        api: api,
        onChanged: () => changes.add(1),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return changes;
}

Finder field(String label) => find.widgetWithText(TextFormField, label);

void main() {
  testWidgets('vide : message et bouton Add care', (tester) async {
    await pumpHealth(tester, FakeHealthApi());

    expect(find.text('Rex · Health'), findsOneWidget);
    expect(find.text('No care recorded yet'), findsOneWidget);
    expect(find.text('Add care'), findsOneWidget);
  });

  testWidgets('rappels triés par urgence + historique', (tester) async {
    final api = FakeHealthApi()
      ..events.addAll([
        HealthEvent(
          id: 1,
          type: HealthCareType.vaccine,
          label: 'Rabies',
          doneOn: daysFromToday(-300),
          nextDueOn: daysFromToday(65),
        ),
        HealthEvent(
          id: 2,
          type: HealthCareType.deworming,
          doneOn: daysFromToday(-95),
          nextDueOn: daysFromToday(-5), // en retard
        ),
      ]);
    await pumpHealth(tester, api);

    expect(find.text('Overdue by 5 days'), findsOneWidget);
    expect(find.text('In 2 months'), findsOneWidget);
    // Le plus urgent en premier.
    final overdue = tester.getTopLeft(find.byKey(const ValueKey('upcoming_2')));
    final later = tester.getTopLeft(find.byKey(const ValueKey('upcoming_1')));
    expect(overdue.dy, lessThan(later.dy));

    expect(find.byKey(const ValueKey('health_1')), findsOneWidget);
    expect(find.byKey(const ValueKey('health_2')), findsOneWidget);
  });

  testWidgets('ajouter un vermifuge : rappel à 3 mois proposé', (tester) async {
    final api = FakeHealthApi();
    final changes = await pumpHealth(tester, api);

    await tester.tap(find.text('Add care'));
    await tester.pumpAndSettle();
    expect(find.text('New care'), findsOneWidget);

    await tester.tap(find.text('Deworming'));
    await tester.pumpAndSettle();
    await tester.enterText(field('Name (optional)'), ' Milbemax ');
    await tester.tap(find.text('Save care'));
    await tester.pumpAndSettle();

    final req = api.added.single;
    expect(req.type, HealthCareType.deworming);
    expect(req.label, 'Milbemax');
    expect(req.doneOn, today());
    expect(req.nextDueOn, addMonths(today(), 3));

    expect(find.text('New care'), findsNothing);
    expect(find.text('Deworming · Milbemax saved'), findsOneWidget);
    expect(find.text('In 3 months'), findsOneWidget); // nouveau rappel
    expect(changes, [1]);
  });

  testWidgets(
    'taper un rappel : nouveau soin prérempli, ancien rappel remplacé',
    (tester) async {
      final api = FakeHealthApi()
        ..events.add(
          HealthEvent(
            id: 1,
            type: HealthCareType.fleaTick,
            label: 'NexGard',
            doneOn: daysFromToday(-31),
            nextDueOn: daysFromToday(-1),
          ),
        );
      await pumpHealth(tester, api);

      await tester.tap(find.byKey(const ValueKey('upcoming_1')));
      await tester.pumpAndSettle();

      expect(find.text('New care'), findsOneWidget);
      expect(find.text('NexGard'), findsOneWidget); // nom repris
      await tester.tap(find.text('Save care'));
      await tester.pumpAndSettle();

      final req = api.added.single;
      expect(req.type, HealthCareType.fleaTick);
      expect(req.label, 'NexGard');
      expect(req.nextDueOn, addMonths(today(), 1));
      // L'ancien rappel en retard a disparu : il ne reste que le nouveau.
      expect(find.text('Overdue by 1 day'), findsNothing);
      expect(find.byKey(const ValueKey('upcoming_1')), findsNothing);
    },
  );

  testWidgets('taper un soin : édition, envoi en PUT', (tester) async {
    final api = FakeHealthApi()
      ..events.add(
        HealthEvent(
          id: 7,
          type: HealthCareType.vetVisit,
          label: 'Check-up',
          doneOn: daysFromToday(-10),
        ),
      );
    await pumpHealth(tester, api);

    await tester.tap(find.byKey(const ValueKey('health_7')));
    await tester.pumpAndSettle();
    expect(find.text('Edit care'), findsOneWidget);

    await tester.enterText(field('Note (optional)'), 'All good');
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();

    final (id, req) = api.updated.single;
    expect(id, 7);
    expect(req.type, HealthCareType.vetVisit);
    expect(req.note, 'All good');
    expect(req.nextDueOn, isNull); // pas de rappel avant : pas ajouté
    expect(find.text('All good'), findsOneWidget);
  });

  testWidgets('supprimer : confirmation puis retiré', (tester) async {
    final api = FakeHealthApi()
      ..events.add(
        HealthEvent(
          id: 3,
          type: HealthCareType.deworming,
          doneOn: daysFromToday(-5),
          nextDueOn: daysFromToday(85),
        ),
      );
    final changes = await pumpHealth(tester, api);

    await tester.drag(
      find.byKey(const ValueKey('health_3')),
      const Offset(-500, 0),
    );
    await tester.pumpAndSettle();
    expect(find.text('Delete this care?'), findsOneWidget);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    expect(api.deleted, [3]);
    expect(find.text('No care recorded yet'), findsOneWidget);
    expect(changes, [1]);
  });

  testWidgets('erreur du back : bandeau, bloc ouvert', (tester) async {
    final api = FakeHealthApi()
      ..saveError = const ApiException('nextDueOn: must be after doneOn');
    await pumpHealth(tester, api);

    await tester.tap(find.text('Add care'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save care'));
    await tester.pumpAndSettle();

    expect(find.text('nextDueOn: must be after doneOn'), findsOneWidget);
    expect(find.text('New care'), findsOneWidget);
  });
}
