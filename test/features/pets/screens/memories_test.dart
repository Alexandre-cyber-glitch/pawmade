import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pawmade/features/pets/models/app_alert.dart';
import 'package:pawmade/features/pets/models/favorite.dart';
import 'package:pawmade/features/pets/models/memory.dart';
import 'package:pawmade/features/pets/screens/alerts_screen.dart';
import 'package:pawmade/features/pets/screens/memories_screen.dart';
import 'package:pawmade/features/pets/screens/photo_viewer_screen.dart';
import 'package:pawmade/features/pets/service/living_api.dart';
import 'package:pawmade/features/pets/widgets/alerts/alert_bell.dart';

/// Ce que renverrait `GET /api/memories` : il y a 1 an (photos + journal)
/// et il y a 3 ans (une entrée seule).
Map<String, dynamic> memoriesJson() => {
  'date': '2026-12-13',
  'years': [
    {
      'year': 2025,
      'yearsAgo': 1,
      'livings': [
        {
          'livingId': 1,
          'livingName': 'Rex',
          'coverUrl': '/api/photos/a/content',
          'photos': [
            {
              'id': 'a',
              'url': '/api/photos/a/content',
              'takenAt': '2025-12-13T08:00:00',
            },
            {
              'id': 'b',
              'url': '/api/photos/b/content',
              'takenAt': '2025-12-13T19:00:00',
            },
          ],
          'entries': [
            {
              'id': 7,
              'category': 'TOY',
              'sentiment': 'LOVES',
              'title': 'Squeaky duck',
              'note': 'Never lets go of it',
              'notedOn': '2025-12-13',
              'photoUrls': ['/api/photos/a/content'],
            },
          ],
        },
      ],
    },
    {
      'year': 2023,
      'yearsAgo': 3,
      'livings': [
        {
          'livingId': 1,
          'livingName': 'Rex',
          'photos': [],
          'entries': [
            {
              'id': 2,
              'category': 'SOMETHING_NEW', // catégorie inconnue -> Other
              'sentiment': 'DISLIKES',
              'title': 'Vacuum',
              'notedOn': '2023-12-13',
            },
          ],
        },
      ],
    },
  ],
};

class FakeMemoriesApi extends LivingApi {
  AlertsSummary alerts = AlertsSummary.empty;
  MemoryDay memories = MemoryDay.fromJson(memoriesJson());
  final asked = <DateTime>[];

  @override
  Future<AlertsSummary> findAlerts({
    int days = LivingApi.alertsHorizonDays,
  }) async => alerts;

  @override
  Future<MemoryDay> findMemories(DateTime date) async {
    asked.add(date);
    return memories;
  }
}

AppAlert memoryAlert({int year = 2025, String title = '1 year ago today'}) =>
    AppAlert(
      key: 'MEMORY:1:$year',
      type: AlertType.memory,
      status: AlertStatus.today,
      dueOn: DateTime(2026, 12, 13),
      livingId: 1,
      livingName: 'Rex',
      title: title,
      detail: '2 photos · 1 journal entry',
      action: AlertAction.openMemories,
    );

AppAlert reminder(AlertStatus status, {int livingId = 1}) => AppAlert(
  key: 'HEALTH:${status.name}',
  type: AlertType.health,
  status: status,
  dueOn: DateTime(2026, 12, 13),
  livingId: livingId,
  livingName: 'Rex',
  title: 'Deworming',
);

void bigScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

void main() {
  group('modèles', () {
    test('JSON des souvenirs', () {
      final day = MemoryDay.fromJson(memoriesJson());

      expect(day.date, DateTime(2026, 12, 13));
      expect(day.years.map((y) => y.label), ['1 year ago', '3 years ago']);
      final rex = day.years.first.livings.single;
      expect(rex.coverUrl, '/api/photos/a/content');
      // Les photos deviennent des photos de galerie, rattachées à l'animal
      // (la visionneuse en a besoin pour "avatar" / "cover").
      expect(rex.photos.map((p) => p.id), ['a', 'b']);
      expect(rex.photos.first.livingId, 1);
      expect(rex.photos.first.livingName, 'Rex');
      expect(rex.entries.single.category, FavoriteCategory.toy);
      expect(rex.entries.single.photoUrls, ['/api/photos/a/content']);

      final old = day.years.last.livings.single.entries.single;
      expect(old.category, FavoriteCategory.other);
      expect(old.sentiment, FavoriteSentiment.dislikes);
      expect(old.note, isNull);
      expect(old.photoUrls, isEmpty);
    });

    test('JSON vide ou incomplet', () {
      final day = MemoryDay.fromJson({'date': '2026-02-28'});
      expect(day.isEmpty, isTrue);
      expect(day.date, DateTime(2026, 2, 28));
    });

    test('dates', () {
      expect(isoDate(DateTime(2026, 3, 5)), '2026-03-05');
      expect(formatDayMonth(DateTime(2026, 12, 13)), '13 December');
    });

    test('un souvenir ne compte pas comme une urgence', () {
      final s = AlertsSummary.fromJson({
        'alerts': [
          {
            'key': 'MEMORY:1:2025',
            'type': 'MEMORY',
            'status': 'TODAY',
            'dueOn': '2026-12-13',
            'livingId': 1,
            'livingName': 'Rex',
            'title': '1 year ago today',
            'action': 'OPEN_MEMORIES',
          },
          {
            'key': 'WATERING:2',
            'type': 'WATERING',
            'status': 'SOON',
            'dueOn': '2026-12-15',
            'livingId': 2,
            'livingName': 'Albert',
            'title': 'Water',
            'action': 'WATER',
          },
        ],
        'soon': 1,
        'memories': 1,
      });

      expect(s.total, 2);
      expect(s.memories, 1);
      expect(s.urgent, 0);
      expect(s.memoryAlerts.single.action, AlertAction.openMemories);
      expect(s.reminders.single.type, AlertType.watering);
      expect(s.mostUrgent, AlertStatus.soon);
      // Pas de point sur le cercle de Rex pour un souvenir.
      expect(s.statusByLiving, {2: AlertStatus.soon});
    });
  });

  group('cloche', () {
    Badge badge(WidgetTester tester) =>
        tester.widget<Badge>(find.byKey(const ValueKey('alert_badge')));

    Future<void> pump(WidgetTester tester, AlertsSummary s) =>
        tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: AlertBell(summary: s, onPressed: () {}),
            ),
          ),
        );

    testWidgets('seulement des souvenirs : pastille violette', (tester) async {
      await pump(tester, AlertsSummary(alerts: [memoryAlert()], memories: 1));

      expect(find.text('1'), findsOneWidget);
      expect(badge(tester).backgroundColor, memoryColor);
      expect(find.byIcon(Icons.notifications_none_outlined), findsOneWidget);
    });

    testWidgets('un rappel garde sa couleur, le souvenir compte quand même', (
      tester,
    ) async {
      await pump(
        tester,
        AlertsSummary(alerts: [memoryAlert(), reminder(AlertStatus.overdue)]),
      );

      expect(find.text('2'), findsOneWidget);
      expect(badge(tester).backgroundColor, AlertStatus.overdue.color);
    });
  });

  group('écran Alerts', () {
    testWidgets('section "On this day" en premier, "See" ouvre les souvenirs', (
      tester,
    ) async {
      bigScreen(tester);
      final api = FakeMemoriesApi()
        ..alerts = AlertsSummary(
          alerts: [
            reminder(AlertStatus.overdue),
            memoryAlert(),
            memoryAlert(year: 2023, title: '3 years ago today'),
          ],
        );
      await tester.pumpWidget(MaterialApp(home: AlertsScreen(api: api)));
      await tester.pumpAndSettle();

      expect(find.text('ON THIS DAY'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('ON THIS DAY')).dy,
        lessThan(tester.getTopLeft(find.text('OVERDUE')).dy),
      );
      expect(find.text('1 year ago today'), findsOneWidget);
      expect(find.text('3 years ago today'), findsOneWidget);
      // Pas de "Today" redondant sous un souvenir.
      expect(find.text('Rex · 2 photos · 1 journal entry'), findsNWidgets(2));

      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('alert_MEMORY:1:2025')),
          matching: find.text('See'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(MemoriesScreen), findsOneWidget);
      expect(api.asked, [DateTime(2026, 12, 13)]);
    });
  });

  group('écran On this day', () {
    Future<FakeMemoriesApi> pumpScreen(
      WidgetTester tester, {
      MemoryDay? memories,
    }) async {
      bigScreen(tester);
      final api = FakeMemoriesApi();
      if (memories != null) api.memories = memories;
      await tester.pumpWidget(
        MaterialApp(
          home: MemoriesScreen(api: api, date: DateTime(2026, 12, 13)),
        ),
      );
      await tester.pumpAndSettle();
      return api;
    }

    testWidgets('années, photos et entrées du journal', (tester) async {
      await pumpScreen(tester);

      expect(find.text('On this day'), findsOneWidget);
      expect(find.text('13 December'), findsOneWidget);
      expect(find.text('1 YEAR AGO'), findsOneWidget);
      expect(find.text('3 YEARS AGO'), findsOneWidget);
      expect(find.text('· 2025'), findsOneWidget);
      expect(find.byKey(const ValueKey('memory_photo_a')), findsOneWidget);
      expect(find.byKey(const ValueKey('memory_photo_b')), findsOneWidget);
      expect(find.text('Squeaky duck'), findsOneWidget);
      expect(find.text('Never lets go of it'), findsOneWidget);
      expect(find.text('Loves · Toy'), findsOneWidget);
      expect(find.text('Vacuum'), findsOneWidget);
      expect(find.text('Dislikes · Other'), findsOneWidget);
    });

    testWidgets('toucher une photo ouvre la visionneuse dessus', (
      tester,
    ) async {
      await pumpScreen(tester);

      await tester.tap(find.byKey(const ValueKey('memory_photo_b')));
      await tester.pumpAndSettle();

      final viewer = tester.widget<PhotoViewerScreen>(
        find.byType(PhotoViewerScreen),
      );
      expect(viewer.initialIndex, 1);
      expect(viewer.photos.map((p) => p.id), ['a', 'b']);
    });

    testWidgets('aucun souvenir : message', (tester) async {
      await pumpScreen(tester, memories: MemoryDay(date: DateTime(2026, 1, 1)));

      expect(find.text('No memories today'), findsOneWidget);
    });
  });
}
