import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:pawmade/core/api_exception.dart';
import 'package:pawmade/features/pets/models/gallery_photo.dart';
import 'package:pawmade/features/pets/models/living_detail.dart';
import 'package:pawmade/features/pets/models/living_summary.dart';
import 'package:pawmade/features/pets/models/photo_upload.dart';
import 'package:pawmade/features/pets/screens/all_photos_screen.dart';
import 'package:pawmade/features/pets/screens/gallery_screen.dart';
import 'package:pawmade/features/pets/screens/photo_viewer_screen.dart';
import 'package:pawmade/features/pets/service/living_api.dart';

/// Faux back en mémoire pour les photos.
class FakeGalleryApi extends LivingApi {
  final photos = <GalleryPhoto>[];
  final uploads = <(int, String, DateTime?)>[];
  final deleted = <String>[];
  final slots = <(PhotoSlot, String)>[];
  final searches = <(int?, int?, int)>[];
  List<int> years = const [];
  ApiException? uploadError;
  var _next = 0;

  List<GalleryPhoto> _sorted(Iterable<GalleryPhoto> list) =>
      [...list]..sort((a, b) => b.takenAt.compareTo(a.takenAt));

  @override
  Future<List<GalleryPhoto>> findGallery(int livingId) async =>
      _sorted(photos.where((p) => p.livingId == livingId));

  @override
  Future<PhotoPage> searchPhotos({
    int? livingId,
    int? year,
    int page = 0,
    int size = 60,
  }) async {
    searches.add((livingId, year, page));
    final all = _sorted(
      photos.where(
        (p) =>
            (livingId == null || p.livingId == livingId) &&
            (year == null || p.takenAt.year == year),
      ),
    );
    final start = page * size;
    return PhotoPage(
      photos: all.skip(start).take(size).toList(),
      page: page,
      totalPages: (all.length / size).ceil(),
      totalElements: all.length,
    );
  }

  @override
  Future<List<int>> photoYears() async => years;

  @override
  Future<PhotoUpload> uploadPhoto(
    int livingId, {
    required List<int> bytes,
    required String filename,
    DateTime? takenAt,
  }) async {
    if (uploadError != null) throw uploadError!;
    uploads.add((livingId, filename, takenAt));
    final id = 'new${_next++}';
    photos.add(
      GalleryPhoto(
        id: id,
        url: '/api/photos/$id/content',
        takenAt: takenAt ?? DateTime.now(),
        livingId: livingId,
        livingName: 'Rex',
      ),
    );
    return PhotoUpload(id: id, url: '/api/photos/$id/content');
  }

  @override
  Future<void> deletePhoto(int livingId, String photoId) async {
    deleted.add(photoId);
    photos.removeWhere((p) => p.id == photoId);
  }

  @override
  Future<LivingDetail> setPhoto(
    int livingId,
    PhotoSlot slot,
    String photoId,
  ) async {
    slots.add((slot, photoId));
    return LivingDetail(id: livingId, name: 'Rex', type: 'DOG');
  }
}

const rex = LivingDetail(id: 1, name: 'Rex', type: 'DOG');

GalleryPhoto p(String id, DateTime takenAt, {int livingId = 1}) => GalleryPhoto(
  id: id,
  url: '/api/photos/$id/content',
  takenAt: takenAt,
  livingId: livingId,
  livingName: livingId == 1 ? 'Rex' : 'Albert',
);

void bigScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

void main() {
  group('galerie d\'un animal', () {
    Future<List<int>> pumpGallery(
      WidgetTester tester,
      FakeGalleryApi api, {
      PickImages? pick,
    }) async {
      bigScreen(tester);
      final changes = <int>[];
      await tester.pumpWidget(
        MaterialApp(
          home: GalleryScreen(
            living: rex,
            api: api,
            onChanged: () => changes.add(1),
            pickImages: pick ?? () async => [],
          ),
        ),
      );
      await tester.pumpAndSettle();
      return changes;
    }

    testWidgets('vide : message', (tester) async {
      await pumpGallery(tester, FakeGalleryApi());
      expect(find.text('Rex · Photos'), findsOneWidget);
      expect(find.text('No photos yet'), findsOneWidget);
    });

    testWidgets('grille rangée par mois', (tester) async {
      final api = FakeGalleryApi()
        ..photos.addAll([
          p('a', DateTime(2026, 12, 2)),
          p('b', DateTime(2026, 12, 1)),
          p('c', DateTime(2026, 10, 5)),
          p('z', DateTime(2026, 10, 5), livingId: 2), // autre animal
        ]);
      await pumpGallery(tester, api);

      expect(find.text('December 2026'), findsOneWidget);
      expect(find.text('October 2026'), findsOneWidget);
      expect(find.byKey(const ValueKey('photo_a')), findsOneWidget);
      expect(find.byKey(const ValueKey('photo_z')), findsNothing);
    });

    testWidgets('ajouter plusieurs photos : envoyées puis affichées', (
      tester,
    ) async {
      final api = FakeGalleryApi();
      final changes = await pumpGallery(
        tester,
        api,
        pick: () async => [
          XFile.fromData(
            Uint8List.fromList([1, 2, 3]),
            name: 'a.jpg',
            path: 'a.jpg',
          ),
          XFile.fromData(
            Uint8List.fromList([4, 5, 6]),
            name: 'b.jpg',
            path: 'b.jpg',
          ),
        ],
      );

      await tester.tap(find.text('Add photos'));
      await tester.pumpAndSettle();

      expect(api.uploads.map((u) => u.$2), ['a.jpg', 'b.jpg']);
      expect(api.uploads.first.$3, isNull); // pas d'EXIF dans ces octets
      expect(find.text('2 photos added'), findsOneWidget);
      expect(find.byKey(const ValueKey('photo_new0')), findsOneWidget);
      expect(changes, [1]);
    });

    testWidgets('envoi refusé : message, aucune photo ajoutée', (tester) async {
      final api = FakeGalleryApi()
        ..uploadError = const ApiException('Only JPEG, PNG or WEBP images');
      await pumpGallery(
        tester,
        api,
        pick: () async => [
          XFile.fromData(Uint8List.fromList([1]), name: 'x.gif', path: 'x.gif'),
        ],
      );

      await tester.tap(find.text('Add photos'));
      await tester.pumpAndSettle();

      expect(
        find.text('0 added, 1 failed: Only JPEG, PNG or WEBP images'),
        findsOneWidget,
      );
      expect(find.text('No photos yet'), findsOneWidget);
    });

    testWidgets('tap : visionneuse, avatar puis suppression', (tester) async {
      final api = FakeGalleryApi()
        ..photos.addAll([
          p('a', DateTime(2026, 12, 2)),
          p('b', DateTime(2026, 12, 1)),
        ]);
      final changes = await pumpGallery(tester, api);

      await tester.tap(find.byKey(const ValueKey('photo_b')));
      await tester.pumpAndSettle();
      expect(find.byType(PhotoViewerScreen), findsOneWidget);
      expect(find.text('Rex · 2 / 2'), findsOneWidget);

      await tester.tap(find.text('Avatar'));
      await tester.pumpAndSettle();
      expect(api.slots.single, (PhotoSlot.avatar, 'b'));
      expect(find.text('Set as avatar'), findsOneWidget);

      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(find.text('Delete this photo?'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(api.deleted, ['b']);
      expect(find.text('Rex · 1 / 1'), findsOneWidget); // reste "a"
      expect(changes, hasLength(2));
    });

    testWidgets('supprimer la dernière photo : visionneuse fermée', (
      tester,
    ) async {
      final api = FakeGalleryApi()..photos.add(p('a', DateTime(2026, 12, 2)));
      await pumpGallery(tester, api);

      await tester.tap(find.byKey(const ValueKey('photo_a')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(find.byType(PhotoViewerScreen), findsNothing);
      expect(find.text('No photos yet'), findsOneWidget);
    });
  });

  group('All photos', () {
    Future<void> pumpAll(
      WidgetTester tester,
      FakeGalleryApi api, {
      int pageSize = 60,
    }) async {
      bigScreen(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: AllPhotosScreen(
            api: api,
            pageSize: pageSize,
            livings: const [
              LivingSummary(id: 1, name: 'Rex', type: 'DOG'),
              LivingSummary(id: 2, name: 'Albert', type: 'PLANT'),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('toutes les photos, avec le nom de l\'animal', (tester) async {
      final api = FakeGalleryApi()
        ..photos.addAll([
          p('a', DateTime(2026, 12, 2)),
          p('z', DateTime(2026, 11, 2), livingId: 2),
        ]);
      await pumpAll(tester, api);

      expect(find.text('2 photos'), findsOneWidget);
      expect(find.text('Albert'), findsWidgets); // filtre + étiquette photo
      expect(find.byKey(const ValueKey('photo_z')), findsOneWidget);
    });

    testWidgets('filtre par animal puis par année', (tester) async {
      final api = FakeGalleryApi()
        ..years = [2026, 2025]
        ..photos.addAll([
          p('a', DateTime(2026, 12, 2)),
          p('b', DateTime(2025, 3, 2)),
          p('z', DateTime(2026, 11, 2), livingId: 2),
        ]);
      await pumpAll(tester, api);

      await tester.tap(find.byKey(const ValueKey('pet_filter_1')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('photo_z')), findsNothing);
      expect(find.text('2 photos'), findsOneWidget);

      await tester.tap(find.text('2025'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('photo_a')), findsNothing);
      expect(find.byKey(const ValueKey('photo_b')), findsOneWidget);
      expect(api.searches.last, (1, 2025, 0));
    });

    testWidgets('par pages : "Load more" charge la suite', (tester) async {
      final api = FakeGalleryApi()
        ..photos.addAll([
          for (var i = 0; i < 5; i++) p('p$i', DateTime(2026, 12, 10 - i)),
        ]);
      await pumpAll(tester, api, pageSize: 2);

      expect(find.byKey(const ValueKey('photo_p2')), findsNothing);
      await tester.ensureVisible(find.text('Load more'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Load more'));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('photo_p2')), findsOneWidget);
      expect(api.searches.map((s) => s.$3), containsAll([0, 1]));
    });
  });
}
