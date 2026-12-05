import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pawmade/core/exif_date.dart';
import 'package:pawmade/features/pets/models/gallery_photo.dart';

GalleryPhoto photo(String id, DateTime takenAt) =>
    GalleryPhoto(id: id, url: '/api/photos/$id/content', takenAt: takenAt);

void main() {
  group('JSON du back', () {
    test('photo de galerie', () {
      final p = GalleryPhoto.fromJson({
        'id': 'abc',
        'url': '/api/photos/abc/content',
        'takenAt': '2026-05-01T14:30:00',
        'width': 2048,
        'height': 1536,
        'livingId': 1,
        'livingName': 'Warm Waffle',
      });
      expect(p.takenAt, DateTime(2026, 5, 1, 14, 30));
      expect(p.width, 2048);
      expect(p.livingName, 'Warm Waffle');
    });

    test('page : il en reste tant que page + 1 < totalPages', () {
      PhotoPage page(int n, int total) => PhotoPage.fromJson({
        'photos': [],
        'page': n,
        'totalPages': total,
        'totalElements': 0,
      });
      expect(page(0, 3).hasMore, isTrue);
      expect(page(2, 3).hasMore, isFalse);
      expect(page(0, 0).hasMore, isFalse);
    });
  });

  group('groupByMonth', () {
    test('un groupe par mois, ordre conservé', () {
      final groups = groupByMonth([
        photo('a', DateTime(2026, 12, 3)),
        photo('b', DateTime(2026, 12, 1)),
        photo('c', DateTime(2026, 11, 20)),
        photo('d', DateTime(2025, 11, 20)),
      ]);
      expect(groups.map((g) => g.label), [
        'December 2026',
        'November 2026',
        'November 2025',
      ]);
      expect(groups.first.photos.map((p) => p.id), ['a', 'b']);
    });

    test('liste vide', () => expect(groupByMonth(const []), isEmpty));
  });

  test('formatApiDateTime : date + heure locales', () {
    expect(
      formatApiDateTime(DateTime(2026, 5, 1, 9, 5, 7)),
      '2026-05-01T09:05:07',
    );
  });

  group('date EXIF', () {
    test('format EXIF', () {
      expect(
        parseExifDate('2024:05:01 14:30:00'),
        DateTime(2024, 5, 1, 14, 30),
      );
      expect(parseExifDate(' 2024:05:01 14:30:00\u0000'), isNotNull);
    });

    test('valeurs vides ou absurdes', () {
      expect(parseExifDate(null), isNull);
      expect(parseExifDate(''), isNull);
      expect(parseExifDate('0000:00:00 00:00:00'), isNull);
      expect(parseExifDate('pas une date'), isNull);
    });

    test('lit la date dans un vrai JPEG', () {
      final image = img.Image(width: 8, height: 8);
      image.exif.exifIfd['DateTimeOriginal'] = '2023:07:14 10:20:30';
      final jpeg = img.encodeJpg(image);

      expect(photoTakenAt(jpeg), DateTime(2023, 7, 14, 10, 20, 30));
    });

    test('pas d\'EXIF (PNG, capture d\'écran) : null', () {
      final png = img.encodePng(img.Image(width: 4, height: 4));
      expect(photoTakenAt(png), isNull);
    });
  });
}
