import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:pawmade/core/api_exception.dart';
import 'package:pawmade/features/pets/models/favorite.dart';
import 'package:pawmade/features/pets/models/photo_upload.dart';
import 'package:pawmade/features/pets/screens/favorites_screen.dart';
import 'package:pawmade/features/pets/screens/gallery_screen.dart'
    show PickImages;
import 'package:pawmade/features/pets/service/living_api.dart';

/// Faux back en mémoire. [journal] est renvoyé tel quel ; une entrée
/// enregistrée est ajoutée à ses entrées.
class FakeFavoriteApi extends LivingApi {
  FavoriteJournal journal;
  final saved = <(int?, SaveFavoriteRequest)>[];
  final deleted = <int>[];
  final uploads = <String>[];
  ApiException? saveError;
  var _next = 100;

  FakeFavoriteApi([this.journal = const FavoriteJournal()]);

  @override
  Future<FavoriteJournal> findFavorites(int livingId) async => journal;

  @override
  Future<PhotoUpload> uploadPhoto(
    int livingId, {
    required List<int> bytes,
    required String filename,
    DateTime? takenAt,
  }) async {
    uploads.add(filename);
    return PhotoUpload(id: 'photo-${uploads.length}');
  }

  @override
  Future<FavoriteEntry> saveFavorite(
    int livingId,
    SaveFavoriteRequest request, {
    int? entryId,
  }) async {
    if (saveError != null) throw saveError!;
    saved.add((entryId, request));
    final entry = FavoriteEntry(
      id: entryId ?? _next++,
      livingId: livingId,
      category: request.category,
      sentiment: request.sentiment,
      title: request.title,
      note: request.note,
      notedOn: request.notedOn,
      photos: [for (final id in request.photoIds) EntryPhoto(id: id)],
    );
    journal = FavoriteJournal(
      entries: [
        entry,
        for (final e in journal.entries)
          if (e.id != entry.id) e,
      ],
      current: journal.current,
      reigns: journal.reigns,
      dislikes: journal.dislikes,
    );
    return entry;
  }

  @override
  Future<void> deleteFavorite(int livingId, int entryId) async {
    deleted.add(entryId);
    journal = FavoriteJournal(
      entries: [
        for (final e in journal.entries)
          if (e.id != entryId) e,
      ],
    );
  }
}

DateTime daysAgo(int n) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day - n);
}

final duck = FavoriteEntry(
  id: 3,
  livingId: 1,
  category: FavoriteCategory.toy,
  sentiment: FavoriteSentiment.loves,
  title: 'Squeaky duck',
  note: 'Sleeps with it.',
  notedOn: daysAgo(2),
  photos: const [EntryPhoto(id: 'p1', url: '/api/photos/p1/content')],
);
final rope = FavoriteEntry(
  id: 2,
  livingId: 1,
  category: FavoriteCategory.toy,
  sentiment: FavoriteSentiment.loves,
  title: 'Rope knot',
  notedOn: daysAgo(70),
);
final vacuum = FavoriteEntry(
  id: 1,
  livingId: 1,
  category: FavoriteCategory.other,
  sentiment: FavoriteSentiment.dislikes,
  title: 'Vacuum',
  notedOn: daysAgo(90),
);

FavoriteJournal sampleJournal() => FavoriteJournal(
  entries: [duck, rope, vacuum],
  current: [
    FavoriteReign(
      category: FavoriteCategory.toy,
      title: 'Squeaky duck',
      since: daysAgo(2),
      days: 2,
      entryId: 3,
    ),
  ],
  reigns: [
    FavoriteReign(
      category: FavoriteCategory.toy,
      title: 'Squeaky duck',
      since: daysAgo(2),
      days: 2,
      entryId: 3,
    ),
    FavoriteReign(
      category: FavoriteCategory.toy,
      title: 'Rope knot',
      since: daysAgo(70),
      until: daysAgo(2),
      days: 68,
      entryId: 2,
    ),
  ],
  dislikes: [
    FavoriteDislike(
      category: FavoriteCategory.other,
      title: 'Vacuum',
      since: daysAgo(90),
      entryId: 1,
    ),
  ],
);

Future<List<int>> pumpFavorites(
  WidgetTester tester,
  FakeFavoriteApi api, {
  PickImages? pick,
}) async {
  tester.view.physicalSize = const Size(1080, 5400); // tout visible
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final changes = <int>[];
  await tester.pumpWidget(
    MaterialApp(
      home: FavoritesScreen(
        api: api,
        livingId: 1,
        livingName: 'Rex',
        onChanged: () => changes.add(1),
        pickImages: pick ?? () async => const [],
      ),
    ),
  );
  await tester.pumpAndSettle();
  return changes;
}

Future<void> tapSave(WidgetTester tester, String label) async {
  await tester.ensureVisible(find.text(label));
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

void main() {
  group('modèle et formats', () {
    test('JSON du back', () {
      final j = FavoriteJournal.fromJson({
        'entries': [
          {
            'id': 3,
            'livingId': 1,
            'category': 'TOY',
            'sentiment': 'LOVES',
            'title': 'Squeaky duck',
            'note': null,
            'notedOn': '2026-12-05',
            'photos': [
              {'id': 'p1', 'url': '/api/photos/p1/content'},
            ],
          },
        ],
        'current': [
          {
            'category': 'TOY',
            'title': 'Squeaky duck',
            'since': '2026-11-25',
            'until': null,
            'days': 12,
            'entryId': 3,
            'photoUrl': '/api/photos/p1/content',
          },
        ],
        'reigns': [
          {
            'category': 'TOY',
            'title': 'Rope knot',
            'since': '2026-09-20',
            'until': '2026-11-25',
            'days': 66,
            'entryId': 2,
            'photoUrl': null,
          },
        ],
        'dislikes': [
          {
            'category': 'OTHER',
            'title': 'Vacuum',
            'since': '2026-11-10',
            'entryId': 4,
          },
        ],
      });
      expect(j.entries.single.photos.single.id, 'p1');
      expect(j.entries.single.sentiment, FavoriteSentiment.loves);
      expect(j.current.single.isCurrent, isTrue);
      expect(j.reigns.single.until, DateTime(2026, 11, 25));
      expect(j.dislikes.single.category, FavoriteCategory.other);
      expect(FavoriteCategory.fromApi('UNKNOWN'), FavoriteCategory.other);
    });

    test('corps du POST', () {
      final json = SaveFavoriteRequest(
        category: FavoriteCategory.place,
        sentiment: FavoriteSentiment.dislikes,
        title: 'Vet',
        notedOn: DateTime(2026, 12, 7),
        photoIds: const ['a'],
      ).toJson();
      expect(json, {
        'category': 'PLACE',
        'sentiment': 'DISLIKES',
        'title': 'Vet',
        'note': null,
        'notedOn': '2026-12-07',
        'photoIds': ['a'],
      });
    });

    test('durées', () {
      expect(formatDuration(0), 'today');
      expect(formatDuration(1), '1 day');
      expect(formatDuration(12), '12 days');
      expect(formatDuration(66), '2 months');
      expect(formatDuration(365), '1 year');
      expect(formatDuration(550), '1.5 years');
    });

    test('jour relatif', () {
      final now = DateTime(2026, 12, 7, 15);
      expect(relativeDay(DateTime(2026, 12, 7), now: now), 'today');
      expect(relativeDay(DateTime(2026, 12, 6), now: now), 'yesterday');
      expect(relativeDay(DateTime(2026, 12, 4), now: now), '3 days ago');
    });
  });

  group('écran du journal', () {
    testWidgets('journal vide : invitation à commencer', (tester) async {
      await pumpFavorites(tester, FakeFavoriteApi());
      expect(find.text('Start Rex\'s journal'), findsOneWidget);
      expect(find.text('New entry'), findsOneWidget);
    });

    testWidgets('tout : préférées actuelles, détestés, entrées par mois', (
      tester,
    ) async {
      await pumpFavorites(tester, FakeFavoriteApi(sampleJournal()));
      expect(find.text('RIGHT NOW'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('favorite_current_TOY')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('favorite_dislikes')),
          matching: find.text('Vacuum'),
        ),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('favorite_entry_3')), findsOneWidget);
      expect(find.text('Dislikes: Vacuum'), findsOneWidget);
      expect(find.text('Sleeps with it.'), findsOneWidget);
    });

    testWidgets('une catégorie : préférée actuelle et évolution', (
      tester,
    ) async {
      await pumpFavorites(tester, FakeFavoriteApi(sampleJournal()));
      // Un tap sur la carte "Right now" filtre sur sa catégorie.
      await tester.tap(find.byKey(const ValueKey('favorite_current_TOY')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('favorite_hero')), findsOneWidget);
      expect(find.text('Favorite toy right now'), findsOneWidget);
      expect(find.text('HOW IT CHANGED'), findsOneWidget);
      expect(find.byKey(const ValueKey('favorite_timeline')), findsOneWidget);
      expect(find.text('Squeaky duck · now'), findsOneWidget);
      expect(find.textContaining('first one'), findsOneWidget);
      // Les entrées "Other" ne sont plus listées.
      expect(find.byKey(const ValueKey('favorite_entry_1')), findsNothing);
    });

    testWidgets('catégorie sans entrée', (tester) async {
      await pumpFavorites(tester, FakeFavoriteApi(sampleJournal()));
      final place = find.byKey(const ValueKey('favorite_filter_PLACE'));
      await tester.scrollUntilVisible(
        place,
        100,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(place);
      await tester.pumpAndSettle();
      expect(find.text('Not noted yet'), findsOneWidget);
      expect(find.text('No place entry yet.'), findsOneWidget);
    });
  });

  group('saisie', () {
    testWidgets('nouvelle entrée "Dislikes" sans photo', (tester) async {
      final api = FakeFavoriteApi();
      final changes = await pumpFavorites(tester, api);

      await tester.tap(find.byKey(const ValueKey('favorite_add')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dislikes'));
      await tester.tap(find.byKey(const ValueKey('favorite_category_OTHER')));
      await tester.pumpAndSettle();
      expect(find.text('What does he dislike?'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('favorite_title')),
        '  Vacuum ',
      );
      await tapSave(tester, 'Save entry');

      final (id, request) = api.saved.single;
      expect(id, isNull);
      expect(request.sentiment, FavoriteSentiment.dislikes);
      expect(request.category, FavoriteCategory.other);
      expect(request.title, 'Vacuum');
      expect(request.photoIds, isEmpty);
      expect(changes, isNotEmpty);
      expect(find.text('Vacuum added'), findsOneWidget);
    });

    testWidgets('titre obligatoire', (tester) async {
      final api = FakeFavoriteApi();
      await pumpFavorites(tester, api);
      await tester.tap(find.byKey(const ValueKey('favorite_add')));
      await tester.pumpAndSettle();
      await tapSave(tester, 'Save entry');
      expect(find.text('Required'), findsOneWidget);
      expect(api.saved, isEmpty);
    });

    testWidgets('photos : envoyées dans la galerie puis reliées ; '
        'pas renvoyées si on réessaie', (tester) async {
      final api = FakeFavoriteApi()
        ..saveError = const ApiException('Server down');
      await pumpFavorites(
        tester,
        api,
        pick: () async => [
          XFile.fromData(
            Uint8List.fromList([1, 2, 3]),
            name: 'duck.jpg',
            path: 'duck.jpg',
          ),
        ],
      );
      await tester.tap(find.byKey(const ValueKey('favorite_add')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('favorite_title')),
        'Squeaky duck',
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey('favorite_add_photo')),
      );
      await tester.tap(find.byKey(const ValueKey('favorite_add_photo')));
      await tester.pumpAndSettle();

      await tapSave(tester, 'Save entry');
      expect(find.text('Server down'), findsOneWidget);
      expect(api.uploads, ['duck.jpg']);

      api.saveError = null;
      await tapSave(tester, 'Save entry');
      expect(api.uploads, ['duck.jpg']); // pas renvoyée
      expect(api.saved.single.$2.photoIds, ['photo-1']);
      expect(api.saved.single.$2.category, FavoriteCategory.toy);
      expect(api.saved.single.$2.sentiment, FavoriteSentiment.loves);
    });

    testWidgets('modifier : bloc pré-rempli, PUT avec l\'id', (tester) async {
      final api = FakeFavoriteApi(sampleJournal());
      await pumpFavorites(tester, api);

      await tester.tap(find.text('Squeaky duck').last);
      await tester.pumpAndSettle();
      expect(find.text('Edit entry'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('favorite_title')),
        'Yellow duck',
      );
      await tapSave(tester, 'Save changes');

      final (id, request) = api.saved.single;
      expect(id, 3);
      expect(request.title, 'Yellow duck');
      expect(request.note, 'Sleeps with it.');
      expect(request.photoIds, ['p1']); // photo gardée
    });

    testWidgets('supprimer : glisser puis confirmer', (tester) async {
      final api = FakeFavoriteApi(sampleJournal());
      final changes = await pumpFavorites(tester, api);

      await tester.drag(
        find.byKey(const ValueKey('favorite_entry_2')),
        const Offset(-600, 0),
      );
      await tester.pumpAndSettle();
      expect(find.text('Delete this entry?'), findsOneWidget);
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();

      expect(api.deleted, [2]);
      expect(changes, isNotEmpty);
    });
  });
}
