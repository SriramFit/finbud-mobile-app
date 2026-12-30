import '../cloud/cloud_models.dart';
import '../cloud/cloud_sync.dart';
import '../data/category_store.dart';
import '../utils/categories.dart';

/// Owns custom-category persistence and shared-household category sync.
/// AppState coordinates UI state; this service owns category domain logic.
class CategoryService {
  CategoryService(this._store);

  final CategoryStore _store;

  List<String> _expense = const [];
  List<String> _income = const [];
  List<String> _cardPayment = const [];

  List<String> get customExpenseCategories => _expense;
  List<String> get customIncomeCategories => _income;
  List<String> get customCardPaymentCategories => _cardPayment;

  void clear() {
    _expense = const [];
    _income = const [];
    _cardPayment = const [];
  }

  Future<void> load() async {
    _expense = await _store.loadExpense();
    _income = await _store.loadIncome();
    _cardPayment = await _store.loadCardPayment();
  }

  List<String> categoriesFor({
    required bool income,
    required bool cardPayment,
  }) {
    if (cardPayment) {
      return [
        ...CategoryInfo.cardPaymentCategories,
        ..._cardPayment.where(
          (c) => !CategoryInfo.cardPaymentCategories.any(
            (b) => b.toLowerCase() == c.toLowerCase(),
          ),
        ),
      ];
    }
    if (income) {
      return [
        ...CategoryInfo.incomeCategories,
        ..._income.where(
          (c) => !CategoryInfo.incomeCategories.any(
            (b) => b.toLowerCase() == c.toLowerCase(),
          ),
        ),
      ];
    }
    return [
      ...CategoryInfo.expenseCategories,
      ..._expense.where(
        (c) => !CategoryInfo.expenseCategories.any(
          (b) => b.toLowerCase() == c.toLowerCase(),
        ),
      ),
    ];
  }

  String _kind({required bool income, required bool cardPayment}) {
    if (cardPayment) return 'card_payment';
    if (income) return 'income';
    return 'expense';
  }

  /// Returns true if the category was added.
  Future<bool> add(
    String name, {
    required bool income,
    required bool cardPayment,
    CloudSync? cloud,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return false;
    final existing = categoriesFor(income: income, cardPayment: cardPayment);
    if (existing.any((c) => c.toLowerCase() == trimmed.toLowerCase())) {
      return false;
    }
    final kind = _kind(income: income, cardPayment: cardPayment);
    if (cardPayment) {
      _cardPayment = [..._cardPayment, trimmed];
      await _store.saveCardPayment(_cardPayment);
    } else if (income) {
      _income = [..._income, trimmed];
      await _store.saveIncome(_income);
    } else {
      _expense = [..._expense, trimmed];
      await _store.saveExpense(_expense);
    }
    final pending = await _store.loadPendingAdds(kind);
    if (!pending.any((p) => p.toLowerCase() == trimmed.toLowerCase())) {
      pending.add(trimmed);
      await _store.savePendingAdds(kind, pending);
    }
    try {
      await cloud?.pushCategory(HouseholdCategory(kind: kind, name: trimmed));
      final remaining = (await _store.loadPendingAdds(kind))
          .where((p) => p.toLowerCase() != trimmed.toLowerCase())
          .toList();
      await _store.savePendingAdds(kind, remaining);
    } catch (_) {
      // keep pending
    }
    return true;
  }

  Future<void> remove(
    String name, {
    required bool income,
    required bool cardPayment,
    CloudSync? cloud,
  }) async {
    final target = name.trim().toLowerCase();
    if (cardPayment) {
      _cardPayment = _cardPayment
          .where((c) => c.toLowerCase() != target)
          .toList();
      await _store.saveCardPayment(_cardPayment);
    } else if (income) {
      _income = _income.where((c) => c.toLowerCase() != target).toList();
      await _store.saveIncome(_income);
    } else {
      _expense = _expense.where((c) => c.toLowerCase() != target).toList();
      await _store.saveExpense(_expense);
    }
    await cloud?.deleteCategoryRemote(
      HouseholdCategory(
        kind: _kind(income: income, cardPayment: cardPayment),
        name: name.trim(),
      ),
    );
  }

  Future<void> syncFromCloud(CloudSync? cloud) async {
    if (cloud == null || !cloud.canSync) return;
    try {
      final remote = await cloud.downloadCategories();
      final wasSynced = await _store.isCategoriesSynced();
      if (remote.isEmpty) {
        final expenseToPush = wasSynced ? await _store.loadPendingAdds('expense') : _expense;
        final incomeToPush = wasSynced ? await _store.loadPendingAdds('income') : _income;
        final cardToPush = wasSynced ? await _store.loadPendingAdds('card_payment') : _cardPayment;
        if (wasSynced) {
          _expense = [...expenseToPush];
          _income = [...incomeToPush];
          _cardPayment = [...cardToPush];
          await _store.saveExpense(_expense);
          await _store.saveIncome(_income);
          await _store.saveCardPayment(_cardPayment);
        }
        for (final name in expenseToPush) {
          await cloud.pushCategory(HouseholdCategory(kind: 'expense', name: name));
        }
        for (final name in incomeToPush) {
          await cloud.pushCategory(HouseholdCategory(kind: 'income', name: name));
        }
        for (final name in cardToPush) {
          await cloud.pushCategory(HouseholdCategory(kind: 'card_payment', name: name));
        }
        await _store.savePendingAdds('expense', const []);
        await _store.savePendingAdds('income', const []);
        await _store.savePendingAdds('card_payment', const []);
        await _store.markCategoriesSynced();
        return;
      }
      final pendingAddExpense = (await _store.loadPendingAdds('expense')).toSet();
      final pendingAddIncome = (await _store.loadPendingAdds('income')).toSet();
      final pendingAddCard = (await _store.loadPendingAdds('card_payment')).toSet();
      _mergeRemote(
        remote,
        pendingAddExpense: pendingAddExpense,
        pendingAddIncome: pendingAddIncome,
        pendingAddCard: pendingAddCard,
      );
      await _store.saveExpense(_expense);
      await _store.saveIncome(_income);
      await _store.saveCardPayment(_cardPayment);
      await _pushMissingLocal(remote, cloud);
      await _store.savePendingAdds('expense', const []);
      await _store.savePendingAdds('income', const []);
      await _store.savePendingAdds('card_payment', const []);
      await _store.markCategoriesSynced();
    } catch (_) {
      // best-effort
    }
  }

  Future<void> _pushMissingLocal(
    List<HouseholdCategory> remote,
    CloudSync cloud,
  ) async {
    bool exists(String kind, String name) => remote.any(
      (r) => r.kind == kind && r.name.toLowerCase() == name.toLowerCase(),
    );
    for (final name in _expense) {
      if (!exists('expense', name)) {
        await cloud.pushCategory(
          HouseholdCategory(kind: 'expense', name: name),
        );
      }
    }
    for (final name in _income) {
      if (!exists('income', name)) {
        await cloud.pushCategory(HouseholdCategory(kind: 'income', name: name));
      }
    }
    for (final name in _cardPayment) {
      if (!exists('card_payment', name)) {
        await cloud.pushCategory(
          HouseholdCategory(kind: 'card_payment', name: name),
        );
      }
    }
  }

  void _mergeRemote(List<HouseholdCategory> remote, {Set<String> pendingAddExpense = const {}, Set<String> pendingAddIncome = const {}, Set<String> pendingAddCard = const {}}) {
    List<String> merge(List<String> local, String kind, Set<String> pendingAdds) {
      final remoteNames = remote.where((r) => r.kind == kind).map((c) => c.name).toList();
      final out = <String>[];
      // Keep remote names (authoritative), preserving remote order.
      for (final name in remoteNames) {
        if (!out.any((x) => x.toLowerCase() == name.toLowerCase())) out.add(name);
      }
      // Keep local-only items that are pending upload.
      for (final name in local) {
        if (pendingAdds.any((p) => p.toLowerCase() == name.toLowerCase()) &&
            !out.any((x) => x.toLowerCase() == name.toLowerCase())) {
          out.add(name);
        }
      }
      // Keep local-only items that exist locally but not in remote and not pending? no - treat remote as source of truth.
      return out;
    }

    _expense = merge(_expense, 'expense', pendingAddExpense);
    _income = merge(_income, 'income', pendingAddIncome);
    _cardPayment = merge(_cardPayment, 'card_payment', pendingAddCard);
  }
}
