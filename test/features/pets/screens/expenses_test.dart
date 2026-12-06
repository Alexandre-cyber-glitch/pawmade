import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pawmade/features/pets/models/expense.dart';
import 'package:pawmade/features/pets/models/living_labels.dart';
import 'package:pawmade/features/pets/models/living_summary.dart';
import 'package:pawmade/features/pets/screens/expenses_screen.dart';
import 'package:pawmade/features/pets/service/living_api.dart';
import 'package:pawmade/features/pets/widgets/expenses/expense_charts.dart';

DateTime thisMonth() {
  final n = DateTime.now();
  return DateTime(n.year, n.month);
}

DateTime day(int monthsAgo, int day) {
  final m = thisMonth();
  return DateTime(m.year, m.month - monthsAgo, day);
}

/// Faux back en mémoire, avec le même calcul de stats que Spring.
class FakeExpenseApi extends LivingApi {
  final expenses = <Expense>[];
  final saved = <(int?, SaveExpenseRequest)>[];
  final deleted = <int>[];
  var _next = 100;

  bool _match(Expense e, int? livingId, DateTime month) =>
      (livingId == null || e.livingId == livingId) &&
      e.spentOn.year == month.year &&
      e.spentOn.month == month.month;

  @override
  Future<List<Expense>> findExpenses({
    int? livingId,
    required DateTime month,
  }) async =>
      expenses.where((e) => _match(e, livingId, month)).toList()
        ..sort((a, b) => b.spentOn.compareTo(a.spentOn));

  @override
  Future<ExpenseStats> expenseStats({
    int? livingId,
    required DateTime month,
    int months = 12,
  }) async {
    double totalOf(DateTime m) => expenses
        .where((e) => _match(e, livingId, m))
        .fold(0, (s, e) => s + e.amount);
    final byCategory = <ExpenseCategory, double>{};
    for (final e in expenses.where((e) => _match(e, livingId, month))) {
      byCategory[e.category] = (byCategory[e.category] ?? 0) + e.amount;
    }
    final categories = byCategory.entries.map((e) => (e.key, e.value)).toList()
      ..sort((a, b) => b.$2.compareTo(a.$2));
    return ExpenseStats(
      month: month,
      monthTotal: totalOf(month),
      byCategory: categories,
      monthly: [
        for (var i = months - 1; i >= 0; i--)
          (
            DateTime(month.year, month.month - i),
            totalOf(DateTime(month.year, month.month - i)),
          ),
      ],
    );
  }

  @override
  Future<Expense> saveExpense(SaveExpenseRequest request, {int? id}) async {
    saved.add((id, request));
    final expense = Expense(
      id: id ?? _next++,
      livingId: request.livingId,
      livingName: request.livingId == 1 ? 'Rex' : 'Albert',
      amount: request.amount,
      category: request.category,
      label: request.label,
      spentOn: request.spentOn,
    );
    expenses
      ..removeWhere((e) => e.id == expense.id)
      ..add(expense);
    return expense;
  }

  @override
  Future<void> deleteExpense(int id) async {
    deleted.add(id);
    expenses.removeWhere((e) => e.id == id);
  }
}

Expense exp(
  int id,
  double amount,
  ExpenseCategory category,
  DateTime spentOn, {
  int livingId = 1,
  String? label,
}) => Expense(
  id: id,
  livingId: livingId,
  livingName: livingId == 1 ? 'Rex' : 'Albert',
  amount: amount,
  category: category,
  spentOn: spentOn,
  label: label,
);

const livings = [
  LivingSummary(id: 1, name: 'Rex', type: 'DOG'),
  LivingSummary(id: 2, name: 'Albert', type: 'PLANT'),
];

Future<List<int>> pumpExpenses(
  WidgetTester tester,
  FakeExpenseApi api, {
  int? livingId = 1,
}) async {
  tester.view.physicalSize = const Size(1080, 5400); // tout visible
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final changes = <int>[];
  await tester.pumpWidget(
    MaterialApp(
      home: ExpensesScreen(
        api: api,
        livings: livings,
        initialLivingId: livingId,
        onChanged: () => changes.add(1),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return changes;
}

String total(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const ValueKey('expense_total'))).data!;

void main() {
  group('modèles et formats', () {
    test('formatEuro', () {
      expect(formatEuro(42.9), '42.90 €');
      expect(formatEuro(0), '0.00 €');
      expect(formatEuro(1234.5), '1 234.50 €');
      expect(formatEuro(1234567), '1 234 567.00 €');
      expect(formatEuroShort(42.6), '43 €');
    });

    test('mois : clé du back et libellé', () {
      expect(monthKey(DateTime(2026, 3, 15)), '2026-03');
      expect(parseMonthKey('2026-03'), DateTime(2026, 3));
      expect(parseMonthKey('nope'), isNull);
      expect(formatMonthYear(DateTime(2026, 12)), 'December 2026');
    });

    test('JSON du back', () {
      final e = Expense.fromJson({
        'id': 1,
        'livingId': 2,
        'livingName': 'Albert',
        'amount': 12.5,
        'category': 'ACCESSORIES',
        'label': null,
        'spentOn': '2026-12-04',
      });
      expect(e.title, 'Accessories'); // pas de libellé : catégorie
      expect(e.amount, 12.5);

      final stats = ExpenseStats.fromJson({
        'month': '2026-12',
        'monthTotal': 115,
        'byCategory': [
          {'category': 'VET', 'total': 65},
          {'category': 'FOOD', 'total': 50},
        ],
        'monthly': [
          {'month': '2026-11', 'total': 80},
          {'month': '2026-12', 'total': 115},
        ],
      });
      expect(stats.month, DateTime(2026, 12));
      expect(stats.byCategory.first, (ExpenseCategory.vet, 65.0));
      expect(stats.previousMonthTotal, 80);
    });

    test('requête', () {
      expect(
        SaveExpenseRequest(
          livingId: 1,
          amount: 42.9,
          category: ExpenseCategory.food,
          spentOn: DateTime(2026, 12, 4),
        ).toJson(),
        {
          'livingId': 1,
          'amount': 42.9,
          'category': 'FOOD',
          'label': null,
          'spentOn': '2026-12-04',
        },
      );
    });

    test('validation du montant (mêmes règles que le back)', () {
      expect(validateAmount(''), 'Amount is required');
      expect(validateAmount('abc'), 'Invalid amount');
      expect(validateAmount('0'), 'Must be greater than 0');
      expect(validateAmount('1000000'), 'Too large');
      expect(validateAmount('1.234'), 'Max 2 decimals');
      expect(validateAmount('42,90'), isNull);
    });

    test('barre sous le doigt', () {
      expect(MonthlyBarChart.barIndexAt(0, 120, 12), 0);
      expect(MonthlyBarChart.barIndexAt(55, 120, 12), 5);
      expect(MonthlyBarChart.barIndexAt(500, 120, 12), 11);
      expect(MonthlyBarChart.barIndexAt(10, 120, 0), -1);
    });
  });

  group('écran Expenses', () {
    testWidgets('total, anneau par catégorie et liste du mois', (tester) async {
      final api = FakeExpenseApi()
        ..expenses.addAll([
          exp(1, 39.9, ExpenseCategory.food, day(0, 2), label: 'Kibble'),
          exp(2, 65, ExpenseCategory.vet, day(0, 3)),
          exp(3, 20, ExpenseCategory.food, day(1, 10)), // mois dernier
          exp(4, 9, ExpenseCategory.toys, day(0, 3), livingId: 2), // Albert
        ]);
      await pumpExpenses(tester, api);

      expect(find.text(formatMonthYear(thisMonth())), findsOneWidget);
      expect(total(tester), '104.90 €');
      expect(find.text('2 expenses'), findsOneWidget);
      expect(find.text('Kibble'), findsOneWidget);
      expect(find.text('Vet'), findsWidgets); // titre + légende
      expect(find.text('62 %'), findsOneWidget); // 65 / 104.9
      expect(find.byType(CategoryDonut), findsOneWidget);
      expect(find.byType(MonthlyBarChart), findsOneWidget);
    });

    testWidgets('"All pets" : somme de tous, nom de l\'animal visible', (
      tester,
    ) async {
      final api = FakeExpenseApi()
        ..expenses.addAll([
          exp(1, 10, ExpenseCategory.food, day(0, 2)),
          exp(2, 5, ExpenseCategory.toys, day(0, 3), livingId: 2),
        ]);
      await pumpExpenses(tester, api);
      expect(total(tester), '10.00 €');

      await tester.tap(find.byKey(const ValueKey('expense_filter_all')));
      await tester.pumpAndSettle();

      expect(total(tester), '15.00 €');
      expect(find.textContaining('Albert'), findsWidgets);
    });

    testWidgets('mois précédent / suivant, pas de futur', (tester) async {
      final api = FakeExpenseApi()
        ..expenses.add(exp(3, 20, ExpenseCategory.food, day(1, 10)));
      await pumpExpenses(tester, api);

      final next = find.widgetWithIcon(IconButton, Icons.chevron_right);
      expect(tester.widget<IconButton>(next).onPressed, isNull);

      await tester.tap(find.byTooltip('Previous month'));
      await tester.pumpAndSettle();
      expect(find.text(formatMonthYear(day(1, 1))), findsOneWidget);
      expect(total(tester), '20.00 €');

      await tester.tap(next);
      await tester.pumpAndSettle();
      expect(find.text(formatMonthYear(thisMonth())), findsOneWidget);
    });

    testWidgets('taper une barre affiche ce mois', (tester) async {
      final api = FakeExpenseApi()
        ..expenses.add(exp(3, 20, ExpenseCategory.food, day(1, 10)));
      await pumpExpenses(tester, api);

      // 12 barres : l'avant-dernière est le mois précédent.
      final bars = tester.getRect(find.byKey(const ValueKey('monthly_bars')));
      final slot = bars.width / 12;
      await tester.tapAt(Offset(bars.left + slot * 10.5, bars.center.dy));
      await tester.pumpAndSettle();

      expect(find.text(formatMonthYear(day(1, 1))), findsOneWidget);
    });

    testWidgets('ajouter : validation, enregistrement, total à jour', (
      tester,
    ) async {
      final api = FakeExpenseApi();
      final changes = await pumpExpenses(tester, api);
      expect(total(tester), '0.00 €');

      await tester.tap(find.text('Add expense'));
      await tester.pumpAndSettle();
      expect(find.text('New expense'), findsOneWidget);

      await tester.tap(find.text('Save expense'));
      await tester.pumpAndSettle();
      expect(find.text('Amount is required'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Amount'),
        '42,90',
      );
      await tester.tap(find.text('Vet'));
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Label (optional)'),
        ' Rabies vaccine ',
      );
      await tester.tap(find.text('Save expense'));
      await tester.pumpAndSettle();

      final (id, req) = api.saved.single;
      expect(id, isNull); // création
      expect(req.livingId, 1);
      expect(req.amount, 42.9);
      expect(req.category, ExpenseCategory.vet);
      expect(req.label, 'Rabies vaccine');
      expect(total(tester), '42.90 €');
      expect(find.text('42.90 € added'), findsOneWidget);
      expect(changes, [1]);
    });

    testWidgets('modifier : bloc prérempli, envoi en PUT', (tester) async {
      final api = FakeExpenseApi()
        ..expenses.add(
          exp(7, 30, ExpenseCategory.grooming, day(0, 1), label: 'Bath'),
        );
      await pumpExpenses(tester, api);

      await tester.tap(find.byKey(const ValueKey('expense_7')));
      await tester.pumpAndSettle();
      expect(find.text('Edit expense'), findsOneWidget);
      expect(find.text('30.00'), findsOneWidget);
      expect(find.text('Bath'), findsWidgets);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Amount'),
        '35',
      );
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();

      final (id, req) = api.saved.single;
      expect(id, 7);
      expect(req.amount, 35);
      expect(req.category, ExpenseCategory.grooming);
      expect(total(tester), '35.00 €');
    });

    testWidgets('supprimer : glisser + confirmer', (tester) async {
      final api = FakeExpenseApi()
        ..expenses.add(exp(7, 30, ExpenseCategory.toys, day(0, 1)));
      final changes = await pumpExpenses(tester, api);

      await tester.drag(
        find.byKey(const ValueKey('expense_7')),
        const Offset(-500, 0),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(api.deleted, [7]);
      expect(total(tester), '0.00 €');
      expect(changes, [1]);
    });

    testWidgets('dépense datée d\'un autre mois : l\'écran va sur ce mois', (
      tester,
    ) async {
      final api = FakeExpenseApi()
        ..expenses.add(exp(7, 30, ExpenseCategory.toys, day(1, 5)));
      await pumpExpenses(tester, api);

      await tester.tap(find.byTooltip('Previous month'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('expense_7')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();

      expect(find.text(formatMonthYear(day(1, 1))), findsOneWidget);
    });
  });
}
