import 'package:flutter/material.dart';

import 'living_labels.dart';
import 'update_living_request.dart' show formatApiDate;

/// Catégorie de dépense (`ExpenseCategory` côté back), avec sa couleur
/// pour les graphiques.
enum ExpenseCategory {
  food('FOOD', 'Food', Icons.restaurant_outlined, Color(0xFFB58A62)),
  vet('VET', 'Vet', Icons.local_hospital_outlined, Color(0xFFE07A9B)),
  medication(
    'MEDICATION',
    'Medication',
    Icons.medication_outlined,
    Color(0xFF5E9E6E),
  ),
  grooming('GROOMING', 'Grooming', Icons.content_cut, Color(0xFF8E7CC3)),
  toys('TOYS', 'Toys', Icons.toys_outlined, Color(0xFFF2B33D)),
  accessories(
    'ACCESSORIES',
    'Accessories',
    Icons.shopping_bag_outlined,
    Color(0xFF4A8FE2),
  ),
  insurance('INSURANCE', 'Insurance', Icons.shield_outlined, Color(0xFF3FA7A0)),
  other('OTHER', 'Other', Icons.category_outlined, Color(0xFF8A817C));

  final String apiName;
  final String label;
  final IconData icon;
  final Color color;

  const ExpenseCategory(this.apiName, this.label, this.icon, this.color);

  static ExpenseCategory fromApi(String? value) =>
      values.firstWhere((c) => c.apiName == value, orElse: () => other);
}

/// Une dépense (`ExpenseResponse` côté back).
class Expense {
  final int id;
  final int livingId;
  final String livingName;
  final double amount;
  final ExpenseCategory category;
  final String? label;
  final DateTime spentOn;

  const Expense({
    required this.id,
    required this.livingId,
    required this.livingName,
    required this.amount,
    required this.category,
    required this.spentOn,
    this.label,
  });

  /// Libellé saisi, sinon le nom de la catégorie.
  String get title => label ?? category.label;

  factory Expense.fromJson(Map<String, dynamic> json) => Expense(
    id: (json['id'] as num).toInt(),
    livingId: (json['livingId'] as num).toInt(),
    livingName: readString(json, 'livingName') ?? '',
    amount: (json['amount'] as num).toDouble(),
    category: ExpenseCategory.fromApi(readString(json, 'category')),
    label: readString(json, 'label'),
    spentOn:
        DateTime.tryParse(readString(json, 'spentOn') ?? '') ??
        DateTime.fromMillisecondsSinceEpoch(0),
  );
}

/// Chiffres des graphiques (`ExpenseStatsResponse` côté back).
class ExpenseStats {
  /// 1er jour du mois affiché.
  final DateTime month;
  final double monthTotal;

  /// Les plus grosses catégories d'abord.
  final List<(ExpenseCategory, double)> byCategory;

  /// Total de chaque mois, du plus ancien au mois affiché.
  final List<(DateTime, double)> monthly;

  const ExpenseStats({
    required this.month,
    required this.monthTotal,
    required this.byCategory,
    required this.monthly,
  });

  /// Total du mois précédent (null s'il n'est pas dans le graphique).
  double? get previousMonthTotal =>
      monthly.length < 2 ? null : monthly[monthly.length - 2].$2;

  factory ExpenseStats.fromJson(Map<String, dynamic> json) => ExpenseStats(
    month: parseMonthKey(readString(json, 'month')) ?? DateTime(1970),
    monthTotal: (json['monthTotal'] as num?)?.toDouble() ?? 0,
    byCategory: [
      for (final c in (json['byCategory'] as List? ?? const []))
        (
          ExpenseCategory.fromApi(
            readString(c as Map<String, dynamic>, 'category'),
          ),
          (c['total'] as num).toDouble(),
        ),
    ],
    monthly: [
      for (final m in (json['monthly'] as List? ?? const []))
        if (parseMonthKey(readString(m as Map<String, dynamic>, 'month'))
            case final month?)
          (month, (m['total'] as num).toDouble()),
    ],
  );
}

/// Corps du POST / PUT d'une dépense.
class SaveExpenseRequest {
  final int livingId;
  final double amount;
  final ExpenseCategory category;
  final String? label;
  final DateTime spentOn;

  const SaveExpenseRequest({
    required this.livingId,
    required this.amount,
    required this.category,
    required this.spentOn,
    this.label,
  });

  Map<String, dynamic> toJson() => {
    'livingId': livingId,
    'amount': amount,
    'category': category.apiName,
    'label': label,
    'spentOn': formatApiDate(spentOn),
  };
}

/// DateTime(2026, 12, 5) -> "2026-12" (paramètre `month` du back).
String monthKey(DateTime month) =>
    '${month.year.toString().padLeft(4, '0')}-${month.month.toString().padLeft(2, '0')}';

/// "2026-12" -> DateTime(2026, 12). Null si invalide.
DateTime? parseMonthKey(String? key) {
  final match = RegExp(r'^(\d{4})-(\d{2})$').firstMatch(key ?? '');
  if (match == null) return null;
  return DateTime(int.parse(match.group(1)!), int.parse(match.group(2)!));
}

/// Montant obligatoire, > 0, moins d'un million, 2 décimales max
/// (mêmes règles que le back : @Positive @Digits(6, 2)).
String? validateAmount(String? value) {
  final v = value?.trim().replaceAll(',', '.') ?? '';
  if (v.isEmpty) return 'Amount is required';
  final amount = double.tryParse(v);
  if (amount == null) return 'Invalid amount';
  if (amount <= 0) return 'Must be greater than 0';
  if (amount >= 1000000) return 'Too large';
  final decimals = v.contains('.') ? v.split('.').last.length : 0;
  if (decimals > 2) return 'Max 2 decimals';
  return null;
}
