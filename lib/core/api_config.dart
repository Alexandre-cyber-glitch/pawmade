import 'package:flutter/foundation.dart';

/// Configuration réseau commune à toute l'appli.
class ApiConfig {
  ApiConfig._();

  /// Adresse du back sur le téléphone (Android). Change-la ici uniquement.
  static const String phoneBaseUrl = 'http://192.168.1.101:8080';

  /// Adresse forcée au build :
  /// `flutter run -d chrome --dart-define=API_BASE_URL=http://localhost:8080`
  static const String _override = String.fromEnvironment('API_BASE_URL');

  /// Adresse du back utilisée partout.
  ///
  /// - forcée par `API_BASE_URL` si elle est donnée ;
  /// - sur le web en dev (`flutter run -d chrome`, site sur un port au
  ///   hasard) : le back local, [webDevBaseUrl] (autorisé par le CORS) ;
  /// - sur le web en release (`flutter build web`, servi par le back) :
  ///   l'adresse du site lui-même. Le site et l'API ont la même origine :
  ///   aucune IP à recompiler, et pas de CORS ;
  /// - sinon (téléphone) : [phoneBaseUrl].
  static final String baseUrl = _override.isNotEmpty
      ? _override
      : !kIsWeb
      ? phoneBaseUrl
      : kDebugMode
      ? webDevBaseUrl
      : Uri.base.origin;

  /// Back local quand l'appli web tourne avec `flutter run`.
  static const String webDevBaseUrl = 'http://localhost:8080';
}
