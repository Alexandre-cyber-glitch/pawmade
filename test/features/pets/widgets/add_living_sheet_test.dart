import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pawmade/core/api_exception.dart';
import 'package:pawmade/features/pets/models/create_living_request.dart';
import 'package:pawmade/features/pets/models/living_detail.dart';
import 'package:pawmade/features/pets/models/living_summary.dart';
import 'package:pawmade/features/pets/service/living_api.dart';
import 'package:pawmade/features/pets/widgets/edit/add_living_sheet.dart';

/// Fausse API : garde la requête reçue, renvoie le living "créé" (id 42).
class FakeCreateApi extends LivingApi {
  CreateLivingRequest? lastRequest;
  ApiException? errorToThrow;

  @override
  Future<LivingDetail> create(CreateLivingRequest request) async {
    lastRequest = request;
    if (errorToThrow != null) throw errorToThrow!;
    return LivingDetail.fromJson({...request.toJson(), 'id': 42});
  }
}

Future<List<LivingDetail?>> openSheet(
  WidgetTester tester,
  FakeCreateApi api,
) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);

  final results = <LivingDetail?>[];
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () async =>
                  results.add(await showAddLivingSheet(context, api: api)),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return results;
}

Finder field(String label) => find.widgetWithText(TextFormField, label);

void main() {
  testWidgets('par défaut : chien, champs chien, formulaire vide', (
    tester,
  ) async {
    await openSheet(tester, FakeCreateApi());

    expect(find.text('New companion'), findsOneWidget);
    expect(find.text('Add dog'), findsOneWidget);
    expect(find.text('Breed'), findsOneWidget);
    expect(find.text('Weight'), findsOneWidget);
    expect(find.text('Species'), findsNothing);
    expect(find.text('You can add photos right after.'), findsOneWidget);
  });

  testWidgets('crée un chien : bonne requête, bloc fermé, résultat renvoyé', (
    tester,
  ) async {
    final api = FakeCreateApi();
    final results = await openSheet(tester, api);

    await tester.enterText(field('Name'), '  Rex  ');
    await tester.enterText(field('Weight'), '20,5');
    await tester.tap(find.text('Male'));
    await tester.pump();
    await tester.tap(find.text('Add dog'));
    await tester.pumpAndSettle();

    final req = api.lastRequest as CreateDogRequest;
    expect(req.name, 'Rex'); // espaces retirés
    expect(req.weight, 20.5); // virgule acceptée
    expect(req.sex, 'MALE');
    expect(req.toJson()['type'], 'DOG');

    expect(find.text('New companion'), findsNothing); // bloc fermé
    expect(results.single?.id, 42);
    expect(results.single?.name, 'Rex');
  });

  testWidgets('passer en plante : champs plante, le nom est gardé', (
    tester,
  ) async {
    final api = FakeCreateApi();
    await openSheet(tester, api);

    await tester.enterText(field('Name'), 'Ficus');
    await tester.tap(find.text('Plant'));
    await tester.pumpAndSettle();

    expect(find.text('Add plant'), findsOneWidget);
    expect(find.text('Species'), findsOneWidget);
    expect(find.text('Breed'), findsNothing);
    expect(find.text('Ficus'), findsOneWidget); // nom conservé

    await tester.enterText(field('Watering every'), '5');
    await tester.tap(find.text('Add plant'));
    await tester.pumpAndSettle();

    final req = api.lastRequest as CreatePlantRequest;
    expect(req.name, 'Ficus');
    expect(req.wateringFrequencyDays, 5);
    expect(req.toJson()['type'], 'PLANT');
  });

  testWidgets('nom vide : pas d\'appel, erreur sous le champ', (tester) async {
    final api = FakeCreateApi();
    final results = await openSheet(tester, api);

    await tester.tap(find.text('Add dog'));
    await tester.pumpAndSettle();

    expect(api.lastRequest, isNull);
    expect(find.text('Name is required'), findsOneWidget);
    expect(results, isEmpty);
  });

  testWidgets('erreur du back : bandeau rouge, bloc ouvert', (tester) async {
    final api = FakeCreateApi()
      ..errorToThrow = const ApiException('name: must not be blank');
    final results = await openSheet(tester, api);

    await tester.enterText(field('Name'), 'Rex');
    await tester.tap(find.text('Add dog'));
    await tester.pumpAndSettle();

    expect(find.text('name: must not be blank'), findsOneWidget);
    expect(find.text('New companion'), findsOneWidget);
    expect(results, isEmpty);
  });

  testWidgets('fermer sans créer : null', (tester) async {
    final api = FakeCreateApi();
    final results = await openSheet(tester, api);

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();

    expect(results, [null]);
    expect(api.lastRequest, isNull);
  });

  group('modèles de création', () {
    test('chien : JSON attendu par le back (null explicites)', () {
      expect(
        CreateDogRequest(name: 'Rex', birthDate: DateTime(2024, 3, 1)).toJson(),
        {
          'type': 'DOG',
          'name': 'Rex',
          'birthDate': '2024-03-01',
          'sex': null,
          'weight': null,
          'breed': null,
        },
      );
    });

    test('plante : JSON attendu par le back', () {
      expect(
        const CreatePlantRequest(
          name: 'Ficus',
          species: 'Ficus lyrata',
          wateringFrequencyDays: 5,
        ).toJson(),
        {
          'type': 'PLANT',
          'name': 'Ficus',
          'acquisitionDate': null,
          'species': 'Ficus lyrata',
          'wateringFrequencyDays': 5,
        },
      );
    });

    test('LivingSummary.fromDetail : version cercle du détail', () {
      final s = LivingSummary.fromDetail(
        const LivingDetail(
          id: 7,
          name: 'Rex',
          type: 'DOG',
          avatarUrl: '/api/photos/a/content',
          coverUrl: '/api/photos/c/content',
        ),
      );
      expect(s.id, 7);
      expect(s.name, 'Rex');
      expect(s.type, 'DOG');
      expect(s.avatarUrl, '/api/photos/a/content');
    });
  });
}
