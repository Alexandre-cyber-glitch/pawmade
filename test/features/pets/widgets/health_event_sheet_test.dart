import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pawmade/features/pets/models/health_event.dart';
import 'package:pawmade/features/pets/service/living_api.dart';
import 'package:pawmade/features/pets/widgets/health/health_event_sheet.dart';

class RecordingApi extends LivingApi {
  SaveHealthEventRequest? last;

  @override
  Future<HealthEvent> addHealthEvent(
    int livingId,
    SaveHealthEventRequest request,
  ) async {
    last = request;
    return HealthEvent(
      id: 1,
      type: request.type,
      doneOn: request.doneOn,
      label: request.label,
      nextDueOn: request.nextDueOn,
    );
  }
}

DateTime today() {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

Future<void> openSheet(WidgetTester tester, LivingApi api) async {
  tester.view.physicalSize = const Size(1080, 2600);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () =>
                  showHealthEventSheet(context, api: api, livingId: 1),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

Future<SaveHealthEventRequest> save(
  WidgetTester tester,
  RecordingApi api,
) async {
  await tester.tap(find.text('Save care'));
  await tester.pumpAndSettle();
  return api.last!;
}

void main() {
  testWidgets('par défaut : vaccin, rappel dans 1 an', (tester) async {
    final api = RecordingApi();
    await openSheet(tester, api);

    final req = await save(tester, api);
    expect(req.type, HealthCareType.vaccine);
    expect(req.doneOn, today());
    expect(req.nextDueOn, addMonths(today(), 12));
  });

  testWidgets('changer de type recalcule le rappel', (tester) async {
    final api = RecordingApi();
    await openSheet(tester, api);

    await tester.tap(find.text('Flea & tick'));
    await tester.pumpAndSettle();
    expect((await save(tester, api)).nextDueOn, addMonths(today(), 1));
  });

  testWidgets('"Other" : pas de rappel par défaut', (tester) async {
    final api = RecordingApi();
    await openSheet(tester, api);

    await tester.tap(find.text('Other'));
    await tester.pumpAndSettle();
    expect(find.text('Next due'), findsNothing);
    expect((await save(tester, api)).nextDueOn, isNull);
  });

  testWidgets('raccourci choisi à la main : gardé si on change de type', (
    tester,
  ) async {
    final api = RecordingApi();
    await openSheet(tester, api);

    await tester.tap(find.text('6 months'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Deworming'));
    await tester.pumpAndSettle();

    final req = await save(tester, api);
    expect(req.type, HealthCareType.deworming);
    expect(req.nextDueOn, addMonths(today(), 6)); // pas écrasé par 3 mois
  });

  testWidgets('rappel désactivé : nextDueOn null', (tester) async {
    final api = RecordingApi();
    await openSheet(tester, api);

    await tester.tap(find.byKey(const ValueKey('reminder_switch')));
    await tester.pumpAndSettle();
    expect(find.text('Next due'), findsNothing);
    expect((await save(tester, api)).nextDueOn, isNull);
  });

  testWidgets('nom trop long : erreur, rien envoyé', (tester) async {
    final api = RecordingApi();
    await openSheet(tester, api);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Name (optional)'),
      'x' * 101,
    );
    await tester.tap(find.text('Save care'));
    await tester.pumpAndSettle();

    expect(find.text('Max 100 characters'), findsOneWidget);
    expect(api.last, isNull);
  });
}
