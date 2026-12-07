import 'package:flutter/material.dart';

import 'living_labels.dart';
import 'update_living_request.dart' show formatApiDate;

/// Catégorie du journal des préférences (`FavoriteCategory` côté back),
/// dans l'ordre d'affichage, avec son icône et sa couleur.
enum FavoriteCategory {
  toy('TOY', 'Toy', Icons.sports_baseball_outlined, Color(0xFFD85A30)),
  treat('TREAT', 'Treat', Icons.cookie_outlined, Color(0xFFBA7517)),
  food('FOOD', 'Food', Icons.restaurant_outlined, Color(0xFF8E7CC3)),
  place('PLACE', 'Place', Icons.place_outlined, Color(0xFF1D9E75)),
  activity('ACTIVITY', 'Activity', Icons.directions_run, Color(0xFF4A8FE2)),
  friend('FRIEND', 'Friend', Icons.pets_outlined, Color(0xFFE07A9B)),
  other('OTHER', 'Other', Icons.more_horiz, Color(0xFF8A817C));

  final String apiName;
  final String label;
  final IconData icon;
  final Color color;

  const FavoriteCategory(this.apiName, this.label, this.icon, this.color);

  static FavoriteCategory fromApi(String? value) =>
      values.firstWhere((c) => c.apiName == value, orElse: () => other);
}

/// Il adore (sa préférée du moment) ou il déteste.
enum FavoriteSentiment {
  loves('LOVES', 'Loves', Icons.favorite_rounded, Color(0xFFD4537E)),
  dislikes(
    'DISLIKES',
    'Dislikes',
    Icons.thumb_down_alt_rounded,
    Color(0xFF6B6560),
  );

  final String apiName;
  final String label;
  final IconData icon;
  final Color color;

  const FavoriteSentiment(this.apiName, this.label, this.icon, this.color);

  static FavoriteSentiment fromApi(String? value) =>
      values.firstWhere((s) => s.apiName == value, orElse: () => loves);
}

/// Photo d'une entrée (une photo de la galerie).
class EntryPhoto {
  final String id;
  final String? url;

  const EntryPhoto({required this.id, this.url});

  factory EntryPhoto.fromJson(Map<String, dynamic> json) =>
      EntryPhoto(id: json['id'] as String, url: readString(json, 'url'));
}

DateTime _readDate(Map<String, dynamic> json, String key) =>
    DateTime.tryParse(readString(json, key) ?? '') ??
    DateTime.fromMillisecondsSinceEpoch(0);

/// Une entrée du journal (`FavoriteEntryResponse` côté back).
class FavoriteEntry {
  final int id;
  final int livingId;
  final FavoriteCategory category;
  final FavoriteSentiment sentiment;
  final String title;
  final String? note;
  final DateTime notedOn;
  final List<EntryPhoto> photos;

  const FavoriteEntry({
    required this.id,
    required this.livingId,
    required this.category,
    required this.sentiment,
    required this.title,
    required this.notedOn,
    this.note,
    this.photos = const [],
  });

  factory FavoriteEntry.fromJson(Map<String, dynamic> json) => FavoriteEntry(
    id: (json['id'] as num).toInt(),
    livingId: (json['livingId'] as num).toInt(),
    category: FavoriteCategory.fromApi(readString(json, 'category')),
    sentiment: FavoriteSentiment.fromApi(readString(json, 'sentiment')),
    title: readString(json, 'title') ?? '',
    note: readString(json, 'note'),
    notedOn: _readDate(json, 'notedOn'),
    photos: [
      for (final p in (json['photos'] as List? ?? const []))
        EntryPhoto.fromJson(p as Map<String, dynamic>),
    ],
  );
}

/// Une période pendant laquelle [title] était la préférée de [category].
class FavoriteReign {
  final FavoriteCategory category;
  final String title;
  final DateTime since;

  /// Jour où une autre l'a remplacée ; null = c'est toujours elle.
  final DateTime? until;
  final int days;
  final int entryId;
  final String? photoUrl;

  const FavoriteReign({
    required this.category,
    required this.title,
    required this.since,
    required this.days,
    required this.entryId,
    this.until,
    this.photoUrl,
  });

  bool get isCurrent => until == null;

  factory FavoriteReign.fromJson(Map<String, dynamic> json) => FavoriteReign(
    category: FavoriteCategory.fromApi(readString(json, 'category')),
    title: readString(json, 'title') ?? '',
    since: _readDate(json, 'since'),
    until: DateTime.tryParse(readString(json, 'until') ?? ''),
    days: (json['days'] as num?)?.toInt() ?? 0,
    entryId: (json['entryId'] as num?)?.toInt() ?? 0,
    photoUrl: readString(json, 'photoUrl'),
  );
}

/// Quelque chose qu'il déteste (une seule fois, première date notée).
class FavoriteDislike {
  final FavoriteCategory category;
  final String title;
  final DateTime since;
  final int entryId;

  const FavoriteDislike({
    required this.category,
    required this.title,
    required this.since,
    required this.entryId,
  });

  factory FavoriteDislike.fromJson(Map<String, dynamic> json) =>
      FavoriteDislike(
        category: FavoriteCategory.fromApi(readString(json, 'category')),
        title: readString(json, 'title') ?? '',
        since: _readDate(json, 'since'),
        entryId: (json['entryId'] as num?)?.toInt() ?? 0,
      );
}

/// Le journal d'un living et ce qu'on en déduit (`GetFavoritesResponse`).
class FavoriteJournal {
  /// Plus récente d'abord.
  final List<FavoriteEntry> entries;

  /// La préférée actuelle de chaque catégorie.
  final List<FavoriteReign> current;

  /// Toutes les périodes, plus récente d'abord.
  final List<FavoriteReign> reigns;
  final List<FavoriteDislike> dislikes;

  const FavoriteJournal({
    this.entries = const [],
    this.current = const [],
    this.reigns = const [],
    this.dislikes = const [],
  });

  bool get isEmpty => entries.isEmpty;

  /// Périodes d'une catégorie (plus récente d'abord).
  List<FavoriteReign> reignsOf(FavoriteCategory c) => [
    for (final r in reigns)
      if (r.category == c) r,
  ];

  List<FavoriteDislike> dislikesOf(FavoriteCategory? c) => [
    for (final d in dislikes)
      if (c == null || d.category == c) d,
  ];

  List<FavoriteEntry> entriesOf(FavoriteCategory? c) => [
    for (final e in entries)
      if (c == null || e.category == c) e,
  ];

  FavoriteReign? currentOf(FavoriteCategory c) {
    for (final r in current) {
      if (r.category == c) return r;
    }
    return null;
  }

  factory FavoriteJournal.fromJson(Map<String, dynamic> json) {
    List<T> list<T>(String key, T Function(Map<String, dynamic>) parse) => [
      for (final item in (json[key] as List? ?? const []))
        parse(item as Map<String, dynamic>),
    ];
    return FavoriteJournal(
      entries: list('entries', FavoriteEntry.fromJson),
      current: list('current', FavoriteReign.fromJson),
      reigns: list('reigns', FavoriteReign.fromJson),
      dislikes: list('dislikes', FavoriteDislike.fromJson),
    );
  }
}

/// Corps du POST / PUT d'une entrée.
class SaveFavoriteRequest {
  final FavoriteCategory category;
  final FavoriteSentiment sentiment;
  final String title;
  final String? note;
  final DateTime notedOn;

  /// Photos déjà envoyées dans la galerie, dans l'ordre.
  final List<String> photoIds;

  const SaveFavoriteRequest({
    required this.category,
    required this.sentiment,
    required this.title,
    required this.notedOn,
    this.note,
    this.photoIds = const [],
  });

  Map<String, dynamic> toJson() => {
    'category': category.apiName,
    'sentiment': sentiment.apiName,
    'title': title,
    'note': note,
    'notedOn': formatApiDate(notedOn),
    'photoIds': photoIds,
  };
}

/// "12 days", "2 months", "1 year"… (durée d'une période).
String formatDuration(int days) {
  if (days < 1) return 'today';
  if (days < 31) return days == 1 ? '1 day' : '$days days';
  final months = (days / 30.44).round();
  if (months < 12) return months == 1 ? '1 month' : '$months months';
  final years = days / 365.25;
  final rounded = (years * 2).round() / 2; // à la demi-année
  final label = rounded == rounded.roundToDouble()
      ? rounded.toInt().toString()
      : rounded.toStringAsFixed(1);
  return rounded == 1 ? '1 year' : '$label years';
}
