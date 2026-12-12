import 'package:flutter_test/flutter_test.dart';
import 'package:pawmade/features/pets/models/expense.dart';
import 'package:pawmade/features/pets/models/favorite.dart';

FavoriteEntry entry(int id, FavoriteCategory c, {String title = 'X'}) =>
    FavoriteEntry(
      id: id,
      livingId: 1,
      category: c,
      sentiment: FavoriteSentiment.loves,
      title: title,
      notedOn: DateTime(2026, 12, id),
    );

FavoriteReign reign(FavoriteCategory c, String title, {DateTime? until}) =>
    FavoriteReign(
      category: c,
      title: title,
      since: DateTime(2026, 1, 1),
      until: until,
      days: 10,
      entryId: 1,
    );

void main() {
  group('énumérations', () {
    test('chaque catégorie a son nom côté back', () {
      for (final c in FavoriteCategory.values) {
        expect(FavoriteCategory.fromApi(c.apiName), c);
      }
      expect(FavoriteCategory.values.map((c) => c.apiName), [
        'TOY',
        'TREAT',
        'FOOD',
        'PLACE',
        'ACTIVITY',
        'FRIEND',
        'OTHER',
      ]);
    });

    test('valeur inconnue ou absente : repli sûr', () {
      expect(FavoriteCategory.fromApi(null), FavoriteCategory.other);
      expect(FavoriteSentiment.fromApi('MEH'), FavoriteSentiment.loves);
      expect(FavoriteSentiment.fromApi('DISLIKES'), FavoriteSentiment.dislikes);
    });
  });

  group('lecture du JSON', () {
    test('journal vide ou listes absentes', () {
      final j = FavoriteJournal.fromJson(const {});
      expect(j.isEmpty, isTrue);
      expect(j.current, isEmpty);
      expect(j.reigns, isEmpty);
      expect(j.dislikes, isEmpty);
    });

    test('entrée sans photos ni note', () {
      final e = FavoriteEntry.fromJson(const {
        'id': 1,
        'livingId': 2,
        'category': 'FOOD',
        'sentiment': 'DISLIKES',
        'title': 'Carrots',
        'notedOn': '2026-12-01',
      });
      expect(e.photos, isEmpty);
      expect(e.note, isNull);
      expect(e.notedOn, DateTime(2026, 12, 1));
    });

    test('date illisible : pas de plantage', () {
      final e = FavoriteEntry.fromJson(const {
        'id': 1,
        'livingId': 2,
        'title': 'X',
        'notedOn': 'nope',
      });
      expect(e.notedOn, DateTime.fromMillisecondsSinceEpoch(0));
    });

    test('période : jours et entrée absents -> 0', () {
      final r = FavoriteReign.fromJson(const {
        'category': 'TOY',
        'title': 'Duck',
        'since': '2026-11-25',
      });
      expect(r.days, 0);
      expect(r.entryId, 0);
      expect(r.isCurrent, isTrue);
      expect(r.photoUrl, isNull);
    });
  });

  group('helpers du journal', () {
    final journal = FavoriteJournal(
      entries: [
        entry(3, FavoriteCategory.toy),
        entry(2, FavoriteCategory.place),
        entry(1, FavoriteCategory.toy),
      ],
      current: [reign(FavoriteCategory.toy, 'Duck')],
      reigns: [
        reign(FavoriteCategory.toy, 'Duck'),
        reign(FavoriteCategory.place, 'Beach', until: DateTime(2026, 6, 1)),
        reign(FavoriteCategory.toy, 'Ball', until: DateTime(2026, 2, 1)),
      ],
      dislikes: [
        FavoriteDislike(
          category: FavoriteCategory.other,
          title: 'Vacuum',
          since: DateTime(2026, 3, 1),
          entryId: 9,
        ),
      ],
    );

    test('filtrer par catégorie garde l\'ordre', () {
      expect(journal.entriesOf(FavoriteCategory.toy).map((e) => e.id), [3, 1]);
      expect(journal.entriesOf(null), hasLength(3));
      expect(journal.reignsOf(FavoriteCategory.toy).map((r) => r.title), [
        'Duck',
        'Ball',
      ]);
    });

    test('préférée actuelle d\'une catégorie', () {
      expect(journal.currentOf(FavoriteCategory.toy)?.title, 'Duck');
      expect(journal.currentOf(FavoriteCategory.place), isNull);
    });

    test('détestés par catégorie', () {
      expect(journal.dislikesOf(null), hasLength(1));
      expect(journal.dislikesOf(FavoriteCategory.other), hasLength(1));
      expect(journal.dislikesOf(FavoriteCategory.food), isEmpty);
    });
  });

  group('durées', () {
    test('jours, mois, années', () {
      expect(formatDuration(-3), 'today');
      expect(formatDuration(30), '30 days');
      expect(formatDuration(31), '1 month');
      expect(formatDuration(45), '1 month');
      expect(formatDuration(334), '11 months');
      expect(formatDuration(730), '2 years');
      expect(formatDuration(913), '2.5 years');
    });
  });

  group('dépenses', () {
    test('mois précédent : absent si une seule barre', () {
      final stats = ExpenseStats(
        month: DateTime(2026, 12),
        monthTotal: 10,
        byCategory: const [],
        monthly: [(DateTime(2026, 12), 10)],
      );
      expect(stats.previousMonthTotal, isNull);
    });

    test('clé de mois : zéros devant', () {
      expect(monthKey(DateTime(2026, 1)), '2026-01');
      expect(parseMonthKey('2026-1'), isNull);
      expect(parseMonthKey(null), isNull);
    });

    test('montant : limites', () {
      expect(validateAmount('999999.99'), isNull);
      expect(validateAmount('-5'), 'Must be greater than 0');
      expect(validateAmount('0.01'), isNull);
    });
  });
}
