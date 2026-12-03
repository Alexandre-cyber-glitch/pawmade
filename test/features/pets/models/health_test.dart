import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pawmade/core/theme/paw_colors.dart';
import 'package:pawmade/core/widgets/safe_network_image.dart';
import 'package:pawmade/features/pets/models/health_event.dart';
import 'package:pawmade/features/pets/widgets/health/health_event_sheet.dart';

void main() {
  group('JSON du back', () {
    test('carnet complet : rappels + historique', () {
      final s = HealthSummary.fromJson({
        'upcoming': [
          {
            'eventId': 4,
            'type': 'DEWORMING',
            'label': null,
            'dueOn': '2027-01-10',
          },
        ],
        'history': [
          {
            'id': 4,
            'type': 'DEWORMING',
            'label': null,
            'doneOn': '2026-10-10',
            'nextDueOn': '2027-01-10',
            'note': null,
          },
          {
            'id': 2,
            'type': 'VACCINE',
            'label': 'Rabies',
            'doneOn': '2026-03-01',
            'nextDueOn': null,
            'note': 'Dr Martin',
          },
        ],
      });

      expect(s.upcoming.single.type, HealthCareType.deworming);
      expect(s.upcoming.single.dueOn, DateTime(2027, 1, 10));
      expect(s.history, hasLength(2));
      expect(s.history.last.title, 'Vaccine · Rabies');
      expect(s.history.last.nextDueOn, isNull);
      expect(s.history.last.note, 'Dr Martin');
      expect(s.history.first.title, 'Deworming');
    });

    test('type inconnu -> Other, listes absentes -> vides', () {
      expect(HealthCareType.fromApi('SURGERY'), HealthCareType.other);
      final s = HealthSummary.fromJson({});
      expect(s.upcoming, isEmpty);
      expect(s.history, isEmpty);
    });

    test('requête : format attendu par le back', () {
      expect(
        SaveHealthEventRequest(
          type: HealthCareType.fleaTick,
          label: 'NexGard',
          doneOn: DateTime(2026, 12, 3),
          nextDueOn: DateTime(2027, 1, 3),
        ).toJson(),
        {
          'type': 'FLEA_TICK',
          'label': 'NexGard',
          'doneOn': '2026-12-03',
          'nextDueOn': '2027-01-03',
          'note': null,
        },
      );
    });
  });

  group('dates des rappels', () {
    test('addMonths reste sur une vraie date', () {
      expect(addMonths(DateTime(2026, 1, 15), 3), DateTime(2026, 4, 15));
      expect(addMonths(DateTime(2026, 1, 31), 1), DateTime(2026, 2, 28));
      expect(addMonths(DateTime(2028, 1, 31), 1), DateTime(2028, 2, 29));
      expect(addMonths(DateTime(2026, 11, 30), 3), DateTime(2027, 2, 28));
      expect(addMonths(DateTime(2026, 6, 10), 12), DateTime(2027, 6, 10));
    });

    test('rappel par défaut selon le type', () {
      final done = DateTime(2026, 12, 3);
      expect(
        defaultNextDue(HealthCareType.vaccine, done),
        DateTime(2027, 12, 3),
      );
      expect(
        defaultNextDue(HealthCareType.deworming, done),
        DateTime(2027, 3, 3),
      );
      expect(
        defaultNextDue(HealthCareType.fleaTick, done),
        DateTime(2027, 1, 3),
      );
      expect(defaultNextDue(HealthCareType.other, done), isNull);
    });

    final now = DateTime(2026, 12, 3, 23, 30);

    test('libellé selon les jours restants', () {
      String label(DateTime d) => dueLabel(d, now: now);
      expect(label(DateTime(2026, 11, 28)), 'Overdue by 5 days');
      expect(label(DateTime(2026, 12, 2)), 'Overdue by 1 day');
      expect(label(DateTime(2026, 12, 3)), 'Today');
      expect(label(DateTime(2026, 12, 4)), 'Tomorrow');
      expect(label(DateTime(2026, 12, 15)), 'In 12 days');
      expect(label(DateTime(2027, 3, 3)), 'In 3 months');
    });

    test('urgence : en retard / bientôt (14 j) / plus tard', () {
      expect(dueStatusOf(DateTime(2026, 12, 1), now: now), DueStatus.overdue);
      expect(dueStatusOf(DateTime(2026, 12, 3), now: now), DueStatus.soon);
      expect(dueStatusOf(DateTime(2026, 12, 17), now: now), DueStatus.soon);
      expect(dueStatusOf(DateTime(2026, 12, 18), now: now), DueStatus.later);
      expect(dueStatusColor(DueStatus.overdue), PawColors.error);
    });
  });

  group('taille de décodage des images (lag)', () {
    test('cercle 88 px : décodé petit, pas en 1600 px', () {
      // Cercle 88x88 sur un écran x3 : prévoit une image 2:1 -> 528 px.
      expect(SafeNetworkImage.decodeWidthFor(const Size(88, 88), 3), 528);
    });

    test('carte 350x175 : largeur de la carte', () {
      expect(SafeNetworkImage.decodeWidthFor(const Size(350, 175), 3), 1050);
    });

    test('zone très large : on suit la largeur', () {
      expect(SafeNetworkImage.decodeWidthFor(const Size(400, 100), 2), 800);
    });

    test('taille inconnue : décodage normal', () {
      expect(
        SafeNetworkImage.decodeWidthFor(const Size(double.infinity, 100), 3),
        isNull,
      );
      expect(SafeNetworkImage.decodeWidthFor(Size.zero, 3), isNull);
    });
  });
}
