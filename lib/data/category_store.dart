import 'package:shared_preferences/shared_preferences.dart';

class CategoryStore {
  CategoryStore({String prefix = ''}) : _prefix = prefix;
  final String _prefix;
  String get _expenseKey => '${_prefix}custom_expense_categories';
  String get _incomeKey => '${_prefix}custom_income_categories';
  String get _cardPaymentKey => '${_prefix}custom_card_payment_categories';

  Future<List<String>> loadExpense() => _load(_expenseKey);
  Future<List<String>> loadIncome() => _load(_incomeKey);
  Future<List<String>> loadCardPayment() => _load(_cardPaymentKey);

  Future<void> saveExpense(List<String> values) => _save(_expenseKey, values);
  Future<void> saveIncome(List<String> values) => _save(_incomeKey, values);
  Future<void> saveCardPayment(List<String> values) =>
      _save(_cardPaymentKey, values);

  Future<void> removeExpense(String name) => _remove(_expenseKey, name);
  Future<void> removeIncome(String name) => _remove(_incomeKey, name);
  Future<void> removeCardPayment(String name) => _remove(_cardPaymentKey, name);

  /// Custom-category changes that still need to reach the shared household.
  /// [kind] is one of `expense`, `income`, `card_payment`. Kept on-device so
  /// adds/removes made offline (or before the household table existed) are
  /// pushed on the next successful sync instead of being lost.
  Future<List<String>> loadPendingAdds(String kind) =>
      _load('${_prefix}pending_category_adds_$kind');
  Future<void> savePendingAdds(String kind, List<String> values) =>
      _save('${_prefix}pending_category_adds_$kind', values);
  Future<List<String>> loadPendingRemoves(String kind) =>
      _load('${_prefix}pending_category_removes_$kind');
  Future<void> savePendingRemoves(String kind, List<String> values) =>
      _save('${_prefix}pending_category_removes_$kind', values);

  Future<bool> isCategoriesSynced() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool('${_prefix}categories_synced_v1') ?? false;
  }

  Future<void> markCategoriesSynced() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('${_prefix}categories_synced_v1', true);
  }

  Future<void> _remove(String key, String name) async {
    final values = await _load(key);
    final target = name.trim().toLowerCase();
    values.removeWhere((v) => v.toLowerCase() == target);
    await _save(key, values);
  }

  Future<List<String>> _load(String key) async {
    final prefs = await SharedPreferences.getInstance();
    final values = prefs.getStringList(key) ?? const <String>[];
    return List<String>.from(values);
  }

  Future<void> _save(String key, List<String> values) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(key, values);
  }

  Future<void> clearAll() async {
    final prefs = await SharedPreferences.getInstance();
    for (final key in [
      _expenseKey,
      _incomeKey,
      _cardPaymentKey,
      'pending_category_adds_expense',
      'pending_category_adds_income',
      'pending_category_adds_card_payment',
      'pending_category_removes_expense',
      'pending_category_removes_income',
      'pending_category_removes_card_payment',
    ]) {
      await prefs.remove(key);
    }
  }
}
