import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../../core/api_config.dart';
import '../../../core/cache/json_cache.dart';
import '../../../core/api_exception.dart';
import '../models/app_alert.dart';
import '../models/create_living_request.dart';
import '../models/expense.dart';
import '../models/favorite.dart';
import '../models/gallery_photo.dart';
import '../models/health_event.dart';
import '../models/living_detail.dart';
import '../models/living_summary.dart';
import '../models/memory.dart';
import '../models/photo_upload.dart';
import '../models/update_living_request.dart';
import '../models/watering.dart';
import '../models/weight_entry.dart';

class LivingApi {
  static final String baseUrl = ApiConfig.baseUrl;

  final Dio _dio;

  /// Dernières réponses des lectures (GET), réutilisées hors ligne.
  final JsonCache _cache;

  /// `true` quand le serveur est injoignable et que l'appli affiche
  /// des données gardées en mémoire. Repasse à `false` dès qu'un appel
  /// réussit. Les écrans l'écoutent pour afficher le bandeau "hors ligne".
  final ValueNotifier<bool> offline = ValueNotifier(false);

  /// [dio] et [cache] sont optionnels : les tests passent un faux
  /// adaptateur HTTP et un cache en mémoire.
  LivingApi({Dio? dio, JsonCache? cache})
    : _cache = cache ?? SharedPrefsJsonCache(),
      _dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: baseUrl,
              connectTimeout: const Duration(seconds: 5),
              receiveTimeout: const Duration(seconds: 5),
            ),
          );

  /// GET avec mémoire :
  /// - réussite -> la réponse est gardée (sur le téléphone) et renvoyée ;
  /// - serveur injoignable -> on renvoie la dernière réponse gardée
  ///   (et [offline] passe à true) au lieu d'une erreur ;
  /// - rien de gardé, ou vraie erreur du back (404, 500…) -> [ApiException].
  ///
  /// [parse] lit le JSON ; il sert aussi à vérifier la réponse avant de la
  /// garder (on ne garde jamais une réponse illisible).
  Future<T> _cachedGet<T>(String path, T Function(dynamic json) parse) async {
    try {
      final response = await _dio.get(path);
      final value = parse(response.data);
      offline.value = false;
      await _cache.write(path, jsonEncode(response.data));
      return value;
    } on DioException catch (e) {
      if (_isUnreachable(e)) {
        final saved = await _cache.read(path);
        if (saved != null) {
          try {
            final value = parse(jsonDecode(saved));
            debugPrint('Hors ligne : $path servi depuis le cache');
            offline.value = true;
            return value;
          } catch (_) {
            // Cache abîmé : on continue vers l'erreur normale.
          }
        }
        offline.value = true;
        throw const ApiException(
          "You're offline and this hasn't been saved on your phone yet.",
        );
      }
      debugPrint('ERREUR LIVING API GET $path : $e');
      throw _toApiException(e);
    } on ApiException {
      rethrow;
    } catch (e, stackTrace) {
      debugPrint('ERREUR LIVING API GET $path : $e\n$stackTrace');
      throw const ApiException('Something went wrong. Please try again.');
    }
  }

  /// Après une écriture réussie (création, édition, photo), le back renvoie
  /// la fiche à jour : on la garde aussi, pour qu'une coupure juste après
  /// ne réaffiche pas l'ancienne version.
  Future<LivingDetail> _rememberDetail(dynamic json) async {
    final living = json['living'] as Map<String, dynamic>;
    final detail = LivingDetail.fromJson(living);
    await _cache.write(
      '/api/living/${detail.id}',
      jsonEncode({'living': living}),
    );
    return detail;
  }

  /// Pas de réponse du tout : serveur éteint, pas de réseau, délai dépassé.
  /// (Un 404 ou un 500, eux, sont de vraies réponses du back.)
  static bool _isUnreachable(DioException e) => e.response == null;

  /// `GET /api/living` -> liste légère pour les cercles.
  Future<List<LivingSummary>> findAll() => _cachedGet('/api/living', (json) {
    final List<dynamic> data = json['livings'];
    return data
        .map((e) => LivingSummary.fromJson(e as Map<String, dynamic>))
        .toList();
  });

  /// `GET /api/living/{id}` -> détail complet pour la carte.
  Future<LivingDetail> findById(int id) => _cachedGet(
    '/api/living/$id',
    (json) => LivingDetail.fromJson(json['living'] as Map<String, dynamic>),
  );

  /// `POST /api/living` -> 201 + le détail du living créé.
  Future<LivingDetail> create(CreateLivingRequest request) async {
    try {
      final response = await _dio.post('/api/living', data: request.toJson());
      return _rememberDetail(response.data);
    } on DioException catch (e) {
      debugPrint('ERREUR LIVING API create : $e');
      throw _toApiException(e);
    } catch (e, stackTrace) {
      debugPrint('ERREUR LIVING API create : $e\n$stackTrace');
      throw const ApiException('Something went wrong. Please try again.');
    }
  }

  /// `DELETE /api/living/{id}` (204) : supprime l'animal et toutes ses
  /// données (photos, pesées, soins).
  Future<void> deleteLiving(int id) async {
    try {
      await _dio.delete('/api/living/$id');
    } on DioException catch (e) {
      debugPrint('ERREUR LIVING API deleteLiving($id) : $e');
      throw _toApiException(e);
    }
  }

  /// `PUT /api/living/{id}` -> renvoie le détail à jour.
  /// Toute erreur est convertie en [ApiException] avec un message affichable.
  Future<LivingDetail> update(int id, UpdateLivingRequest request) async {
    try {
      final response = await _dio.put(
        '/api/living/$id',
        data: request.toJson(),
      );
      return _rememberDetail(response.data);
    } on DioException catch (e) {
      debugPrint('ERREUR LIVING API update($id) : $e');
      throw _toApiException(e);
    } catch (e, stackTrace) {
      debugPrint('ERREUR LIVING API update($id) : $e\n$stackTrace');
      throw const ApiException('Something went wrong. Please try again.');
    }
  }

  /// Change l'avatar ou la cover en une seule action côté UI :
  /// 1. `POST /api/living/{id}/photos` (upload du fichier)
  /// 2. `PUT  /api/living/{id}/avatar|cover` avec l'id de la photo créée.
  /// Renvoie le détail à jour (avec la nouvelle URL).
  Future<LivingDetail> changePhoto(
    int livingId,
    PhotoSlot slot, {
    required List<int> bytes,
    required String filename,
  }) async {
    final photo = await uploadPhoto(livingId, bytes: bytes, filename: filename);
    return setPhoto(livingId, slot, photo.id);
  }

  /// `POST /api/living/{id}/photos` (multipart, champ `file`).
  /// [takenAt] : date de prise de vue lue dans la photo (EXIF), facultative.
  Future<PhotoUpload> uploadPhoto(
    int livingId, {
    required List<int> bytes,
    required String filename,
    DateTime? takenAt,
  }) async {
    try {
      final form = FormData.fromMap({
        'file': MultipartFile.fromBytes(bytes, filename: filename),
        'takenAt': ?(takenAt == null ? null : formatApiDateTime(takenAt)),
      });
      final response = await _dio.post(
        '/api/living/$livingId/photos',
        data: form,
        // Un upload prend plus de temps qu'un simple GET.
        options: Options(
          sendTimeout: const Duration(seconds: 60),
          receiveTimeout: const Duration(seconds: 30),
        ),
      );
      return PhotoUpload.fromJson(response.data as Map<String, dynamic>);
    } on DioException catch (e) {
      debugPrint('ERREUR LIVING API uploadPhoto($livingId) : $e');
      throw _toApiException(e);
    } catch (e, stackTrace) {
      debugPrint('ERREUR LIVING API uploadPhoto($livingId) : $e\n$stackTrace');
      throw const ApiException('Upload failed. Please try again.');
    }
  }

  /// `PUT /api/living/{id}/avatar|cover` `{ "photoId": "…" }`.
  Future<LivingDetail> setPhoto(
    int livingId,
    PhotoSlot slot,
    String photoId,
  ) async {
    try {
      final response = await _dio.put(
        '/api/living/$livingId/${slot.path}',
        data: {'photoId': photoId},
      );
      return _rememberDetail(response.data);
    } on DioException catch (e) {
      debugPrint('ERREUR LIVING API setPhoto($livingId, ${slot.path}) : $e');
      throw _toApiException(e);
    } catch (e, stackTrace) {
      debugPrint('ERREUR LIVING API setPhoto : $e\n$stackTrace');
      throw const ApiException('Something went wrong. Please try again.');
    }
  }

  // ---------- Alertes ----------

  /// Fenêtre des alertes : 1 an (le maximum du back), pour que tout rappel
  /// soit visible dès le jour du soin, même un vaccin annuel. L'urgence
  /// reste lisible grâce au code couleur (vert = plus tard).
  static const alertsHorizonDays = 365;

  /// `GET /api/alerts?days=` -> alertes (en retard + les [days] prochains
  /// jours) et compteurs de la cloche.
  Future<AlertsSummary> findAlerts({int days = alertsHorizonDays}) =>
      _cachedGet(
        '/api/alerts?days=$days',
        (json) => AlertsSummary.fromJson(json as Map<String, dynamic>),
      );

  // ---------- Souvenirs ----------

  /// `GET /api/memories?date=` -> ce qui s'est passé ce jour-là les années
  /// précédentes (photos + journal des préférences).
  Future<MemoryDay> findMemories(DateTime date) => _cachedGet(
    '/api/memories?date=${isoDate(date)}',
    (json) => MemoryDay.fromJson(json as Map<String, dynamic>),
  );

  // ---------- Dépenses ----------

  /// Chemin + filtres ; sert aussi de clé de cache (une mémoire hors ligne
  /// par combinaison animal / mois).
  static String _expensesPath(
    String path, {
    int? livingId,
    required DateTime month,
    int? months,
  }) => Uri(
    path: path,
    queryParameters: {
      'month': monthKey(month),
      'livingId': ?livingId?.toString(),
      'months': ?months?.toString(),
    },
  ).toString();

  /// `GET /api/expenses?livingId=&month=` -> dépenses du mois (récentes
  /// d'abord). Sans [livingId] : tous les animaux.
  Future<List<Expense>> findExpenses({
    int? livingId,
    required DateTime month,
  }) => _cachedGet(
    _expensesPath('/api/expenses', livingId: livingId, month: month),
    (json) => [
      for (final e in (json['expenses'] as List? ?? const []))
        Expense.fromJson(e as Map<String, dynamic>),
    ],
  );

  /// `GET /api/expenses/stats` -> chiffres des graphiques : le mois et les
  /// [months] mois jusqu'à lui.
  Future<ExpenseStats> expenseStats({
    int? livingId,
    required DateTime month,
    int months = 12,
  }) => _cachedGet(
    _expensesPath(
      '/api/expenses/stats',
      livingId: livingId,
      month: month,
      months: months,
    ),
    (json) => ExpenseStats.fromJson(json as Map<String, dynamic>),
  );

  /// `POST /api/expenses` (201) ou `PUT /api/expenses/{id}`.
  Future<Expense> saveExpense(SaveExpenseRequest request, {int? id}) async {
    try {
      final response = id == null
          ? await _dio.post('/api/expenses', data: request.toJson())
          : await _dio.put('/api/expenses/$id', data: request.toJson());
      return Expense.fromJson(response.data as Map<String, dynamic>);
    } on DioException catch (e) {
      debugPrint('ERREUR LIVING API saveExpense : $e');
      throw _toApiException(e);
    } catch (e, stackTrace) {
      debugPrint('ERREUR LIVING API saveExpense : $e\n$stackTrace');
      throw const ApiException('Something went wrong. Please try again.');
    }
  }

  /// `DELETE /api/expenses/{id}` (204).
  Future<void> deleteExpense(int id) async {
    try {
      await _dio.delete('/api/expenses/$id');
    } on DioException catch (e) {
      debugPrint('ERREUR LIVING API deleteExpense($id) : $e');
      throw _toApiException(e);
    }
  }

  // ---------- Journal des préférences ----------

  /// `GET /api/living/{id}/favorites` -> journal, préférées actuelles,
  /// évolution par catégorie et ce qu'il déteste.
  Future<FavoriteJournal> findFavorites(int livingId) => _cachedGet(
    '/api/living/$livingId/favorites',
    (json) => FavoriteJournal.fromJson(json as Map<String, dynamic>),
  );

  /// `POST /api/living/{id}/favorites` (201) ou `PUT …/favorites/{entryId}`.
  Future<FavoriteEntry> saveFavorite(
    int livingId,
    SaveFavoriteRequest request, {
    int? entryId,
  }) async {
    final path = '/api/living/$livingId/favorites';
    try {
      final response = entryId == null
          ? await _dio.post(path, data: request.toJson())
          : await _dio.put('$path/$entryId', data: request.toJson());
      return FavoriteEntry.fromJson(response.data as Map<String, dynamic>);
    } on DioException catch (e) {
      debugPrint('ERREUR LIVING API saveFavorite($livingId) : $e');
      throw _toApiException(e);
    } catch (e, stackTrace) {
      debugPrint('ERREUR LIVING API saveFavorite : $e\n$stackTrace');
      throw const ApiException('Something went wrong. Please try again.');
    }
  }

  /// `DELETE /api/living/{id}/favorites/{entryId}` (204). Les photos
  /// restent dans la galerie.
  Future<void> deleteFavorite(int livingId, int entryId) async {
    try {
      await _dio.delete('/api/living/$livingId/favorites/$entryId');
    } on DioException catch (e) {
      debugPrint('ERREUR LIVING API deleteFavorite($entryId) : $e');
      throw _toApiException(e);
    }
  }

  // ---------- Arrosage (plantes) ----------

  /// `GET /api/living/{id}/waterings` -> historique + prochain arrosage.
  Future<WateringHistory> findWaterings(int livingId) => _cachedGet(
    '/api/living/$livingId/waterings',
    (json) => WateringHistory.fromJson(json as Map<String, dynamic>),
  );

  /// `POST /api/living/{id}/waterings` -> l'arrosage créé (201).
  Future<Watering> addWatering(int livingId, DateTime wateredOn) async {
    try {
      final response = await _dio.post(
        '/api/living/$livingId/waterings',
        data: wateringRequest(wateredOn),
      );
      return Watering.fromJson(response.data as Map<String, dynamic>);
    } on DioException catch (e) {
      debugPrint('ERREUR LIVING API addWatering($livingId) : $e');
      throw _toApiException(e);
    } catch (e, stackTrace) {
      debugPrint('ERREUR LIVING API addWatering : $e\n$stackTrace');
      throw const ApiException('Something went wrong. Please try again.');
    }
  }

  /// `DELETE /api/living/{id}/waterings/{wateringId}` (204), ex. "Undo".
  Future<void> deleteWatering(int livingId, int wateringId) async {
    try {
      await _dio.delete('/api/living/$livingId/waterings/$wateringId');
    } on DioException catch (e) {
      debugPrint('ERREUR LIVING API deleteWatering($wateringId) : $e');
      throw _toApiException(e);
    }
  }

  // ---------- Galerie photo ----------

  /// `GET /api/living/{id}/photos` -> galerie d'un animal (récentes d'abord).
  Future<List<GalleryPhoto>> findGallery(int livingId) =>
      _cachedGet('/api/living/$livingId/photos', (json) {
        final List<dynamic> data = json['photos'];
        return data
            .map((e) => GalleryPhoto.fromJson(e as Map<String, dynamic>))
            .toList();
      });

  /// `GET /api/photos` -> une page de "All photos", filtres facultatifs.
  /// [year] : toute l'année (du 1er janvier au 1er janvier suivant).
  Future<PhotoPage> searchPhotos({
    int? livingId,
    int? year,
    int page = 0,
    int size = 60,
  }) {
    final query = <String, String>{
      'page': '$page',
      'size': '$size',
      'livingId': ?livingId?.toString(),
      'from': ?(year == null ? null : '$year-01-01'),
      'to': ?(year == null ? null : '${year + 1}-01-01'),
    };
    // Le chemin complet (avec les filtres) sert de clé de cache :
    // chaque combinaison de filtres a sa propre mémoire hors ligne.
    final path = Uri(path: '/api/photos', queryParameters: query).toString();
    return _cachedGet(
      path,
      (json) => PhotoPage.fromJson(json as Map<String, dynamic>),
    );
  }

  /// `GET /api/photos/years` -> années qui ont des photos (récentes d'abord).
  Future<List<int>> photoYears() => _cachedGet(
    '/api/photos/years',
    (json) => [
      for (final y in (json['years'] as List? ?? const [])) (y as num).toInt(),
    ],
  );

  /// `DELETE /api/living/{id}/photos/{photoId}` (204).
  Future<void> deletePhoto(int livingId, String photoId) async {
    try {
      await _dio.delete('/api/living/$livingId/photos/$photoId');
    } on DioException catch (e) {
      debugPrint('ERREUR LIVING API deletePhoto($photoId) : $e');
      throw _toApiException(e);
    }
  }

  // ---------- Suivi du poids ----------

  /// `GET /api/living/{id}/weights` -> pesées, de la plus ancienne
  /// à la plus récente.
  Future<List<WeightEntry>> findWeights(int livingId) =>
      _cachedGet('/api/living/$livingId/weights', (json) {
        final List<dynamic> data = json['entries'];
        return data
            .map((e) => WeightEntry.fromJson(e as Map<String, dynamic>))
            .toList();
      });

  /// `POST /api/living/{id}/weights` -> la pesée créée (201).
  Future<WeightEntry> addWeight(
    int livingId,
    CreateWeightEntryRequest request,
  ) async {
    try {
      final response = await _dio.post(
        '/api/living/$livingId/weights',
        data: request.toJson(),
      );
      return WeightEntry.fromJson(response.data as Map<String, dynamic>);
    } on DioException catch (e) {
      debugPrint('ERREUR LIVING API addWeight($livingId) : $e');
      throw _toApiException(e);
    } catch (e, stackTrace) {
      debugPrint('ERREUR LIVING API addWeight : $e\n$stackTrace');
      throw const ApiException('Something went wrong. Please try again.');
    }
  }

  /// `DELETE /api/living/{id}/weights/{entryId}` (204).
  Future<void> deleteWeight(int livingId, int entryId) async {
    try {
      await _dio.delete('/api/living/$livingId/weights/$entryId');
    } on DioException catch (e) {
      debugPrint('ERREUR LIVING API deleteWeight($entryId) : $e');
      throw _toApiException(e);
    }
  }

  // ---------- Carnet de santé ----------

  /// `GET /api/living/{id}/health` -> rappels + historique.
  Future<HealthSummary> findHealth(int livingId) => _cachedGet(
    '/api/living/$livingId/health',
    (json) => HealthSummary.fromJson(json as Map<String, dynamic>),
  );

  /// `POST /api/living/{id}/health/events` -> le soin créé (201).
  Future<HealthEvent> addHealthEvent(
    int livingId,
    SaveHealthEventRequest request,
  ) => _saveHealthEvent(
    () => _dio.post(
      '/api/living/$livingId/health/events',
      data: request.toJson(),
    ),
  );

  /// `PUT /api/living/{id}/health/events/{eventId}` -> le soin modifié.
  Future<HealthEvent> updateHealthEvent(
    int livingId,
    int eventId,
    SaveHealthEventRequest request,
  ) => _saveHealthEvent(
    () => _dio.put(
      '/api/living/$livingId/health/events/$eventId',
      data: request.toJson(),
    ),
  );

  Future<HealthEvent> _saveHealthEvent(
    Future<Response<dynamic>> Function() call,
  ) async {
    try {
      final response = await call();
      return HealthEvent.fromJson(response.data as Map<String, dynamic>);
    } on DioException catch (e) {
      debugPrint('ERREUR LIVING API saveHealthEvent : $e');
      throw _toApiException(e);
    } catch (e, stackTrace) {
      debugPrint('ERREUR LIVING API saveHealthEvent : $e\n$stackTrace');
      throw const ApiException('Something went wrong. Please try again.');
    }
  }

  /// `DELETE /api/living/{id}/health/events/{eventId}` (204).
  Future<void> deleteHealthEvent(int livingId, int eventId) async {
    try {
      await _dio.delete('/api/living/$livingId/health/events/$eventId');
    } on DioException catch (e) {
      debugPrint('ERREUR LIVING API deleteHealthEvent($eventId) : $e');
      throw _toApiException(e);
    }
  }

  static ApiException _toApiException(DioException e) {
    final status = e.response?.statusCode;
    final data = e.response?.data;

    // ProblemDetail du back : { "detail": "...", "status": 400, ... }
    if (data is Map && data['detail'] is String) {
      return ApiException(data['detail'] as String, statusCode: status);
    }
    return switch (status) {
      400 => ApiException('Some fields are invalid.', statusCode: status),
      404 => ApiException('This pet no longer exists.', statusCode: status),
      413 => ApiException('Image too large (max 10 MB).', statusCode: status),
      null => const ApiException(
        "You're offline: changes can't be saved right now.",
      ),
      _ => ApiException('Server error ($status).', statusCode: status),
    };
  }
}
