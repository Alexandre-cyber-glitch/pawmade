import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pawmade/core/api_exception.dart';
import 'package:pawmade/features/pets/models/app_alert.dart';
import 'package:pawmade/features/pets/models/create_living_request.dart';
import 'package:pawmade/features/pets/models/expense.dart';
import 'package:pawmade/features/pets/models/favorite.dart';
import 'package:pawmade/features/pets/models/gallery_photo.dart';
import 'package:pawmade/features/pets/models/health_event.dart';
import 'package:pawmade/features/pets/models/living_detail.dart';
import 'package:pawmade/features/pets/models/living_summary.dart';
import 'package:pawmade/features/pets/models/update_living_request.dart';
import 'package:pawmade/features/pets/models/watering.dart';
import 'package:pawmade/features/pets/models/weight_entry.dart';
import 'package:pawmade/features/pets/widgets/expenses/expense_section.dart';
import 'package:pawmade/features/pets/widgets/favorites/favorite_section.dart';
import 'package:pawmade/features/pets/widgets/gallery/gallery_section.dart';
import 'package:pawmade/features/pets/widgets/watering/watering_section.dart';
import 'package:pawmade/features/pets/widgets/health/health_section.dart';
import 'package:pawmade/features/pets/widgets/weight/weight_section.dart';
import 'package:pawmade/features/pets/screens/my_livings_screen.dart';
import 'package:pawmade/features/pets/service/living_api.dart';
import 'package:pawmade/features/pets/widgets/living_avatar_item.dart';
import 'package:pawmade/features/pets/widgets/living_detail_card.dart';

const summaries = [
  LivingSummary(id: 1, name: 'Warm Waffle', type: 'DOG'),
  LivingSummary(id: 2, name: 'Albert', type: 'PLANT'),
];

final details = {
  1: LivingDetail(
    id: 1,
    name: 'Warm Waffle',
    type: 'DOG',
    breed: 'GOLDEN_RETRIEVER',
    sex: 'MALE',
    weight: 12.5,
    birthDate: DateTime(2025, 6, 15),
  ),
  2: const LivingDetail(
    id: 2,
    name: 'Albert',
    type: 'PLANT',
    species: 'Monstera Deliciosa',
    wateringFrequencyDays: 7,
  ),
};

/// Fausse API pilotable : on choisit ce que renvoie chaque appel
/// et on compte les appels.
class FakeScreenApi extends LivingApi {
  Future<List<LivingSummary>> Function() onFindAll = () async => summaries;
  Future<LivingDetail> Function(int id) onFindById = (id) async => details[id]!;

  int findAllCalls = 0;
  final findByIdCalls = <int>[];

  @override
  Future<List<LivingSummary>> findAll() {
    findAllCalls++;
    return onFindAll();
  }

  @override
  Future<LivingDetail> findById(int id) {
    findByIdCalls.add(id);
    return onFindById(id);
  }

  @override
  Future<LivingDetail> update(int id, UpdateLivingRequest request) async {
    final json = request.toJson();
    return LivingDetail.fromJson({...json, 'id': id});
  }

  AlertsSummary alertsSummary = AlertsSummary(
    alerts: [
      AppAlert(
        key: 'HEALTH:5',
        type: AlertType.health,
        status: AlertStatus.overdue,
        dueOn: DateTime(2026, 12, 1),
        livingId: 1,
        livingName: 'Warm Waffle',
        title: 'Deworming',
        action: AlertAction.renewCare,
      ),
    ],
    overdue: 1,
  );
  int findAlertsCalls = 0;
  final wateredIds = <int>[];

  @override
  Future<AlertsSummary> findAlerts({
    int days = LivingApi.alertsHorizonDays,
  }) async {
    findAlertsCalls++;
    return alertsSummary;
  }

  @override
  Future<WateringHistory> findWaterings(int livingId) async =>
      const WateringHistory(entries: [], frequencyDays: 7);

  @override
  Future<Watering> addWatering(int livingId, DateTime wateredOn) async {
    wateredIds.add(livingId);
    return Watering(id: 1, wateredOn: wateredOn);
  }

  @override
  Future<ExpenseStats> expenseStats({
    int? livingId,
    required DateTime month,
    int months = 12,
  }) async => ExpenseStats(
    month: month,
    monthTotal: livingId == 1 ? 42.9 : 0,
    byCategory: const [],
    monthly: [
      for (var i = months - 1; i >= 0; i--)
        (
          DateTime(month.year, month.month - i),
          i == 0 && livingId == 1 ? 42.9 : 0,
        ),
    ],
  );

  @override
  Future<List<Expense>> findExpenses({
    int? livingId,
    required DateTime month,
  }) async => const [];

  @override
  Future<FavoriteJournal> findFavorites(int livingId) async => livingId != 1
      ? const FavoriteJournal()
      : FavoriteJournal(
          entries: [
            FavoriteEntry(
              id: 1,
              livingId: 1,
              category: FavoriteCategory.toy,
              sentiment: FavoriteSentiment.loves,
              title: 'Squeaky duck',
              notedOn: DateTime.now(),
            ),
          ],
          current: [
            FavoriteReign(
              category: FavoriteCategory.toy,
              title: 'Squeaky duck',
              since: DateTime.now(),
              days: 0,
              entryId: 1,
            ),
          ],
        );

  final deletedIds = <int>[];
  ApiException? deleteError;

  @override
  Future<void> deleteLiving(int id) async {
    if (deleteError != null) throw deleteError!;
    deletedIds.add(id);
  }

  int findGalleryCalls = 0;

  @override
  Future<List<GalleryPhoto>> findGallery(int livingId) async {
    findGalleryCalls++;
    return [
      for (var i = 0; i < 6; i++)
        GalleryPhoto(
          id: 'g$i',
          url: '/api/photos/g$i/content',
          takenAt: DateTime(2026, 11, 20 - i),
          livingId: livingId,
        ),
    ];
  }

  @override
  Future<PhotoPage> searchPhotos({
    int? livingId,
    int? year,
    int page = 0,
    int size = 60,
  }) async =>
      const PhotoPage(photos: [], page: 0, totalPages: 0, totalElements: 0);

  @override
  Future<List<int>> photoYears() async => const [];

  int findHealthCalls = 0;

  @override
  Future<HealthSummary> findHealth(int livingId) async {
    findHealthCalls++;
    final now = DateTime.now();
    return HealthSummary(
      upcoming: [
        UpcomingCare(
          eventId: 5,
          type: HealthCareType.deworming,
          dueOn: DateTime(now.year, now.month, now.day - 2),
        ),
      ],
      history: [
        HealthEvent(
          id: 5,
          type: HealthCareType.deworming,
          doneOn: DateTime(now.year, now.month - 3, now.day - 2),
        ),
      ],
    );
  }

  int findWeightsCalls = 0;
  @override
  Future<List<WeightEntry>> findWeights(int livingId) async {
    findWeightsCalls++;
    return [
      WeightEntry(id: 1, weight: 11.8, measuredOn: DateTime(2026, 10, 1)),
      WeightEntry(id: 2, weight: 12.5, measuredOn: DateTime(2026, 11, 1)),
    ];
  }

  final createRequests = <CreateLivingRequest>[];

  @override
  Future<LivingDetail> create(CreateLivingRequest request) async {
    createRequests.add(request);
    return LivingDetail.fromJson({...request.toJson(), 'id': 99});
  }
}

Future<void> pumpScreen(WidgetTester tester, FakeScreenApi api) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(home: MyLivingsScreen(api: api)));
}

/// Texte affiché sur la carte du milieu.
Finder cardText(String text) => find.descendant(
  of: find.byType(LivingDetailCard),
  matching: find.text(text),
);

/// Cercle (story) d'un living.
Finder circle(String name) => find.descendant(
  of: find.byType(LivingAvatarItem),
  matching: find.text(name),
);

void main() {
  testWidgets('chargement puis cercles + détail du premier', (tester) async {
    final api = FakeScreenApi();
    final list = Completer<List<LivingSummary>>();
    api.onFindAll = () => list.future;

    await pumpScreen(tester, api);
    // Template pendant le chargement : en-tête, 3 cercles fantômes,
    // bouton Add Pet, carte vide avec loader.
    expect(find.text('My Pets'), findsOneWidget);
    expect(find.byType(PlaceholderAvatar), findsNWidgets(3));
    expect(find.byType(AddLivingAvatar, skipOffstage: false), findsOneWidget);
    expect(find.byType(LivingDetailCardSkeleton), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    list.complete(summaries);
    await tester.pumpAndSettle();

    expect(find.byType(PlaceholderAvatar), findsNothing);
    expect(circle('Albert'), findsOneWidget);
    expect(api.findByIdCalls, [1]); // seul le sélectionné est chargé
    expect(cardText('Warm Waffle'), findsOneWidget);
    expect(cardText('Golden Retriever'), findsOneWidget);
  });

  testWidgets('clic sur un cercle : recharge le détail de ce living', (
    tester,
  ) async {
    final api = FakeScreenApi();
    await pumpScreen(tester, api);
    await tester.pumpAndSettle();

    await tester.tap(circle('Albert'));
    await tester.pumpAndSettle();

    expect(api.findByIdCalls, [1, 2]);
    expect(cardText('Monstera Deliciosa'), findsOneWidget);
    expect(cardText('Every 7 days'), findsOneWidget);

    // Re-cliquer refait un appel : infos toujours à jour.
    await tester.tap(circle('Albert'));
    await tester.pumpAndSettle();
    expect(api.findByIdCalls, [1, 2, 2]);
  });

  testWidgets('liste vide : template avec Add Pet + message', (tester) async {
    final api = FakeScreenApi()..onFindAll = () async => [];
    await pumpScreen(tester, api);
    await tester.pumpAndSettle();

    expect(find.text('My Pets'), findsOneWidget);
    expect(find.byType(AddLivingAvatar), findsOneWidget);
    expect(find.text('Aucun compagnon pour l\'instant'), findsOneWidget);
    expect(find.text('Réessayer'), findsNothing); // rien à réessayer
    expect(api.findByIdCalls, isEmpty);
  });

  testWidgets('serveur injoignable : template + Réessayer qui relance', (
    tester,
  ) async {
    final api = FakeScreenApi()
      ..onFindAll = () async => throw const ApiException('down');
    await pumpScreen(tester, api);
    await tester.pumpAndSettle(); // pas d'animation infinie hors ligne

    // La mise en page reste là : en-tête, cercles fantômes, carte vide.
    expect(find.text('My Pets'), findsOneWidget);
    expect(find.byType(PlaceholderAvatar), findsNWidgets(3));
    expect(find.byType(AddLivingAvatar, skipOffstage: false), findsOneWidget);
    expect(find.text('Impossible de joindre le serveur'), findsOneWidget);
    expect(find.byIcon(Icons.cloud_off_rounded), findsOneWidget);
    expect(tester.takeException(), isNull);

    api.onFindAll = () async => summaries;
    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();

    expect(api.findAllCalls, 2);
    expect(find.byType(PlaceholderAvatar), findsNothing);
    expect(cardText('Warm Waffle'), findsOneWidget);
  });

  testWidgets('serveur injoignable : tirer vers le bas relance aussi', (
    tester,
  ) async {
    final api = FakeScreenApi()
      ..onFindAll = () async => throw const ApiException('down');
    await pumpScreen(tester, api);
    await tester.pumpAndSettle();

    api.onFindAll = () async => summaries;
    await tester.fling(find.text('My Pets'), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();

    expect(api.findAllCalls, 2);
    expect(circle('Albert'), findsOneWidget);
  });

  testWidgets('erreur de détail : message + Réessayer, cercles visibles', (
    tester,
  ) async {
    final api = FakeScreenApi()
      ..onFindById = (_) async => throw const ApiException('down');
    await pumpScreen(tester, api);
    await tester.pumpAndSettle();

    expect(find.text('Impossible de charger le détail'), findsOneWidget);
    expect(find.byType(LivingDetailCardSkeleton), findsOneWidget);
    expect(circle('Albert'), findsOneWidget);

    api.onFindById = (id) async => details[id]!;
    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();

    expect(cardText('Warm Waffle'), findsOneWidget);
  });

  testWidgets('édition : carte et cercle mis à jour sans recharger', (
    tester,
  ) async {
    final api = FakeScreenApi();
    await pumpScreen(tester, api);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    expect(find.text('Edit Warm Waffle'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextFormField, 'Name'), 'Buddy');
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();

    expect(find.text('Save changes'), findsNothing); // bloc fermé
    expect(cardText('Buddy'), findsOneWidget);
    expect(find.text('Buddy'), findsNWidgets(2)); // carte + cercle
    expect(find.text('Warm Waffle'), findsNothing);
    expect(find.text('Buddy updated'), findsOneWidget); // SnackBar
    expect(api.findAllCalls, 1); // pas de rechargement réseau
    expect(api.findByIdCalls, [1]);
  });

  group('swipe sur la carte', () {
    const left = Offset(-200, 0);
    const right = Offset(200, 0);

    testWidgets('gauche -> suivant, droite -> précédent', (tester) async {
      final api = FakeScreenApi();
      await pumpScreen(tester, api);
      await tester.pumpAndSettle();

      await tester.fling(find.byType(LivingDetailCard), left, 1000);
      await tester.pumpAndSettle();
      expect(cardText('Albert'), findsOneWidget);

      await tester.fling(find.byType(LivingDetailCard), right, 1000);
      await tester.pumpAndSettle();
      expect(cardText('Warm Waffle'), findsOneWidget);
      expect(api.findByIdCalls, [1, 2, 1]);
    });

    testWidgets('aux extrémités : rien ne se passe', (tester) async {
      final api = FakeScreenApi();
      await pumpScreen(tester, api);
      await tester.pumpAndSettle();

      await tester.fling(find.byType(LivingDetailCard), right, 1000);
      await tester.pumpAndSettle();
      expect(api.findByIdCalls, [1]);

      await tester.fling(find.byType(LivingDetailCard), left, 1000);
      await tester.pumpAndSettle();
      await tester.fling(find.byType(LivingDetailCard), left, 1000);
      await tester.pumpAndSettle();
      expect(api.findByIdCalls, [1, 2]);
    });

    testWidgets('glissement lent : long accepté, court ignoré', (tester) async {
      final api = FakeScreenApi();
      await pumpScreen(tester, api);
      await tester.pumpAndSettle();

      Future<void> slowDrag(double dx) async {
        await tester.timedDrag(
          find.byType(LivingDetailCard),
          Offset(dx, 0),
          const Duration(seconds: 1),
        );
        await tester.pumpAndSettle();
      }

      await slowDrag(-50);
      expect(api.findByIdCalls, [1]);
      await slowDrag(-200);
      expect(api.findByIdCalls, [1, 2]);
    });

    testWidgets('la rangée défile pour montrer le cercle choisi', (
      tester,
    ) async {
      final many = [
        for (var i = 1; i <= 6; i++)
          LivingSummary(id: i, name: 'Pet $i', type: 'DOG'),
      ];
      final api = FakeScreenApi()
        ..onFindAll = (() async => many)
        ..onFindById = (id) async =>
            LivingDetail(id: id, name: 'Pet $id', type: 'DOG');
      await pumpScreen(tester, api);
      await tester.pumpAndSettle();

      for (var i = 0; i < 5; i++) {
        await tester.fling(find.byType(LivingDetailCard), left, 1000);
        await tester.pumpAndSettle();
      }

      expect(cardText('Pet 6'), findsOneWidget);
      expect(circle('Pet 6').hitTestable(), findsOneWidget); // bien visible
    });
  });

  group('Add Pet', () {
    Future<void> createRex(WidgetTester tester) async {
      await tester.tap(find.byType(AddLivingAvatar, skipOffstage: false));
      await tester.pumpAndSettle();
      expect(find.text('New companion'), findsOneWidget);

      await tester.enterText(find.widgetWithText(TextFormField, 'Name'), 'Rex');
      await tester.tap(find.text('Add dog'));
      await tester.pumpAndSettle();
    }

    testWidgets('nouveau cercle ajouté, sélectionné, sans recharger', (
      tester,
    ) async {
      final api = FakeScreenApi();
      await pumpScreen(tester, api);
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byType(AddLivingAvatar, skipOffstage: false),
      );
      await tester.pumpAndSettle();

      await createRex(tester);

      expect(api.createRequests.single.name, 'Rex');
      expect(find.text('New companion'), findsNothing); // bloc fermé
      expect(cardText('Rex'), findsOneWidget); // carte du nouveau
      expect(circle('Rex').hitTestable(), findsOneWidget); // cercle visible
      expect(find.text('Rex added'), findsOneWidget); // SnackBar
      expect(find.text('Add photo'), findsOneWidget); // action SnackBar
      expect(api.findAllCalls, 1); // pas de rechargement
      expect(api.findByIdCalls, [1]); // détail déjà connu : pas de GET
    });

    testWidgets('liste vide : le premier compagnon remplace le message', (
      tester,
    ) async {
      final api = FakeScreenApi()..onFindAll = () async => [];
      await pumpScreen(tester, api);
      await tester.pumpAndSettle();
      expect(find.text("Aucun compagnon pour l'instant"), findsOneWidget);

      await createRex(tester);

      expect(find.text("Aucun compagnon pour l'instant"), findsNothing);
      expect(cardText('Rex'), findsOneWidget);
    });

    testWidgets('action "Add photo" : ouvre le bloc d\'édition du nouveau', (
      tester,
    ) async {
      final api = FakeScreenApi()..onFindAll = () async => [];
      await pumpScreen(tester, api);
      await tester.pumpAndSettle();

      await createRex(tester);
      await tester.tap(find.text('Add photo'));
      await tester.pumpAndSettle();

      expect(find.text('Edit Rex'), findsOneWidget);
      expect(find.text('Change cover'), findsOneWidget);
    });
  });

  group('rubrique poids', () {
    testWidgets('chien : rubrique avec dernier poids et écart', (tester) async {
      final api = FakeScreenApi();
      await pumpScreen(tester, api);
      await tester.pumpAndSettle();

      expect(find.byType(WeightSection), findsOneWidget);
      expect(find.text('Weight'), findsOneWidget);
      expect(find.text('12.5 kg · +0.7 kg'), findsOneWidget);
      expect(api.findWeightsCalls, 1);
    });

    testWidgets('plante : pas de rubrique poids', (tester) async {
      final api = FakeScreenApi();
      await pumpScreen(tester, api);
      await tester.pumpAndSettle();

      await tester.tap(circle('Albert'));
      await tester.pumpAndSettle();
      expect(find.byType(WeightSection), findsNothing);
    });

    testWidgets('tap : ouvre l\'écran Weight du chien', (tester) async {
      final api = FakeScreenApi();
      await pumpScreen(tester, api);
      await tester.pumpAndSettle();

      await tester.tap(find.byType(WeightSection));
      await tester.pumpAndSettle();

      expect(find.text('Warm Waffle · Weight'), findsOneWidget);
      expect(find.text('Add weigh-in'), findsOneWidget);
    });
  });

  group('rubrique santé', () {
    testWidgets('chien : rappel le plus urgent, en retard', (tester) async {
      final api = FakeScreenApi();
      await pumpScreen(tester, api);
      await tester.pumpAndSettle();

      expect(find.byType(HealthSection), findsOneWidget);
      expect(find.text('Deworming · Overdue by 2 days'), findsOneWidget);
      expect(api.findHealthCalls, 1);
    });

    testWidgets('plante : pas de rubrique santé', (tester) async {
      final api = FakeScreenApi();
      await pumpScreen(tester, api);
      await tester.pumpAndSettle();

      await tester.tap(circle('Albert'));
      await tester.pumpAndSettle();
      expect(find.byType(HealthSection), findsNothing);
    });

    testWidgets('tap : ouvre le carnet de santé', (tester) async {
      final api = FakeScreenApi();
      await pumpScreen(tester, api);
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byType(HealthSection));
      await tester.tap(find.byType(HealthSection));
      await tester.pumpAndSettle();

      expect(find.text('Warm Waffle · Health'), findsOneWidget);
      expect(find.text('Add care'), findsOneWidget);
    });
  });

  group('fluidité (cache)', () {
    testWidgets(
      'revenir sur un animal déjà vu : carte immédiate, puis à jour',
      (tester) async {
        final api = FakeScreenApi();
        await pumpScreen(tester, api);
        await tester.pumpAndSettle();
        await tester.tap(circle('Albert'));
        await tester.pumpAndSettle();

        // Le serveur répond lentement pour Warm Waffle.
        final slow = Completer<LivingDetail>();
        api.onFindById = (id) => slow.future;
        await tester.tap(circle('Warm Waffle'));
        await tester.pump();

        // Pas de carte vide : la version en cache s'affiche tout de suite.
        expect(cardText('Warm Waffle'), findsOneWidget);
        expect(find.byType(LivingDetailCardSkeleton), findsNothing);

        // Puis la version fraîche du serveur la remplace.
        slow.complete(LivingDetail(id: 1, name: 'Warm Waffle 2', type: 'DOG'));
        await tester.pumpAndSettle();
        expect(cardText('Warm Waffle 2'), findsOneWidget);
        expect(api.findByIdCalls, [1, 2, 1]);
      },
    );

    testWidgets('hors ligne : la version en cache reste affichée', (
      tester,
    ) async {
      final api = FakeScreenApi();
      await pumpScreen(tester, api);
      await tester.pumpAndSettle();
      await tester.tap(circle('Albert'));
      await tester.pumpAndSettle();

      api.onFindById = (_) async => throw const ApiException('down');
      await tester.tap(circle('Warm Waffle'));
      await tester.pumpAndSettle();

      expect(cardText('Warm Waffle'), findsOneWidget);
      expect(find.text('Impossible de charger le détail'), findsNothing);
    });
  });

  testWidgets('hors ligne : bandeau visible, données gardées affichées', (
    tester,
  ) async {
    final api = FakeScreenApi();
    await pumpScreen(tester, api);
    await tester.pumpAndSettle();
    expect(find.text('Offline · showing saved data'), findsNothing);

    api.offline.value = true; // l'API sert sa mémoire
    await tester.pumpAndSettle();

    expect(find.text('Offline · showing saved data'), findsOneWidget);
    expect(cardText('Warm Waffle'), findsOneWidget);
  });

  group('rubrique photos', () {
    testWidgets('chien : nombre de photos et vignettes', (tester) async {
      final api = FakeScreenApi();
      await pumpScreen(tester, api);
      await tester.pumpAndSettle();

      expect(find.byType(GallerySection), findsOneWidget);
      expect(find.text('6 photos'), findsOneWidget);
      expect(find.text('+3'), findsOneWidget); // 4e vignette : 3 de plus
    });

    testWidgets('plante : a aussi sa galerie', (tester) async {
      final api = FakeScreenApi();
      await pumpScreen(tester, api);
      await tester.pumpAndSettle();

      await tester.tap(circle('Albert'));
      await tester.pumpAndSettle();
      expect(find.byType(GallerySection), findsOneWidget);
    });

    testWidgets('tap : ouvre la galerie de l\'animal', (tester) async {
      final api = FakeScreenApi();
      await pumpScreen(tester, api);
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byType(GallerySection));
      await tester.tap(find.byType(GallerySection));
      await tester.pumpAndSettle();
      expect(find.text('Warm Waffle · Photos'), findsOneWidget);
    });

    testWidgets('bouton d\'en-tête : ouvre All photos', (tester) async {
      final api = FakeScreenApi();
      await pumpScreen(tester, api);
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('All photos'));
      await tester.pumpAndSettle();
      expect(find.text('All photos'), findsOneWidget);
      expect(find.text('All pets'), findsOneWidget);
    });
  });

  group('supprimer un animal', () {
    Future<FakeScreenApi> ready(WidgetTester tester) async {
      final api = FakeScreenApi();
      await pumpScreen(tester, api);
      await tester.pumpAndSettle();
      return api;
    }

    testWidgets('appui long : confirmation, annuler ne supprime rien', (
      tester,
    ) async {
      final api = await ready(tester);

      await tester.longPress(circle('Albert'));
      await tester.pumpAndSettle();
      expect(find.text('Delete Albert?'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(api.deletedIds, isEmpty);
      expect(circle('Albert'), findsOneWidget);
    });

    testWidgets(
      'supprimer le sélectionné : cercle retiré, voisin sélectionné',
      (tester) async {
        final api = await ready(tester);

        await tester.longPress(circle('Warm Waffle'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(TextButton, 'Delete'));
        await tester.pumpAndSettle();

        expect(api.deletedIds, [1]);
        expect(circle('Warm Waffle'), findsNothing);
        expect(find.text('Warm Waffle deleted'), findsOneWidget);
        // Albert (le voisin) est maintenant affiché.
        expect(cardText('Monstera Deliciosa'), findsOneWidget);
      },
    );

    testWidgets('supprimer le dernier : écran "aucun compagnon"', (
      tester,
    ) async {
      final api = await ready(tester);

      for (final name in ['Warm Waffle', 'Albert']) {
        await tester.longPress(circle(name));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(TextButton, 'Delete'));
        await tester.pumpAndSettle();
      }

      expect(api.deletedIds, [1, 2]);
      expect(find.text("Aucun compagnon pour l'instant"), findsOneWidget);
    });

    testWidgets('refus du back : message, rien ne bouge', (tester) async {
      (await ready(tester)).deleteError = const ApiException(
        'Server error (500).',
      );

      await tester.longPress(circle('Albert'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(find.text('Server error (500).'), findsOneWidget);
      expect(circle('Albert'), findsOneWidget);
    });

    testWidgets('depuis le bloc Edit : bouton "Delete Warm Waffle"', (
      tester,
    ) async {
      final api = await ready(tester);

      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Delete Warm Waffle'));
      await tester.tap(find.text('Delete Warm Waffle'));
      await tester.pumpAndSettle();

      expect(find.text('Edit Warm Waffle'), findsNothing); // bloc fermé
      expect(find.text('Delete Warm Waffle?'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(api.deletedIds, [1]);
      expect(circle('Warm Waffle'), findsNothing);
    });
  });

  group('alertes', () {
    testWidgets('cloche : pastille + point rouge sur le cercle concerné', (
      tester,
    ) async {
      final api = FakeScreenApi();
      await pumpScreen(tester, api);
      await tester.pumpAndSettle();

      expect(find.byTooltip('Alerts'), findsOneWidget);
      expect(find.text('1'), findsWidgets); // pastille de la cloche
      final dot = find.byKey(const ValueKey('alert_dot'));
      expect(dot, findsOneWidget);
      expect(
        find.ancestor(of: dot, matching: find.byType(LivingAvatarItem)),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.ancestor(of: dot, matching: find.byType(LivingAvatarItem)),
          matching: find.text('Warm Waffle'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('alerte lointaine : point vert sur le cercle', (tester) async {
      final api = FakeScreenApi()
        ..alertsSummary = AlertsSummary(
          alerts: [
            AppAlert(
              key: 'HEALTH:9',
              type: AlertType.health,
              status: AlertStatus.later,
              dueOn: DateTime(2027, 6, 1),
              livingId: 1,
              livingName: 'Warm Waffle',
              title: 'Vaccine',
            ),
          ],
        );
      await pumpScreen(tester, api);
      await tester.pumpAndSettle();

      final dot = tester.widget<Container>(
        find.byKey(const ValueKey('alert_dot')),
      );
      expect((dot.decoration! as BoxDecoration).color, AlertStatus.later.color);
    });

    testWidgets('aucune alerte : pas de point', (tester) async {
      final api = FakeScreenApi()..alertsSummary = AlertsSummary.empty;
      await pumpScreen(tester, api);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('alert_dot')), findsNothing);
    });

    testWidgets('cloche : ouvre l\'écran Alerts', (tester) async {
      final api = FakeScreenApi();
      await pumpScreen(tester, api);
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Alerts'));
      await tester.pumpAndSettle();
      expect(find.text('OVERDUE'), findsOneWidget);
      expect(find.text('Deworming'), findsOneWidget);
    });

    testWidgets('plante : rubrique Watering, "Watered" en un tap', (
      tester,
    ) async {
      final api = FakeScreenApi();
      await pumpScreen(tester, api);
      await tester.pumpAndSettle();

      await tester.tap(circle('Albert'));
      await tester.pumpAndSettle();
      expect(find.byType(WateringSection), findsOneWidget);
      final callsBefore = api.findAlertsCalls;

      await tester.tap(find.byKey(const ValueKey('water_now_button')));
      await tester.pumpAndSettle();

      expect(api.wateredIds, [2]);
      expect(find.text('Albert watered'), findsOneWidget);
      expect(api.findAlertsCalls, greaterThan(callsBefore)); // cloche à jour
    });

    testWidgets('chien : pas de rubrique Watering', (tester) async {
      final api = FakeScreenApi();
      await pumpScreen(tester, api);
      await tester.pumpAndSettle();
      expect(find.byType(WateringSection), findsNothing);
    });
  });

  group('rubrique dépenses', () {
    testWidgets('total du mois sur la carte', (tester) async {
      final api = FakeScreenApi();
      await pumpScreen(tester, api);
      await tester.pumpAndSettle();

      expect(find.byType(ExpenseSection), findsOneWidget);
      expect(find.text('This month: 42.90 €'), findsOneWidget);
    });

    testWidgets('aucune dépense : invitation à en ajouter', (tester) async {
      final api = FakeScreenApi();
      await pumpScreen(tester, api);
      await tester.pumpAndSettle();
      await tester.tap(circle('Albert'));
      await tester.pumpAndSettle();

      expect(find.text('No expenses yet · tap to add'), findsOneWidget);
    });

    testWidgets('tap : écran Expenses filtré sur l\'animal', (tester) async {
      final api = FakeScreenApi();
      await pumpScreen(tester, api);
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byType(ExpenseSection));
      await tester.tap(find.byType(ExpenseSection));
      await tester.pumpAndSettle();

      expect(find.text('Expenses'), findsWidgets);
      final chip = tester.widget<ChoiceChip>(
        find.byKey(const ValueKey('expense_filter_1')),
      );
      expect(chip.selected, isTrue);
    });
  });

  group('rubrique préférences', () {
    testWidgets('préférée actuelle en pastille sur la carte', (tester) async {
      final api = FakeScreenApi();
      await pumpScreen(tester, api);
      await tester.pumpAndSettle();

      expect(find.byType(FavoriteSection), findsOneWidget);
      expect(find.text('1 entry · last today'), findsOneWidget);
      expect(find.text('Squeaky duck'), findsOneWidget);
    });

    testWidgets('journal vide : invitation à commencer', (tester) async {
      final api = FakeScreenApi();
      await pumpScreen(tester, api);
      await tester.pumpAndSettle();
      await tester.tap(circle('Albert'));
      await tester.pumpAndSettle();

      expect(find.text('No entries yet · tap to start'), findsOneWidget);
    });

    testWidgets('tap : journal de l\'animal', (tester) async {
      final api = FakeScreenApi();
      await pumpScreen(tester, api);
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byType(FavoriteSection));
      await tester.tap(find.byType(FavoriteSection));
      await tester.pumpAndSettle();

      expect(find.textContaining('\'s favorites'), findsOneWidget);
      expect(find.text('RIGHT NOW'), findsOneWidget);
    });
  });
}
