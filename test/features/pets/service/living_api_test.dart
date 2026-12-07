import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pawmade/core/api_exception.dart';
import 'package:pawmade/core/cache/json_cache.dart';
import 'package:pawmade/features/pets/models/create_living_request.dart';
import 'package:pawmade/features/pets/models/expense.dart';
import 'package:pawmade/features/pets/models/favorite.dart';
import 'package:pawmade/features/pets/models/health_event.dart';
import 'package:pawmade/features/pets/models/photo_upload.dart';
import 'package:pawmade/features/pets/models/update_living_request.dart';
import 'package:pawmade/features/pets/models/weight_entry.dart';
import 'package:pawmade/features/pets/service/living_api.dart';

/// Faux "serveur" : Dio lui passe chaque requête au lieu de l'envoyer
/// sur le réseau. On enregistre les requêtes et on renvoie la réponse voulue.
class FakeAdapter implements HttpClientAdapter {
  final ResponseBody Function(RequestOptions request) handler;
  final requests = <RequestOptions>[];

  FakeAdapter(this.handler);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody jsonResponse(Object body, [int status = 200]) =>
    ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );

/// ProblemDetail renvoyé par le GlobalExceptionHandler du back.
ResponseBody problem(int status, String detail) =>
    jsonResponse({'status': status, 'detail': detail}, status);

const dogJson = {
  'id': 1,
  'name': 'Warm Waffle',
  'type': 'DOG',
  'avatarUrl': '/api/photos/a/content',
  'coverUrl': '/api/photos/c/content',
  'birthDate': '2025-06-15',
  'sex': 'MALE',
  'weight': 12.5,
  'breed': 'GOLDEN_RETRIEVER',
};

/// Crée une [LivingApi] branchée sur le faux serveur.
(LivingApi, FakeAdapter) apiWith(
  ResponseBody Function(RequestOptions request) handler, {
  JsonCache? cache,
}) {
  final adapter = FakeAdapter(handler);
  final dio = Dio(BaseOptions(baseUrl: 'http://test'))
    ..httpClientAdapter = adapter;
  return (LivingApi(dio: dio, cache: cache ?? MemoryJsonCache()), adapter);
}

void main() {
  group('lecture', () {
    test('findAll : GET /api/living, lit "livings"', () async {
      final (api, server) = apiWith(
        (_) => jsonResponse({
          'livings': [
            {'id': 1, 'name': 'Warm Waffle', 'type': 'DOG'},
            {'id': 2, 'name': 'Albert', 'type': 'PLANT'},
          ],
        }),
      );

      final livings = await api.findAll();

      expect(server.requests.single.method, 'GET');
      expect(server.requests.single.path, '/api/living');
      expect(livings.map((l) => l.name), ['Warm Waffle', 'Albert']);
      expect(livings[1].isPlant, isTrue);
    });

    test('findAll : erreur propagée (l\'écran affiche "Réessayer")', () {
      final (api, _) = apiWith((_) => problem(500, 'boom'));
      expect(
        api.findAll(),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 500)),
      );
    });

    test('findById : GET /api/living/{id}, lit "living"', () async {
      final (api, server) = apiWith((_) => jsonResponse({'living': dogJson}));

      final detail = await api.findById(1);

      expect(server.requests.single.path, '/api/living/1');
      expect(detail.name, 'Warm Waffle');
      expect(detail.breed, 'GOLDEN_RETRIEVER');
    });
  });

  test('DELETE /api/living/{id}', () async {
    final (api, server) = apiWith((_) => ResponseBody.fromString('', 204));
    await api.deleteLiving(3);
    expect(server.requests.single.method, 'DELETE');
    expect(server.requests.single.path, '/api/living/3');
  });

  group('alertes et arrosage', () {
    test('GET /api/alerts?days=365', () async {
      final (api, server) = apiWith(
        (_) =>
            jsonResponse({'alerts': [], 'overdue': 0, 'today': 0, 'soon': 2}),
      );
      final summary = await api.findAlerts();
      expect(server.requests.single.path, '/api/alerts?days=365');
      expect(summary.soon, 2);
    });

    test('GET /api/living/{id}/waterings', () async {
      final (api, server) = apiWith(
        (_) => jsonResponse({
          'entries': [],
          'frequencyDays': 7,
          'nextDueOn': '2026-12-05',
        }),
      );
      final history = await api.findWaterings(2);
      expect(server.requests.single.path, '/api/living/2/waterings');
      expect(history.nextDueOn, DateTime(2026, 12, 5));
    });

    test('POST arrosage : date au format du back', () async {
      final (api, server) = apiWith(
        (_) => jsonResponse({'id': 9, 'wateredOn': '2026-12-05'}, 201),
      );
      final w = await api.addWatering(2, DateTime(2026, 12, 5));
      expect(server.requests.single.method, 'POST');
      expect(server.requests.single.data, {'wateredOn': '2026-12-05'});
      expect(w.id, 9);
    });

    test('DELETE arrosage (Undo)', () async {
      final (api, server) = apiWith((_) => ResponseBody.fromString('', 204));
      await api.deleteWatering(2, 9);
      expect(server.requests.single.path, '/api/living/2/waterings/9');
    });

    test('chien : message du back', () async {
      final (api, _) = apiWith(
        (_) => problem(
          400,
          'Living 1 is a DOG: this is only available for plants',
        ),
      );
      await expectLater(
        api.addWatering(1, DateTime(2026, 12, 5)),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 400)),
      );
    });
  });

  group('dépenses', () {
    test('liste du mois : filtres en paramètres', () async {
      final (api, server) = apiWith(
        (_) => jsonResponse({
          'expenses': [
            {
              'id': 1,
              'livingId': 2,
              'livingName': 'Albert',
              'amount': 9.5,
              'category': 'TOYS',
              'spentOn': '2026-12-03',
            },
          ],
        }),
      );

      final list = await api.findExpenses(
        livingId: 2,
        month: DateTime(2026, 12),
      );

      final uri = Uri.parse(server.requests.single.path);
      expect(uri.path, '/api/expenses');
      expect(uri.queryParameters, {'month': '2026-12', 'livingId': '2'});
      expect(list.single.amount, 9.5);
    });

    test('stats : tous les animaux, 12 mois', () async {
      final (api, server) = apiWith(
        (_) => jsonResponse({
          'month': '2026-12',
          'monthTotal': 0,
          'byCategory': [],
          'monthly': [],
        }),
      );

      await api.expenseStats(month: DateTime(2026, 12));

      final uri = Uri.parse(server.requests.single.path);
      expect(uri.path, '/api/expenses/stats');
      expect(uri.queryParameters, {'month': '2026-12', 'months': '12'});
    });

    const expenseJson = {
      'id': 5,
      'livingId': 1,
      'livingName': 'Rex',
      'amount': 42.9,
      'category': 'FOOD',
      'spentOn': '2026-12-04',
    };
    final request = SaveExpenseRequest(
      livingId: 1,
      amount: 42.9,
      category: ExpenseCategory.food,
      spentOn: DateTime(2026, 12, 4),
    );

    test('création : POST', () async {
      final (api, server) = apiWith((_) => jsonResponse(expenseJson, 201));
      final saved = await api.saveExpense(request);
      expect(server.requests.single.method, 'POST');
      expect(server.requests.single.path, '/api/expenses');
      expect(server.requests.single.data, containsPair('category', 'FOOD'));
      expect(saved.id, 5);
    });

    test('modification : PUT /api/expenses/{id}', () async {
      final (api, server) = apiWith((_) => jsonResponse(expenseJson));
      await api.saveExpense(request, id: 5);
      expect(server.requests.single.method, 'PUT');
      expect(server.requests.single.path, '/api/expenses/5');
    });

    test('suppression : DELETE /api/expenses/{id}', () async {
      final (api, server) = apiWith((_) => ResponseBody.fromString('', 204));
      await api.deleteExpense(5);
      expect(server.requests.single.method, 'DELETE');
      expect(server.requests.single.path, '/api/expenses/5');
    });
  });

  group('journal des préférences', () {
    const entryJson = {
      'id': 7,
      'livingId': 1,
      'category': 'TOY',
      'sentiment': 'LOVES',
      'title': 'Squeaky duck',
      'note': null,
      'notedOn': '2026-12-07',
      'photos': [
        {'id': 'p1', 'url': '/api/photos/p1/content'},
      ],
    };
    final request = SaveFavoriteRequest(
      category: FavoriteCategory.toy,
      sentiment: FavoriteSentiment.loves,
      title: 'Squeaky duck',
      notedOn: DateTime(2026, 12, 7),
      photoIds: const ['p1'],
    );

    test('GET /api/living/{id}/favorites', () async {
      final (api, server) = apiWith(
        (_) => jsonResponse({
          'entries': [entryJson],
          'current': [],
          'reigns': [],
          'dislikes': [],
        }),
      );
      final journal = await api.findFavorites(1);
      expect(server.requests.single.path, '/api/living/1/favorites');
      expect(journal.entries.single.title, 'Squeaky duck');
    });

    test('création : POST avec les photos', () async {
      final (api, server) = apiWith((_) => jsonResponse(entryJson, 201));
      final saved = await api.saveFavorite(1, request);
      expect(server.requests.single.method, 'POST');
      expect(server.requests.single.path, '/api/living/1/favorites');
      expect(server.requests.single.data, containsPair('photoIds', ['p1']));
      expect(saved.photos.single.id, 'p1');
    });

    test('modification : PUT …/favorites/{entryId}', () async {
      final (api, server) = apiWith((_) => jsonResponse(entryJson));
      await api.saveFavorite(1, request, entryId: 7);
      expect(server.requests.single.method, 'PUT');
      expect(server.requests.single.path, '/api/living/1/favorites/7');
    });

    test('erreur du back : message lisible', () async {
      final (api, _) = apiWith(
        (_) => problem(400, "photoIds: not in this pet's gallery"),
      );
      expect(() => api.saveFavorite(1, request), throwsA(isA<ApiException>()));
    });

    test('suppression : DELETE', () async {
      final (api, server) = apiWith((_) => ResponseBody.fromString('', 204));
      await api.deleteFavorite(1, 7);
      expect(server.requests.single.method, 'DELETE');
      expect(server.requests.single.path, '/api/living/1/favorites/7');
    });
  });

  group('galerie', () {
    const photoJson = {
      'id': 'abc',
      'url': '/api/photos/abc/content',
      'takenAt': '2026-05-01T14:30:00',
      'livingId': 1,
      'livingName': 'Rex',
    };

    test('GET /api/living/{id}/photos', () async {
      final (api, server) = apiWith(
        (_) => jsonResponse({
          'photos': [photoJson],
        }),
      );

      final photos = await api.findGallery(1);

      expect(server.requests.single.path, '/api/living/1/photos');
      expect(photos.single.takenAt, DateTime(2026, 5, 1, 14, 30));
    });

    test('recherche : filtres envoyés en paramètres', () async {
      final (api, server) = apiWith(
        (_) => jsonResponse({
          'photos': [photoJson],
          'page': 1,
          'totalPages': 3,
          'totalElements': 130,
        }),
      );

      final page = await api.searchPhotos(livingId: 1, year: 2026, page: 1);

      final uri = Uri.parse(server.requests.single.path);
      expect(uri.path, '/api/photos');
      expect(uri.queryParameters, {
        'page': '1',
        'size': '60',
        'livingId': '1',
        'from': '2026-01-01',
        'to': '2027-01-01',
      });
      expect(page.hasMore, isTrue);
      expect(page.totalElements, 130);
    });

    test('recherche sans filtre : seulement la page', () async {
      final (api, server) = apiWith(
        (_) => jsonResponse({'photos': [], 'page': 0, 'totalPages': 0}),
      );
      await api.searchPhotos();
      expect(Uri.parse(server.requests.single.path).queryParameters.keys, [
        'page',
        'size',
      ]);
    });

    test('années', () async {
      final (api, _) = apiWith(
        (_) => jsonResponse({
          'years': [2026, 2025],
        }),
      );
      expect(await api.photoYears(), [2026, 2025]);
    });

    test('upload : la date de prise de vue part avec la photo', () async {
      final (api, server) = apiWith(
        (_) => jsonResponse({'id': 'n1', 'url': '/api/photos/n1/content'}, 201),
      );

      await api.uploadPhoto(
        1,
        bytes: [1, 2, 3],
        filename: 'a.jpg',
        takenAt: DateTime(2024, 5, 1, 14, 30),
      );

      final form = server.requests.single.data as FormData;
      expect(
        {for (final f in form.fields) f.key: f.value},
        {'takenAt': '2024-05-01T14:30:00'},
      );
    });

    test('upload sans date : pas de champ takenAt', () async {
      final (api, server) = apiWith((_) => jsonResponse({'id': 'n1'}, 201));
      await api.uploadPhoto(1, bytes: [1], filename: 'a.jpg');
      expect((server.requests.single.data as FormData).fields, isEmpty);
    });

    test('DELETE /api/living/{id}/photos/{photoId}', () async {
      final (api, server) = apiWith((_) => ResponseBody.fromString('', 204));
      await api.deletePhoto(1, 'abc');
      expect(server.requests.single.method, 'DELETE');
      expect(server.requests.single.path, '/api/living/1/photos/abc');
    });
  });

  group('santé', () {
    test('GET /api/living/{id}/health : rappels + historique', () async {
      final (api, server) = apiWith(
        (_) => jsonResponse({
          'upcoming': [
            {
              'eventId': 4,
              'type': 'DEWORMING',
              'label': null,
              'dueOn': '2027-01-10',
            },
          ],
          'history': [
            {
              'id': 4,
              'type': 'DEWORMING',
              'label': null,
              'doneOn': '2026-10-10',
              'nextDueOn': '2027-01-10',
              'note': null,
            },
          ],
        }),
      );

      final summary = await api.findHealth(3);

      expect(server.requests.single.path, '/api/living/3/health');
      expect(summary.upcoming.single.eventId, 4);
      expect(summary.history.single.type, HealthCareType.deworming);
    });

    final request = SaveHealthEventRequest(
      type: HealthCareType.vaccine,
      label: 'Rabies',
      doneOn: DateTime(2026, 12, 3),
      nextDueOn: DateTime(2027, 12, 3),
    );
    const eventJson = {
      'id': 8,
      'type': 'VACCINE',
      'label': 'Rabies',
      'doneOn': '2026-12-03',
      'nextDueOn': '2027-12-03',
      'note': null,
    };

    test('POST /health/events', () async {
      final (api, server) = apiWith((_) => jsonResponse(eventJson, 201));

      final event = await api.addHealthEvent(3, request);

      final req = server.requests.single;
      expect(req.method, 'POST');
      expect(req.path, '/api/living/3/health/events');
      expect(req.data, containsPair('type', 'VACCINE'));
      expect(req.data, containsPair('nextDueOn', '2027-12-03'));
      expect(event.id, 8);
    });

    test('PUT /health/events/{id}', () async {
      final (api, server) = apiWith((_) => jsonResponse(eventJson));

      await api.updateHealthEvent(3, 8, request);

      expect(server.requests.single.method, 'PUT');
      expect(server.requests.single.path, '/api/living/3/health/events/8');
    });

    test('DELETE /health/events/{id}', () async {
      final (api, server) = apiWith((_) => ResponseBody.fromString('', 204));

      await api.deleteHealthEvent(3, 8);

      expect(server.requests.single.method, 'DELETE');
      expect(server.requests.single.path, '/api/living/3/health/events/8');
    });

    test('400 du back : message affiché tel quel', () async {
      final (api, _) = apiWith(
        (_) => problem(400, 'nextDueOn: must be after doneOn'),
      );
      await expectLater(
        api.addHealthEvent(3, request),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'message',
            'nextDueOn: must be after doneOn',
          ),
        ),
      );
    });
  });

  group('poids', () {
    test('GET /api/living/{id}/weights, lit "entries"', () async {
      final (api, server) = apiWith(
        (_) => jsonResponse({
          'entries': [
            {'id': 1, 'weight': 10.5, 'measuredOn': '2026-01-10', 'note': null},
            {'id': 2, 'weight': 12, 'measuredOn': '2026-02-10', 'note': 'véto'},
          ],
        }),
      );
      final entries = await api.findWeights(3);
      expect(server.requests.single.path, '/api/living/3/weights');
      expect(entries.map((e) => e.weight), [10.5, 12.0]);
      expect(entries.last.note, 'véto');
    });
    test('POST : corps attendu par le back, pesée renvoyée', () async {
      final (api, server) = apiWith(
        (_) => jsonResponse({
          'id': 9,
          'weight': 29.4,
          'measuredOn': '2026-12-03',
          'note': null,
        }, 201),
      );
      final entry = await api.addWeight(
        3,
        CreateWeightEntryRequest(
          weight: 29.4,
          measuredOn: DateTime(2026, 12, 3),
        ),
      );
      final req = server.requests.single;
      expect(req.method, 'POST');
      expect(req.path, '/api/living/3/weights');
      expect(req.data, {
        'weight': 29.4,
        'measuredOn': '2026-12-03',
        'note': null,
      });
      expect(entry.id, 9);
    });
    test('DELETE /api/living/{id}/weights/{entryId}', () async {
      final (api, server) = apiWith((_) => ResponseBody.fromString('', 204));
      await api.deleteWeight(3, 9);
      expect(server.requests.single.method, 'DELETE');
      expect(server.requests.single.path, '/api/living/3/weights/9');
    });
    test('plante : message du back', () async {
      final (api, _) = apiWith(
        (_) => problem(
          400,
          'Living 2 is a PLANT: weight tracking is only for animals',
        ),
      );
      await expectLater(
        api.findWeights(2),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 400)),
      );
    });
  });
  group('create', () {
    test('POST /api/living, 201, lit "living"', () async {
      final (api, server) = apiWith(
        (_) => jsonResponse({
          'living': {...dogJson, 'id': 6, 'name': 'Rex'},
        }, 201),
      );

      final created = await api.create(
        const CreateDogRequest(name: 'Rex', breed: 'GERMAN_SHEPHERD'),
      );

      final req = server.requests.single;
      expect(req.method, 'POST');
      expect(req.path, '/api/living');
      expect(req.data, containsPair('type', 'DOG'));
      expect(req.data, containsPair('name', 'Rex'));
      expect(req.data, containsPair('breed', 'GERMAN_SHEPHERD'));
      expect(created.id, 6);
      expect(created.name, 'Rex');
    });

    test('400 du back : message de validation affiché tel quel', () async {
      final (api, _) = apiWith((_) => problem(400, 'name: must not be blank'));
      await expectLater(
        api.create(const CreatePlantRequest(name: '')),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'message',
            'name: must not be blank',
          ),
        ),
      );
    });
  });

  group('update', () {
    test('PUT /api/living/{id} avec le JSON de la requête', () async {
      final (api, server) = apiWith(
        (_) => jsonResponse({
          'living': {...dogJson, 'name': 'Buddy'},
        }),
      );

      final updated = await api.update(
        1,
        const UpdateDogRequest(name: 'Buddy', breed: 'GOLDEN_RETRIEVER'),
      );

      final req = server.requests.single;
      expect(req.method, 'PUT');
      expect(req.path, '/api/living/1');
      expect(req.data, containsPair('type', 'DOG'));
      expect(req.data, containsPair('name', 'Buddy'));
      expect(updated.name, 'Buddy');
    });
  });

  group('erreurs -> ApiException avec un message affichable', () {
    Future<ApiException> errorFor(ResponseBody response) async {
      final (api, _) = apiWith((_) => response);
      try {
        await api.update(1, const UpdateDogRequest(name: 'x'));
        fail('une ApiException était attendue');
      } on ApiException catch (e) {
        return e;
      }
    }

    test('ProblemDetail : on affiche le "detail" du back', () async {
      final e = await errorFor(problem(400, 'Living 1 is a DOG'));
      expect(e.message, 'Living 1 is a DOG');
      expect(e.statusCode, 400);
    });

    test('sans "detail" : message selon le code HTTP', () async {
      expect(
        (await errorFor(jsonResponse({}, 400))).message,
        'Some fields are invalid.',
      );
      expect(
        (await errorFor(jsonResponse({}, 404))).message,
        'This pet no longer exists.',
      );
      expect(
        (await errorFor(jsonResponse({}, 413))).message,
        'Image too large (max 10 MB).',
      );
      expect(
        (await errorFor(jsonResponse({}, 503))).message,
        'Server error (503).',
      );
    });

    test('serveur injoignable', () async {
      final (api, _) = apiWith(
        (request) => throw DioException.connectionError(
          requestOptions: request,
          reason: 'Connection refused',
        ),
      );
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
  });

  group('photos', () {
    final bytes = [0xFF, 0xD8, 0xFF, 0xE0];

    test('uploadPhoto : POST multipart, champ "file"', () async {
      final (api, server) = apiWith(
        (_) =>
            jsonResponse({'id': 'p-1', 'url': '/api/photos/p-1/content'}, 201),
      );

      final photo = await api.uploadPhoto(3, bytes: bytes, filename: 'dog.jpg');

      final req = server.requests.single;
      expect(req.method, 'POST');
      expect(req.path, '/api/living/3/photos');
      final form = req.data as FormData;
      expect(form.files.single.key, 'file');
      expect(form.files.single.value.filename, 'dog.jpg');
      expect(form.files.single.value.length, bytes.length);
      expect(photo.id, 'p-1');
    });

    test('setPhoto : PUT /avatar ou /cover avec photoId', () async {
      final (api, server) = apiWith((_) => jsonResponse({'living': dogJson}));

      await api.setPhoto(3, PhotoSlot.cover, 'p-1');

      final req = server.requests.single;
      expect(req.method, 'PUT');
      expect(req.path, '/api/living/3/cover');
      expect(req.data, {'photoId': 'p-1'});
    });

    test('changePhoto : upload PUIS set avec l\'id reçu', () async {
      final (api, server) = apiWith(
        (request) => request.method == 'POST'
            ? jsonResponse({'id': 'p-42'}, 201)
            : jsonResponse({
                'living': {...dogJson, 'avatarUrl': '/api/photos/p-42/content'},
              }),
      );

      final updated = await api.changePhoto(
        1,
        PhotoSlot.avatar,
        bytes: bytes,
        filename: 'dog.jpg',
      );

      expect(server.requests.map((r) => '${r.method} ${r.path}'), [
        'POST /api/living/1/photos',
        'PUT /api/living/1/avatar',
      ]);
      expect(server.requests.last.data, {'photoId': 'p-42'});
      expect(updated.avatarUrl, '/api/photos/p-42/content');
    });

    test(
      'changePhoto : upload refusé -> pas de set, message du back',
      () async {
        final (api, server) = apiWith(
          (_) => problem(400, 'Only JPEG, PNG or WEBP images are accepted'),
        );

        await expectLater(
          api.changePhoto(1, PhotoSlot.avatar, bytes: bytes, filename: 'a.txt'),
          throwsA(
            isA<ApiException>().having(
              (e) => e.message,
              'message',
              'Only JPEG, PNG or WEBP images are accepted',
            ),
          ),
        );
        expect(server.requests, hasLength(1)); // le PUT n'est jamais parti
      },
    );
  });
}
