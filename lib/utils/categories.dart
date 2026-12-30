import 'package:flutter/material.dart';

/// Category catalogue shared by the entry editor, the ledger rows and reports.
class CategoryInfo {
  const CategoryInfo(this.name, this.icon, this.color);

  final String name;
  final IconData icon;
  final Color color;

  static const none = 'Uncategorised';

  static const List<CategoryInfo> all = [
    CategoryInfo(
      'Groceries',
      Icons.shopping_basket_outlined,
      Color(0xFF2E9E6B),
    ),
    CategoryInfo('Rent', Icons.house_outlined, Color(0xFF5A67D8)),
    CategoryInfo('Utilities', Icons.bolt_outlined, Color(0xFFE0A21A)),
    CategoryInfo('Bills', Icons.receipt_outlined, Color(0xFF0E8C8C)),
    CategoryInfo('Transport', Icons.directions_car_outlined, Color(0xFF2F86D8)),
    CategoryInfo('Dining', Icons.restaurant_outlined, Color(0xFFD97845)),
    CategoryInfo('Shopping', Icons.shopping_bag_outlined, Color(0xFFB05A9E)),
    CategoryInfo('Health', Icons.favorite_border, Color(0xFFD14B4B)),
    CategoryInfo('Personal Care', Icons.spa_outlined, Color(0xFFE07BB3)),
    CategoryInfo('Kids', Icons.child_care_outlined, Color(0xFF4FA3A5)),
    CategoryInfo(
      'Subscriptions',
      Icons.subscriptions_outlined,
      Color(0xFF7C5CE0),
    ),
    CategoryInfo('Insurance', Icons.shield_outlined, Color(0xFF3D8567)),
    CategoryInfo('Entertainment', Icons.movie_outlined, Color(0xFFB05A9E)),
    CategoryInfo('Vacation', Icons.beach_access_outlined, Color(0xFF2F86D8)),
    CategoryInfo('Gift', Icons.card_giftcard_outlined, Color(0xFFD1497E)),
    CategoryInfo('Fees', Icons.receipt_long_outlined, Color(0xFF8A8F98)),
    CategoryInfo('Card payment', Icons.credit_card_rounded, Color(0xFF2F86D8)),
    CategoryInfo('Interest', Icons.percent_rounded, Color(0xFF8A6D3B)),
    CategoryInfo(
      'Salary',
      Icons.account_balance_wallet_outlined,
      Color(0xFF12855C),
    ),
    CategoryInfo('Other', Icons.category_outlined, Color(0xFF8A8F98)),
    CategoryInfo('Splitwise', Icons.group_outlined, Color(0xFF1E88E5)),
  ];

  static CategoryInfo? byName(String? name) {
    if (name == null) return null;
    for (final category in all) {
      if (category.name == name) return category;
    }
    return null;
  }

  static IconData iconFor(String? name) =>
      byName(name)?.icon ?? Icons.label_outline;

  static Color colorFor(String? name) =>
      byName(name)?.color ?? const Color(0xFF8A8F98);

  static const expenseCategories = [
    'Groceries',
    'Rent',
    'Utilities',
    'Bills',
    'Transport',
    'Dining',
    'Shopping',
    'Health',
    'Personal Care',
    'Kids',
    'Subscriptions',
    'Insurance',
    'Entertainment',
    'Vacation',
    'Gift',
    'Fees',
    'Splitwise',
    'Other',
  ];

  static const incomeCategories = [
    'Salary',
    'Business',
    'Gift',
    'Refund',
    'Other',
  ];

  /// Card payments move money rather than spend it, so they get their own
  /// short list. "Card payment" is the default for a normal bill payment.
  static const cardPaymentCategories = [
    'Card payment',
    'Interest',
    'Fees',
    'Other',
  ];
}
