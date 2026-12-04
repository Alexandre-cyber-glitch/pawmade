import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pawmade/core/api_exception.dart';
import 'package:pawmade/core/cache/image_disk_cache.dart';
import 'package:pawmade/core/cache/json_cache.dart';
import 'package:pawmade/features/pets/models/update_living_request.dart';
import 'package:pawmade/features/pets/service/living_api.dart';
import 'package:pawmade/features/pets/widgets/common/paw_widgets.dart';

/// Faux serveur qu'on peut "débrancher".
class SwitchableServer implements HttpClientAdapter {
  bool online = true;
  int status = 200;
  Object body = const {};
  final paths = <String>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    paths.add('${options.method} ${options.path}');
    if (!online) {
      throw DioException.connectionError(
        requestOptions: options,
        reason: 'Connection refused',
      );
    }
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

(LivingApi, SwitchableServer, MemoryJsonCache) offlineApi() {
  final server = SwitchableServer();
  final cache = MemoryJsonCache();
  final dio = Dio(BaseOptions(baseUrl: 'http://test'))
    ..httpClientAdapter = server;
  return (LivingApi(dio: dio, cache: cache), server, cache);
}

const listJson = {
  'livings': [
    {'id': 1, 'name': 'Warm Waffle', 'type': 'DOG'},
  ],
};

void main() {
  group('LivingApi hors ligne', () {
    test('serveur coupé : dernière réponse gardée, offline = true', () async {
      final (api, server, _) = offlineApi();
      server.body = listJson;
      expect((await api.findAll()).single.name, 'Warm Waffle');
      expect(api.offline.value, isFalse);

      server.online = false;
      final saved = await api.findAll();

      expect(saved.single.name, 'Warm Waffle');
      expect(api.offline.value, isTrue);
    });

    test('serveur revenu : données fraîches, offline = false', () async {
      final (api, server, _) = offlineApi();
      server.body = listJson;
      await api.findAll();
      server.online = false;
      await api.findAll();
      expect(api.offline.value, isTrue);

      server
        ..online = true
        ..body = {
          'livings': [
            {'id': 1, 'name': 'Buddy', 'type': 'DOG'},
          ],
        };
      expect((await api.findAll()).single.name, 'Buddy');
      expect(api.offline.value, isFalse);
    });

    test('rien de gardé : message clair, offline = true', () async {
      final (api, server, _) = offlineApi();
      server.online = false;

      await expectLater(
        api.findWeights(1),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'message',
            contains("hasn't been saved on your phone yet"),
          ),
        ),
      );
      expect(api.offline.value, isTrue);
    });

    test('vraie erreur du back (500) : pas de repli sur le cache', () async {
      final (api, server, _) = offlineApi();
      server.body = listJson;
      await api.findAll();

      server
        ..status = 500
        ..body = {'detail': 'boom'};
      await expectLater(api.findAll(), throwsA(isA<ApiException>()));
      expect(api.offline.value, isFalse);
    });

    test('chaque écran a sa propre mémoire (clé = chemin)', () async {
      final (api, server, cache) = offlineApi();
      server.body = {'entries': []};
      await api.findWeights(1);
      server.body = {'upcoming': [], 'history': []};
      await api.findHealth(1);

      expect(
        cache.values.keys,
        containsAll(['/api/living/1/weights', '/api/living/1/health']),
      );
    });

    test('après une édition, la fiche gardée est la nouvelle', () async {
      final (api, server, _) = offlineApi();
      server.body = {
        'living': {'id': 1, 'name': 'Buddy', 'type': 'DOG'},
      };
      await api.update(1, const UpdateDogRequest(name: 'Buddy'));

      server.online = false;
      expect((await api.findById(1)).name, 'Buddy');
    });

    test('écriture hors ligne : message explicite', () async {
      final (api, server, _) = offlineApi();
      server.online = false;
      await expectLater(
        api.update(1, const UpdateDogRequest(name: 'x')),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'message',
            "You're offline: changes can't be saved right now.",
          ),
        ),
      );
    });

    test('mémoire abîmée : erreur normale, pas de plantage', () async {
      final (api, server, cache) = offlineApi();
      cache.values['/api/living'] = 'pas du json';
      server.online = false;
      await expectLater(api.findAll(), throwsA(isA<ApiException>()));
    });
  });

  group('ImageDiskCache', () {
    late Directory dir;
    late int fetches;
    late bool reachable;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('pawmade_images_');
      fetches = 0;
      reachable = true;
    });
    tearDown(() => dir.delete(recursive: true));

    ImageDiskCache cache() => ImageDiskCache(
      directory: () async => dir,
      fetch: (url) async {
        fetches++;
        if (!reachable) throw const SocketException('offline');
        return Uint8List.fromList(utf8.encode('image:$url'));
      },
    );

    const url = 'http://192.168.1.101:8080/api/photos/abc/content';

    test('1er affichage : téléchargée et gardée ; ensuite : disque', () async {
      final c = cache();
      final first = await c.load(url);
      final second = await c.load(url);

      expect(second, first);
      expect(fetches, 1); // pas retéléchargée
      expect(dir.listSync(), hasLength(1));
    });

    test('hors ligne : la photo gardée s\'affiche quand même', () async {
      await cache().load(url);
      reachable = false;

      final bytes = await cache().load(url); // nouvelle instance = relance
      expect(utf8.decode(bytes), 'image:$url');
    });

    test('hors ligne et jamais vue : erreur (image de secours)', () async {
      reachable = false;
      await expectLater(cache().load(url), throwsA(isA<SocketException>()));
    });

    test('l\'IP du PC change : la photo gardée reste valable', () {
      expect(
        ImageDiskCache.fileNameFor(url),
        ImageDiskCache.fileNameFor(
          'http://10.0.0.5:8080/api/photos/abc/content',
        ),
      );
      expect(
        ImageDiskCache.fileNameFor(url),
        isNot(ImageDiskCache.fileNameFor('http://x/api/photos/xyz/content')),
      );
    });

    test('pas de dossier (web) : téléchargement à chaque fois', () async {
      final c = ImageDiskCache(
        directory: () async => null,
        fetch: (url) async {
          fetches++;
          return Uint8List.fromList([1, 2, 3]);
        },
      );
      await c.load(url);
      await c.load(url);
      expect(fetches, 2);
    });
  });

  group('OfflineBanner', () {
    testWidgets('caché en ligne, visible hors ligne, tap = réessayer', (
      tester,
    ) async {
      final offline = ValueNotifier(false);
      var retries = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: OfflineBanner(offline: offline, onRetry: () => retries++),
          ),
        ),
      );
      expect(find.text('Offline · showing saved data'), findsNothing);

      offline.value = true;
      await tester.pumpAndSettle();
      expect(find.text('Offline · showing saved data'), findsOneWidget);

      await tester.tap(find.text('Retry'));
      expect(retries, 1);

      offline.value = false;
      await tester.pumpAndSettle();
      expect(find.text('Offline · showing saved data'), findsNothing);
    });
  });
}
