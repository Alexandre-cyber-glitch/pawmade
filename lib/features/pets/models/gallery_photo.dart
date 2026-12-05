import 'living_labels.dart';

/// Une photo de galerie (`GalleryPhotoResponse` côté back).
class GalleryPhoto {
  final String id;
  final String url;
  final DateTime takenAt;
  final int? width;
  final int? height;
  final int? livingId;
  final String? livingName;

  const GalleryPhoto({
    required this.id,
    required this.url,
    required this.takenAt,
    this.width,
    this.height,
    this.livingId,
    this.livingName,
  });

  factory GalleryPhoto.fromJson(Map<String, dynamic> json) => GalleryPhoto(
    id: json['id'] as String,
    url: readString(json, 'url') ?? '',
    takenAt:
        DateTime.tryParse(readString(json, 'takenAt') ?? '') ??
        DateTime.fromMillisecondsSinceEpoch(0),
    width: (json['width'] as num?)?.toInt(),
    height: (json['height'] as num?)?.toInt(),
    livingId: (json['livingId'] as num?)?.toInt(),
    livingName: readString(json, 'livingName'),
  );
}

/// Une page de la recherche "All photos".
class PhotoPage {
  final List<GalleryPhoto> photos;
  final int page;
  final int totalPages;
  final int totalElements;

  const PhotoPage({
    required this.photos,
    required this.page,
    required this.totalPages,
    required this.totalElements,
  });

  bool get hasMore => page + 1 < totalPages;

  factory PhotoPage.fromJson(Map<String, dynamic> json) => PhotoPage(
    photos: [
      for (final p in (json['photos'] as List? ?? const []))
        GalleryPhoto.fromJson(p as Map<String, dynamic>),
    ],
    page: (json['page'] as num?)?.toInt() ?? 0,
    totalPages: (json['totalPages'] as num?)?.toInt() ?? 0,
    totalElements: (json['totalElements'] as num?)?.toInt() ?? 0,
  );
}

/// Photos d'un même mois, pour les titres "December 2026" de la grille.
class PhotoMonth {
  final DateTime month; // 1er jour du mois
  final List<GalleryPhoto> photos;

  const PhotoMonth(this.month, this.photos);

  String get label => '${_months[month.month - 1]} ${month.year}';
}

const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// Regroupe par mois des photos déjà triées (récentes d'abord),
/// sans changer leur ordre.
List<PhotoMonth> groupByMonth(List<GalleryPhoto> photos) {
  final groups = <PhotoMonth>[];
  for (final photo in photos) {
    final month = DateTime(photo.takenAt.year, photo.takenAt.month);
    if (groups.isEmpty || groups.last.month != month) {
      groups.add(PhotoMonth(month, []));
    }
    groups.last.photos.add(photo);
  }
  return groups;
}

/// "2026-05-01T14:30:00" : date + heure locales, format attendu par le back.
String formatApiDateTime(DateTime d) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year.toString().padLeft(4, '0')}-${two(d.month)}-${two(d.day)}'
      'T${two(d.hour)}:${two(d.minute)}:${two(d.second)}';
}
