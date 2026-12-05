import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

/// Date de prise de vue écrite par l'appareil photo dans un JPEG (EXIF),
/// ou `null` si absente / illisible (PNG, capture d'écran, photo retouchée…).
///
/// Format EXIF : "2024:05:01 14:30:00" (heure locale de l'appareil).
DateTime? photoTakenAt(Uint8List bytes) {
  try {
    final exif = img.decodeJpgExif(bytes);
    if (exif == null) return null;
    final raw =
        exif.exifIfd['DateTimeOriginal']?.toString() ??
        exif.imageIfd['DateTime']?.toString();
    return parseExifDate(raw);
  } catch (e) {
    debugPrint('EXIF illisible : $e');
    return null;
  }
}

/// "2024:05:01 14:30:00" -> DateTime(2024, 5, 1, 14, 30). Null si invalide
/// (certains appareils écrivent "0000:00:00 00:00:00").
@visibleForTesting
DateTime? parseExifDate(String? raw) {
  if (raw == null) return null;
  final match = RegExp(
    r'^(\d{4}):(\d{2}):(\d{2})[ T](\d{2}):(\d{2}):(\d{2})',
  ).firstMatch(raw.trim());
  if (match == null) return null;
  final p = [for (var i = 1; i <= 6; i++) int.parse(match.group(i)!)];
  if (p[0] < 1900 || p[1] < 1 || p[1] > 12 || p[2] < 1 || p[2] > 31) {
    return null;
  }
  return DateTime(p[0], p[1], p[2], p[3], p[4], p[5]);
}
