import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Garde les photos téléchargées dans un dossier de l'appli, pour les
/// réafficher hors ligne (et ne pas les retélécharger à chaque lancement).
///
/// Une photo du back ne change jamais à une adresse donnée
/// (`/api/photos/{uuid}/content`) : on peut donc la garder sans limite
/// de durée. Une nouvelle photo = une nouvelle adresse.
///
/// Sur le web, pas de dossier : le navigateur garde déjà les images
/// grâce à l'en-tête `Cache-Control: immutable` envoyé par le back.
class ImageDiskCache {
  /// Instance utilisée par l'appli.
  static ImageDiskCache instance = ImageDiskCache();

  final Future<Directory?> Function() _directory;
  final Future<Uint8List> Function(String url) _fetch;

  /// [directory] et [fetch] sont remplaçables dans les tests.
  ImageDiskCache({
    Future<Directory?> Function()? directory,
    Future<Uint8List> Function(String url)? fetch,
  }) : _directory = directory ?? _defaultDirectory,
       _fetch = fetch ?? _defaultFetch;

  Directory? _resolvedDirectory;
  bool _directoryResolved = false;

  /// Octets de l'image : depuis le disque si on l'a déjà, sinon téléchargée
  /// puis enregistrée. Lève une erreur si elle n'est ni sur le disque
  /// ni joignable (le widget affiche alors son image de secours).
  Future<Uint8List> load(String url) async {
    final file = await _fileFor(url);
    if (file != null) {
      try {
        if (await file.exists()) {
          final bytes = await file.readAsBytes();
          if (bytes.isNotEmpty) return bytes;
        }
      } catch (e) {
        debugPrint('Image en cache illisible ($url) : $e');
      }
    }

    final bytes = await _fetch(url);
    if (file != null && bytes.isNotEmpty) {
      try {
        await file.parent.create(recursive: true);
        await file.writeAsBytes(bytes, flush: true);
      } catch (e) {
        debugPrint('Image non gardée ($url) : $e');
      }
    }
    return bytes;
  }

  /// Nom de fichier tiré du chemin de l'URL (sans l'adresse du serveur :
  /// si l'IP du PC change, les photos gardées restent valables).
  @visibleForTesting
  static String fileNameFor(String url) {
    final uri = Uri.tryParse(url);
    final key = uri == null ? url : '${uri.path}?${uri.query}';
    return base64Url.encode(utf8.encode(key)).replaceAll('=', '');
  }

  Future<File?> _fileFor(String url) async {
    if (!_directoryResolved) {
      _directoryResolved = true;
      try {
        _resolvedDirectory = await _directory();
      } catch (e) {
        debugPrint('Pas de dossier pour les images : $e');
      }
    }
    final dir = _resolvedDirectory;
    return dir == null ? null : File('${dir.path}/${fileNameFor(url)}');
  }

  static Future<Directory?> _defaultDirectory() async {
    if (kIsWeb) return null;
    final base = await getApplicationSupportDirectory();
    return Directory('${base.path}/images');
  }

  /// Client HTTP de base, partagé (comme le fait `NetworkImage`).
  static HttpClient? _client;

  static Future<Uint8List> _defaultFetch(String url) async {
    final client = _client ??= HttpClient()
      ..connectionTimeout = const Duration(seconds: 5);
    final request = await client.getUrl(Uri.parse(url));
    final response = await request.close();
    if (response.statusCode != HttpStatus.ok) {
      await response.drain<void>();
      throw HttpException('HTTP ${response.statusCode}', uri: Uri.parse(url));
    }
    return consolidateHttpClientResponseBytes(response);
  }
}
