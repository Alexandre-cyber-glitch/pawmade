import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pawmade/core/api_exception.dart';
import 'package:pawmade/core/cache/image_disk_cache.dart';
import 'package:pawmade/core/cache/persistent_network_image.dart';
import 'package:pawmade/features/pets/models/watering.dart';
import 'package:pawmade/features/pets/service/living_api.dart';
import 'package:pawmade/features/pets/widgets/watering/water_now.dart';

class FakeWaterApi extends LivingApi {
  final added = <(int, DateTime)>[];
  final deleted = <(int, int)>[];
  ApiException? addError;
  ApiException? deleteError;

  @override
  Future<Watering> addWatering(int livingId, DateTime wateredOn) async {
    if (addError != null) throw addError!;
    added.add((livingId, wateredOn));
    return Watering(id: 42, wateredOn: wateredOn);
  }

  @override
  Future<void> deleteWatering(int livingId, int wateringId) async {
    if (deleteError != null) throw deleteError!;
    deleted.add((livingId, wateringId));
  }
}

/// Bouton qui appelle [waterNow] ; renvoie les résultats et les rappels.
Future<(List<bool>, List<int>)> pumpWater(
  WidgetTester tester,
  FakeWaterApi api,
) async {
  final results = <bool>[];
  final changes = <int>[];
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async => results.add(
              await waterNow(
                context,
                api: api,
                livingId: 2,
                name: 'Albert',
                onChanged: () => changes.add(1),
              ),
            ),
            child: const Text('water'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('water'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500)); // SnackBar
  return (results, changes);
}

Uint8List pngBytes() =>
    Uint8List.fromList(img.encodePng(img.Image(width: 2, height: 2)));

void main() {
  group('arroser en un tap', () {
    testWidgets('arrosage du jour, SnackBar avec Undo', (tester) async {
      final api = FakeWaterApi();
      final (results, changes) = await pumpWater(tester, api);

      final now = DateTime.now();
      expect(api.added.single, (2, DateTime(now.year, now.month, now.day)));
      expect(results, [true]);
      expect(changes, hasLength(1));
      expect(find.text('Albert watered'), findsOneWidget);
      expect(find.text('Undo'), findsOneWidget);
    });

    testWidgets('Undo supprime l\'arrosage créé', (tester) async {
      final api = FakeWaterApi();
      final (_, changes) = await pumpWater(tester, api);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();

      expect(api.deleted.single, (2, 42));
      expect(changes, hasLength(2));
    });

    testWidgets('Undo impossible : message du back', (tester) async {
      final api = FakeWaterApi()
        ..deleteError = const ApiException('Server down');
      await pumpWater(tester, api);

      await tester.tap(find.text('Undo'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 5)); // 1re SnackBar partie
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Server down'), findsOneWidget);
    });

    testWidgets('échec : message, rien de changé', (tester) async {
      final api = FakeWaterApi()..addError = const ApiException('Offline');
      final (results, changes) = await pumpWater(tester, api);

      expect(results, [false]);
      expect(changes, isEmpty);
      expect(find.text('Offline'), findsOneWidget);
      expect(find.text('Undo'), findsNothing);
    });
  });

  group('PersistentNetworkImage', () {
    test('même URL = même image (cache mémoire de Flutter)', () {
      expect(
        const PersistentNetworkImage('http://x/a'),
        const PersistentNetworkImage('http://x/a'),
      );
      expect(
        const PersistentNetworkImage('http://x/a').hashCode,
        const PersistentNetworkImage('http://x/a').hashCode,
      );
      expect(
        const PersistentNetworkImage('http://x/a'),
        isNot(const PersistentNetworkImage('http://x/b')),
      );
    });

    testWidgets('passe par le cache disque puis s\'affiche', (tester) async {
      final fetched = <String>[];
      final cache = ImageDiskCache(
        directory: () async => null,
        fetch: (url) async {
          fetched.add(url);
          return pngBytes();
        },
      );
      final provider = PersistentNetworkImage('http://x/ok', cache: cache);

      await tester.pumpWidget(MaterialApp(home: Image(image: provider)));
      await tester.runAsync(
        () => precacheImage(provider, tester.element(find.byType(Image))),
      );
      await tester.pump();

      expect(fetched, ['http://x/ok']);
      expect(tester.takeException(), isNull);
    });

    testWidgets('image injoignable : erreur, image de secours', (tester) async {
      final cache = ImageDiskCache(
        directory: () async => null,
        fetch: (url) async => throw Exception('offline'),
      );
      final provider = PersistentNetworkImage('http://x/ko', cache: cache);

      await tester.pumpWidget(
        MaterialApp(
          home: Image(
            image: provider,
            errorBuilder: (_, _, _) => const Text('fallback'),
          ),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();

      expect(find.text('fallback'), findsOneWidget);
    });

    testWidgets('octets vides : erreur aussi', (tester) async {
      final cache = ImageDiskCache(
        directory: () async => null,
        fetch: (url) async => Uint8List(0),
      );
      final provider = PersistentNetworkImage('http://x/empty', cache: cache);

      await tester.pumpWidget(
        MaterialApp(
          home: Image(
            image: provider,
            errorBuilder: (_, _, _) => const Text('fallback'),
          ),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();

      expect(find.text('fallback'), findsOneWidget);
    });
  });
}
