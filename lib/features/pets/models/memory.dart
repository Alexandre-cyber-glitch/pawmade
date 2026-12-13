import 'favorite.dart';
import 'gallery_photo.dart';
import 'living_labels.dart';

/// "Il y a un an aujourd'hui" (`GET /api/memories`) : ce qui s'est passé le
/// même jour les années précédentes, l'année la plus récente d'abord.
class MemoryDay {
  final DateTime date;
  final List<MemoryYear> years;

  const MemoryDay({required this.date, this.years = const []});

  bool get isEmpty => years.isEmpty;

  factory MemoryDay.fromJson(Map<String, dynamic> json) {
    final date =
        DateTime.tryParse(readString(json, 'date') ?? '') ?? DateTime.now();
    return MemoryDay(
      date: DateTime(date.year, date.month, date.day),
      years: [
        for (final y in (json['years'] as List? ?? const []))
          MemoryYear.fromJson(y as Map<String, dynamic>),
      ],
    );
  }
}

/// Une année passée, avec un bloc par animal ou plante.
class MemoryYear {
  final int year;
  final int yearsAgo;
  final List<MemoryLiving> livings;

  const MemoryYear({
    required this.year,
    required this.yearsAgo,
    this.livings = const [],
  });

  /// "1 year ago", "3 years ago".
  String get label => yearsAgo == 1 ? '1 year ago' : '$yearsAgo years ago';

  factory MemoryYear.fromJson(Map<String, dynamic> json) => MemoryYear(
    year: (json['year'] as num?)?.toInt() ?? 0,
    yearsAgo: (json['yearsAgo'] as num?)?.toInt() ?? 0,
    livings: [
      for (final l in (json['livings'] as List? ?? const []))
        MemoryLiving.fromJson(l as Map<String, dynamic>),
    ],
  );
}

/// Les souvenirs d'un animal cette année-là.
class MemoryLiving {
  final int livingId;
  final String livingName;

  /// Photo mise en avant (1re photo du jour, sinon du journal, sinon avatar).
  final String? coverUrl;

  /// Photos de galerie : même modèle que la galerie, pour réutiliser la
  /// visionneuse plein écran.
  final List<GalleryPhoto> photos;
  final List<MemoryEntry> entries;

  const MemoryLiving({
    required this.livingId,
    required this.livingName,
    this.coverUrl,
    this.photos = const [],
    this.entries = const [],
  });

  factory MemoryLiving.fromJson(Map<String, dynamic> json) {
    final livingId = (json['livingId'] as num).toInt();
    final livingName = readString(json, 'livingName') ?? '';
    return MemoryLiving(
      livingId: livingId,
      livingName: livingName,
      coverUrl: readString(json, 'coverUrl'),
      photos: [
        for (final p in (json['photos'] as List? ?? const []))
          GalleryPhoto.fromJson({
            ...(p as Map<String, dynamic>),
            'livingId': livingId,
            'livingName': livingName,
          }),
      ],
      entries: [
        for (final e in (json['entries'] as List? ?? const []))
          MemoryEntry.fromJson(e as Map<String, dynamic>),
      ],
    );
  }
}

/// Une entrée du journal des préférences écrite ce jour-là.
class MemoryEntry {
  final int id;
  final FavoriteCategory category;
  final FavoriteSentiment sentiment;
  final String title;
  final String? note;
  final List<String> photoUrls;

  const MemoryEntry({
    required this.id,
    required this.category,
    required this.sentiment,
    required this.title,
    this.note,
    this.photoUrls = const [],
  });

  factory MemoryEntry.fromJson(Map<String, dynamic> json) => MemoryEntry(
    id: (json['id'] as num).toInt(),
    category: FavoriteCategory.fromApi(readString(json, 'category')),
    sentiment: FavoriteSentiment.fromApi(readString(json, 'sentiment')),
    title: readString(json, 'title') ?? '',
    note: readString(json, 'note'),
    photoUrls: [
      for (final u in (json['photoUrls'] as List? ?? const []))
        if (u is String && u.isNotEmpty) u,
    ],
  );
}

/// 2026-12-13 -> "13 December".
String formatDayMonth(DateTime d) => '${d.day} ${monthNames[d.month - 1]}';

/// 2026-12-13 -> "2026-12-13" (paramètre `date` du back).
String isoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';
