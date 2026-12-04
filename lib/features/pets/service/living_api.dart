import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../../core/api_config.dart';
import '../../../core/cache/json_cache.dart';
import '../../../core/api_exception.dart';
import '../models/create_living_request.dart';
import '../models/health_event.dart';
import '../models/living_detail.dart';
import '../models/living_summary.dart';
import '../models/photo_upload.dart';
import '../models/update_living_request.dart';
import '../models/weight_entry.dart';

class LivingApi {
  static const String baseUrl = ApiConfig.baseUrl;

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
  Future<PhotoUpload> uploadPhoto(
    int livingId, {
    required List<int> bytes,
    required String filename,
  }) async {
    try {
      final form = FormData.fromMap({
        'file': MultipartFile.fromBytes(bytes, filename: filename),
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
