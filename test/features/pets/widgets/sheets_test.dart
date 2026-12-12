import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:pawmade/core/api_exception.dart';
import 'package:pawmade/features/pets/models/expense.dart';
import 'package:pawmade/features/pets/models/favorite.dart';
import 'package:pawmade/features/pets/models/living_summary.dart';
import 'package:pawmade/features/pets/models/photo_upload.dart';
import 'package:pawmade/features/pets/models/weight_entry.dart';
import 'package:pawmade/features/pets/service/living_api.dart';
import 'package:pawmade/features/pets/widgets/expenses/expense_sheet.dart';
import 'package:pawmade/features/pets/widgets/favorites/favorite_sheet.dart';
import 'package:pawmade/features/pets/widgets/weight/add_weight_sheet.dart';

/// Faux back : enregistre ce que les blocs envoient.
class FakeSheetApi extends LivingApi {
  final expenses = <(int?, SaveExpenseRequest)>[];
  final weights = <CreateWeightEntryRequest>[];
  final favorites = <SaveFavoriteRequest>[];
  final uploads = <String>[];
  ApiException? error;

  @override
  Future<Expense> saveExpense(SaveExpenseRequest request, {int? id}) async {
    if (error != null) throw error!;
    expenses.add((id, request));
    return Expense(
      id: id ?? 1,
      livingId: request.livingId,
      livingName: 'Rex',
      amount: request.amount,
      category: request.category,
      label: request.label,
      spentOn: request.spentOn,
    );
  }

  @override
  Future<WeightEntry> addWeight(
    int livingId,
    CreateWeightEntryRequest request,
  ) async {
    if (error != null) throw error!;
    weights.add(request);
    return WeightEntry(
      id: 1,
      weight: request.weight,
      measuredOn: request.measuredOn,
      note: request.note,
    );
  }

  @override
  Future<PhotoUpload> uploadPhoto(
    int livingId, {
    required List<int> bytes,
    required String filename,
    DateTime? takenAt,
  }) async {
    uploads.add(filename);
    return PhotoUpload(id: 'up-${uploads.length}');
  }

  @override
  Future<FavoriteEntry> saveFavorite(
    int livingId,
    SaveFavoriteRequest request, {
    int? entryId,
  }) async {
    favorites.add(request);
    return FavoriteEntry(
      id: entryId ?? 1,
      livingId: livingId,
      category: request.category,
      sentiment: request.sentiment,
      title: request.title,
      notedOn: request.notedOn,
    );
  }
}

/// Ouvre un bloc depuis un bouton et garde ce qu'il renvoie.
Future<List<Object?>> pumpOpener(
  WidgetTester tester,
  Future<Object?> Function(BuildContext context) open,
) async {
  tester.view.physicalSize = const Size(1080, 4000);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final results = <Object?>[];
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async => results.add(await open(context)),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return results;
}

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text));
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

const rex = LivingSummary(id: 1, name: 'Rex', type: 'DOG');
const albert = LivingSummary(id: 2, name: 'Albert', type: 'PLANT');

void main() {
  group('validations', () {
    test('libellé de dépense : 100 caractères max', () {
      expect(validateExpenseLabel(null), isNull);
      expect(validateExpenseLabel('a' * 100), isNull);
      expect(validateExpenseLabel('a' * 101), 'Max 100 characters');
    });

    test('poids obligatoire puis règles du back', () {
      expect(validateRequiredWeight(''), 'Weight is required');
      expect(validateRequiredWeight('  '), 'Weight is required');
      expect(validateRequiredWeight('12,5'), isNull);
      expect(validateRequiredWeight('0'), isNotNull);
      expect(validateWeightNote('a' * 201), 'Max 200 characters');
      expect(validateWeightNote('a' * 200), isNull);
    });

    test('entrée du journal : titre obligatoire, note 1000 max', () {
      expect(validateFavoriteTitle(null), 'Required');
      expect(validateFavoriteTitle('   '), 'Required');
      expect(validateFavoriteTitle('a' * 101), 'Max 100 characters');
      expect(validateFavoriteTitle(' Duck '), isNull);
      expect(validateFavoriteNote('a' * 1001), 'Max 1000 characters');
      expect(validateFavoriteNote(null), isNull);
    });
  });

  group('bloc dépense', () {
    testWidgets('nouvelle dépense : virgule acceptée, animal proposé', (
      tester,
    ) async {
      final api = FakeSheetApi();
      final results = await pumpOpener(
        tester,
        (context) => showExpenseSheet(
          context,
          api: api,
          livings: const [rex, albert],
          livingId: 2,
        ),
      );
      expect(find.text('New expense'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).first, '42,9');
      await tester.tap(find.text('Vet'));
      await tapText(tester, 'Save expense');

      final (id, request) = api.expenses.single;
      expect(id, isNull);
      expect(request.amount, 42.9);
      expect(request.category, ExpenseCategory.vet);
      expect(request.livingId, 2);
      expect(request.label, isNull);
      expect(results.single, isA<Expense>());
    });

    testWidgets('montant vide : rien n\'est envoyé', (tester) async {
      final api = FakeSheetApi();
      await pumpOpener(
        tester,
        (context) => showExpenseSheet(context, api: api, livings: const [rex]),
      );
      await tapText(tester, 'Save expense');
      expect(find.text('Amount is required'), findsOneWidget);
      expect(api.expenses, isEmpty);
    });

    testWidgets('un seul animal : pas de choix d\'animal', (tester) async {
      await pumpOpener(
        tester,
        (context) => showExpenseSheet(
          context,
          api: FakeSheetApi(),
          livings: const [rex],
        ),
      );
      expect(find.byKey(const ValueKey('expense_pet')), findsNothing);
    });

    testWidgets('modification : pré-remplie, PUT avec l\'id', (tester) async {
      final api = FakeSheetApi();
      await pumpOpener(
        tester,
        (context) => showExpenseSheet(
          context,
          api: api,
          livings: const [rex, albert],
          existing: Expense(
            id: 9,
            livingId: 1,
            livingName: 'Rex',
            amount: 12.5,
            category: ExpenseCategory.toys,
            label: 'Ball',
            spentOn: DateTime(2026, 11, 3),
          ),
        ),
      );
      expect(find.text('Edit expense'), findsOneWidget);
      expect(find.text('12.50'), findsOneWidget);
      expect(find.text('Ball'), findsOneWidget);
      await tapText(tester, 'Save changes');

      final (id, request) = api.expenses.single;
      expect(id, 9);
      expect(request.category, ExpenseCategory.toys);
      expect(request.spentOn, DateTime(2026, 11, 3));
      expect(request.livingId, 1);
    });

    testWidgets('erreur du back : message affiché, bloc ouvert', (
      tester,
    ) async {
      final api = FakeSheetApi()..error = const ApiException('Server down');
      final results = await pumpOpener(
        tester,
        (context) => showExpenseSheet(context, api: api, livings: const [rex]),
      );
      await tester.enterText(find.byType(TextFormField).first, '10');
      await tapText(tester, 'Save expense');

      expect(find.text('Server down'), findsOneWidget);
      expect(find.text('New expense'), findsOneWidget);
      expect(results, isEmpty);
    });
  });

  group('bloc pesée', () {
    testWidgets('dernier poids en indice ; note nettoyée', (tester) async {
      final api = FakeSheetApi();
      final results = await pumpOpener(
        tester,
        (context) => showAddWeightSheet(
          context,
          api: api,
          livingId: 1,
          lastWeight: 12.5,
        ),
      );
      expect(find.textContaining('Last weigh-in'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).first, '13,2');
      await tester.enterText(find.byType(TextFormField).last, '   ');
      await tapText(tester, 'Save weigh-in');

      final request = api.weights.single;
      expect(request.weight, 13.2);
      expect(request.note, isNull);
      final now = DateTime.now();
      expect(request.measuredOn, DateTime(now.year, now.month, now.day));
      expect(results.single, isA<WeightEntry>());
    });

    testWidgets('poids vide : erreur, rien n\'est envoyé', (tester) async {
      final api = FakeSheetApi();
      await pumpOpener(
        tester,
        (context) => showAddWeightSheet(context, api: api, livingId: 1),
      );
      await tapText(tester, 'Save weigh-in');
      expect(find.text('Weight is required'), findsOneWidget);
      expect(api.weights, isEmpty);
    });
  });

  group('bloc entrée du journal', () {
    testWidgets('catégorie et sentiment proposés par l\'écran', (tester) async {
      final api = FakeSheetApi();
      await pumpOpener(
        tester,
        (context) => showFavoriteSheet(
          context,
          api: api,
          livingId: 1,
          category: FavoriteCategory.place,
          sentiment: FavoriteSentiment.dislikes,
        ),
      );
      await tester.enterText(
        find.byKey(const ValueKey('favorite_title')),
        'The vet',
      );
      await tapText(tester, 'Save entry');

      expect(api.favorites.single.category, FavoriteCategory.place);
      expect(api.favorites.single.sentiment, FavoriteSentiment.dislikes);
    });

    testWidgets('10 photos max : le bouton d\'ajout disparaît', (tester) async {
      final api = FakeSheetApi();
      await pumpOpener(
        tester,
        (context) => showFavoriteSheet(
          context,
          api: api,
          livingId: 1,
          pickImages: () async => [
            for (var i = 0; i < 12; i++)
              XFile.fromData(
                Uint8List.fromList([i]),
                name: 'p$i.jpg',
                path: 'p$i.jpg',
              ),
          ],
        ),
      );
      final add = find.byKey(const ValueKey('favorite_add_photo'));
      await tester.ensureVisible(add);
      await tester.tap(add);
      await tester.pumpAndSettle();
      expect(add, findsNothing);

      await tester.enterText(
        find.byKey(const ValueKey('favorite_title')),
        'Duck',
      );
      await tapText(tester, 'Save entry');
      expect(api.uploads, hasLength(maxEntryPhotos));
      expect(api.favorites.single.photoIds, hasLength(maxEntryPhotos));
    });

    testWidgets('modifier : retirer une photo la détache seulement', (
      tester,
    ) async {
      final api = FakeSheetApi();
      await pumpOpener(
        tester,
        (context) => showFavoriteSheet(
          context,
          api: api,
          livingId: 1,
          existing: FavoriteEntry(
            id: 4,
            livingId: 1,
            category: FavoriteCategory.toy,
            sentiment: FavoriteSentiment.loves,
            title: 'Duck',
            notedOn: DateTime(2026, 12, 1),
            photos: const [
              EntryPhoto(id: 'a'),
              EntryPhoto(id: 'b'),
            ],
          ),
        ),
      );
      final close = find.descendant(
        of: find.byKey(const ValueKey('favorite_photo_a')),
        matching: find.byIcon(Icons.close),
      );
      await tester.ensureVisible(close);
      await tester.tap(close);
      await tester.pumpAndSettle();
      await tapText(tester, 'Save changes');

      expect(api.favorites.single.photoIds, ['b']);
      expect(api.uploads, isEmpty);
    });
  });
}
