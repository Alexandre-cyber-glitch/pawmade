import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pawmade/features/pets/models/app_alert.dart';
import 'package:pawmade/features/pets/models/health_event.dart';
import 'package:pawmade/features/pets/models/living_detail.dart';
import 'package:pawmade/features/pets/models/watering.dart';
import 'package:pawmade/features/pets/screens/alerts_screen.dart';
import 'package:pawmade/features/pets/screens/watering_screen.dart';
import 'package:pawmade/features/pets/service/living_api.dart';
import 'package:pawmade/features/pets/widgets/alerts/alert_bell.dart';

DateTime today() {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

DateTime inDays(int d) {
  final t = today();
  return DateTime(t.year, t.month, t.day + d);
}

/// Faux back : alertes figées + arrosages en mémoire.
class FakeAlertsApi extends LivingApi {
  AlertsSummary alerts = AlertsSummary.empty;
  final waterings = <int, List<Watering>>{};
  final added = <(int, DateTime)>[];
  final deleted = <int>[];
  final careSaved = <SaveHealthEventRequest>[];
  var _next = 100;

  @override
  Future<AlertsSummary> findAlerts({
    int days = LivingApi.alertsHorizonDays,
  }) async => alerts;

  @override
  Future<WateringHistory> findWaterings(int livingId) async {
    final list = [...?waterings[livingId]]
      ..sort((a, b) => b.wateredOn.compareTo(a.wateredOn));
    final last = list.isEmpty ? null : list.first.wateredOn;
    return WateringHistory(
      entries: list,
      frequencyDays: 7,
      lastWateredOn: last,
      nextDueOn: last == null ? today() : last.add(const Duration(days: 7)),
    );
  }

  @override
  Future<Watering> addWatering(int livingId, DateTime wateredOn) async {
    added.add((livingId, wateredOn));
    final w = Watering(id: _next++, wateredOn: wateredOn);
    (waterings[livingId] ??= []).add(w);
    return w;
  }

  @override
  Future<void> deleteWatering(int livingId, int wateringId) async {
    deleted.add(wateringId);
    waterings[livingId]?.removeWhere((w) => w.id == wateringId);
  }

  @override
  Future<HealthEvent> addHealthEvent(
    int livingId,
    SaveHealthEventRequest request,
  ) async {
    careSaved.add(request);
    return HealthEvent(
      id: 1,
      type: request.type,
      label: request.label,
      doneOn: request.doneOn,
      nextDueOn: request.nextDueOn,
    );
  }
}

AppAlert alert(
  String key,
  AlertType type,
  AlertStatus status, {
  int livingId = 1,
  String livingName = 'Rex',
  String title = 'Deworming',
  AlertAction action = AlertAction.none,
  int dueIn = 0,
  String? detail,
  HealthCareType? careType,
  String? careLabel,
}) => AppAlert(
  key: key,
  type: type,
  status: status,
  dueOn: inDays(dueIn),
  livingId: livingId,
  livingName: livingName,
  title: title,
  action: action,
  detail: detail,
  healthEventId: careType == null ? null : 42,
  careType: careType,
  careLabel: careLabel,
);

void bigScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

void main() {
  group('modèles', () {
    test('JSON du back, compteurs et animaux en retard', () {
      final s = AlertsSummary.fromJson({
        'alerts': [
          {
            'key': 'HEALTH:10',
            'type': 'HEALTH',
            'status': 'OVERDUE',
            'dueOn': '2026-12-03',
            'livingId': 1,
            'livingName': 'Rex',
            'title': 'Deworming',
            'action': 'RENEW_CARE',
            'healthEventId': 10,
            'careType': 'DEWORMING',
          },
          {
            'key': 'WATERING:2',
            'type': 'WATERING',
            'status': 'TODAY',
            'dueOn': '2026-12-05',
            'livingId': 2,
            'livingName': 'Albert',
            'title': 'Water',
            'action': 'WATER',
          },
          {
            'key': 'X:1',
            'type': 'SOMETHING_NEW', // type inconnu : ignoré
            'dueOn': '2026-12-05',
            'livingId': 1,
          },
        ],
        'overdue': 1,
        'today': 1,
        'soon': 0,
      });

      expect(s.alerts, hasLength(2));
      expect(s.urgent, 2);
      expect(s.total, 2);
      expect(s.mostUrgent, AlertStatus.overdue);
      expect(s.statusByLiving, {1: AlertStatus.overdue, 2: AlertStatus.today});
      final care = s.alerts.first.upcomingCare!;
      expect(care.eventId, 10);
      expect(care.type, HealthCareType.deworming);
      expect(s.alerts.last.action, AlertAction.water);
    });

    test('historique d\'arrosage', () {
      final h = WateringHistory.fromJson({
        'entries': [
          {'id': 3, 'wateredOn': '2026-12-01'},
        ],
        'frequencyDays': 7,
        'lastWateredOn': '2026-12-01',
        'nextDueOn': '2026-12-08',
      });
      expect(h.entries.single.wateredOn, DateTime(2026, 12, 1));
      expect(h.nextDueOn, DateTime(2026, 12, 8));
      expect(wateringRequest(DateTime(2026, 12, 5)), {
        'wateredOn': '2026-12-05',
      });
    });
  });

  group('cloche', () {
    Future<void> pumpBell(WidgetTester tester, AlertsSummary? s) =>
        tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: AlertBell(summary: s, onPressed: () {}),
            ),
          ),
        );

    Badge badge(WidgetTester tester) =>
        tester.widget<Badge>(find.byKey(const ValueKey('alert_badge')));

    AlertsSummary summaryOf(List<AlertStatus> statuses) => AlertsSummary(
      alerts: [
        for (final (i, s) in statuses.indexed)
          alert('A:$i', AlertType.health, s),
      ],
    );

    testWidgets('compte TOUTES les alertes, couleur de la plus urgente', (
      tester,
    ) async {
      await pumpBell(
        tester,
        summaryOf([AlertStatus.later, AlertStatus.overdue, AlertStatus.soon]),
      );
      expect(find.text('3'), findsOneWidget);
      expect(badge(tester).backgroundColor, AlertStatus.overdue.color);
    });

    testWidgets('seulement "plus tard" : pastille verte', (tester) async {
      await pumpBell(tester, summaryOf([AlertStatus.later]));
      expect(find.text('1'), findsOneWidget);
      expect(badge(tester).isLabelVisible, isTrue);
      expect(badge(tester).backgroundColor, AlertStatus.later.color);
    });

    testWidgets('cette semaine + plus tard : couleur "cette semaine"', (
      tester,
    ) async {
      await pumpBell(tester, summaryOf([AlertStatus.later, AlertStatus.soon]));
      expect(badge(tester).backgroundColor, AlertStatus.soon.color);
    });

    testWidgets('rien : pas de pastille', (tester) async {
      await pumpBell(tester, AlertsSummary.empty);
      expect(badge(tester).isLabelVisible, isFalse);
    });
  });

  group('écran Alerts', () {
    Future<List<int>> pumpAlerts(WidgetTester tester, FakeAlertsApi api) async {
      bigScreen(tester);
      final changes = <int>[];
      await tester.pumpWidget(
        MaterialApp(
          home: AlertsScreen(api: api, onChanged: () => changes.add(1)),
        ),
      );
      await tester.pumpAndSettle();
      return changes;
    }

    testWidgets('rien à faire : "All good!"', (tester) async {
      await pumpAlerts(tester, FakeAlertsApi());
      expect(find.text('All good!'), findsOneWidget);
    });

    testWidgets('sections dans l\'ordre d\'urgence', (tester) async {
      final api = FakeAlertsApi()
        ..alerts = AlertsSummary(
          alerts: [
            alert('HEALTH:1', AlertType.health, AlertStatus.overdue, dueIn: -2),
            alert(
              'WATERING:2',
              AlertType.watering,
              AlertStatus.today,
              livingId: 2,
              livingName: 'Albert',
              title: 'Water',
              action: AlertAction.water,
            ),
            alert(
              'BIRTHDAY:1:2027',
              AlertType.birthday,
              AlertStatus.later,
              title: 'Birthday',
              detail: 'Turns 4',
              dueIn: 20,
            ),
          ],
        );
      await pumpAlerts(tester, api);

      expect(find.text('OVERDUE'), findsOneWidget);
      expect(find.text('TODAY'), findsOneWidget);
      expect(find.text('THIS WEEK'), findsNothing);
      expect(find.text('LATER'), findsOneWidget);
      expect(find.text('Rex · Overdue by 2 days'), findsOneWidget);
      expect(find.text('Rex · In 20 days · Turns 4'), findsOneWidget);
      final overdue = tester.getTopLeft(find.text('OVERDUE')).dy;
      final later = tester.getTopLeft(find.text('LATER')).dy;
      expect(overdue, lessThan(later));
    });

    testWidgets('"Watered" : arrosage du jour, puis Undo', (tester) async {
      final api = FakeAlertsApi()
        ..alerts = AlertsSummary(
          alerts: [
            alert(
              'WATERING:2',
              AlertType.watering,
              AlertStatus.today,
              livingId: 2,
              livingName: 'Albert',
              title: 'Water',
              action: AlertAction.water,
            ),
          ],
        );
      final changes = await pumpAlerts(tester, api);

      await tester.tap(find.text('Watered'));
      await tester.pumpAndSettle();
      expect(api.added.single, (2, today()));
      expect(find.text('Albert watered'), findsOneWidget);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(api.deleted, [100]);
      expect(changes, hasLength(2));
    });

    testWidgets('"Done" sur un soin : bloc prérempli, puis enregistré', (
      tester,
    ) async {
      final api = FakeAlertsApi()
        ..alerts = AlertsSummary(
          alerts: [
            alert(
              'HEALTH:42',
              AlertType.health,
              AlertStatus.overdue,
              title: 'Flea & tick · NexGard',
              action: AlertAction.renewCare,
              careType: HealthCareType.fleaTick,
              careLabel: 'NexGard',
              dueIn: -1,
            ),
          ],
        );
      final changes = await pumpAlerts(tester, api);

      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text('New care'), findsOneWidget);
      expect(find.text('NexGard'), findsOneWidget); // nom prérempli

      await tester.tap(find.text('Save care'));
      await tester.pumpAndSettle();

      final req = api.careSaved.single;
      expect(req.type, HealthCareType.fleaTick);
      expect(req.label, 'NexGard');
      expect(req.doneOn, today());
      expect(changes, [1]);
    });

    testWidgets('anniversaire : pas de bouton d\'action', (tester) async {
      final api = FakeAlertsApi()
        ..alerts = AlertsSummary(
          alerts: [
            alert(
              'BIRTHDAY:1:2026',
              AlertType.birthday,
              AlertStatus.soon,
              title: 'Birthday',
              dueIn: 3,
            ),
          ],
        );
      await pumpAlerts(tester, api);
      expect(find.text('Done'), findsNothing);
      expect(find.text('Watered'), findsNothing);
    });
  });

  group('écran Watering', () {
    const albert = LivingDetail(
      id: 2,
      name: 'Albert',
      type: 'PLANT',
      wateringFrequencyDays: 7,
    );

    Future<List<int>> pumpWatering(
      WidgetTester tester,
      FakeAlertsApi api,
    ) async {
      bigScreen(tester);
      final changes = <int>[];
      await tester.pumpWidget(
        MaterialApp(
          home: WateringScreen(
            living: albert,
            api: api,
            onChanged: () => changes.add(1),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return changes;
    }

    testWidgets('jamais arrosée : à faire aujourd\'hui', (tester) async {
      await pumpWatering(tester, FakeAlertsApi());
      expect(find.text('Today (not tracked yet)'), findsOneWidget);
      expect(find.text('Every 7 days'), findsOneWidget);
      expect(find.text('No watering recorded yet.'), findsOneWidget);
    });

    testWidgets('"Watered today" : prochain arrosage dans 7 jours', (
      tester,
    ) async {
      final api = FakeAlertsApi();
      final changes = await pumpWatering(tester, api);

      await tester.tap(find.text('Watered today'));
      await tester.pumpAndSettle();

      expect(api.added.single.$2, today());
      expect(find.text('In 7 days'), findsOneWidget);
      expect(changes, [1]);
    });

    testWidgets('glisser un arrosage : supprimé après confirmation', (
      tester,
    ) async {
      final api = FakeAlertsApi()
        ..waterings[2] = [Watering(id: 5, wateredOn: inDays(-2))];
      await pumpWatering(tester, api);

      await tester.drag(
        find.byKey(const ValueKey('watering_5')),
        const Offset(-500, 0),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(api.deleted, [5]);
      expect(find.text('No watering recorded yet.'), findsOneWidget);
    });
  });
}
