import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Petit stockage clé -> texte pour garder les dernières réponses du back
/// (et les réafficher hors ligne, même après un redémarrage de l'appli).
///
/// "Best effort" : une erreur de stockage ne doit jamais faire planter
/// un appel réseau qui, lui, a réussi.
abstract class JsonCache {
  Future<String?> read(String key);

  Future<void> write(String key, String value);
}

/// Version persistante (fichier de préférences du téléphone,
/// localStorage sur le web).
class SharedPrefsJsonCache implements JsonCache {
  static const _prefix = 'api_cache:';

  Future<SharedPreferences>? _prefs;

  Future<SharedPreferences> get _instance =>
      _prefs ??= SharedPreferences.getInstance();

  @override
  Future<String?> read(String key) async {
    try {
      return (await _instance).getString('$_prefix$key');
    } catch (e) {
      debugPrint('Cache illisible ($key) : $e');
      return null;
    }
  }

  @override
  Future<void> write(String key, String value) async {
    try {
      await (await _instance).setString('$_prefix$key', value);
    } catch (e) {
      debugPrint('Cache non enregistré ($key) : $e');
    }
  }
}

/// Version en mémoire (tests).
class MemoryJsonCache implements JsonCache {
  final values = <String, String>{};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;
}
