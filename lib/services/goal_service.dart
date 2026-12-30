import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/savings_goal.dart';

class SavingsGoalStore {
  static const _key = 'savings_goals_v1';

  Future<List<SavingsGoal>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null || raw.isEmpty) return const [];
    final decoded = jsonDecode(raw);
    if (decoded is! List) return const [];
    return [
      for (final item in decoded)
        if (item is Map) SavingsGoal.fromMap(item.cast<String, Object?>())
    ];
  }

  Future<void> saveAll(List<SavingsGoal> goals) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode([for (final g in goals) g.toMap()]));
  }
}

class GoalService {
  GoalService({SavingsGoalStore? store}) : _store = store ?? SavingsGoalStore();
  final SavingsGoalStore _store;

  Future<List<SavingsGoal>> load() async {
    final goals = await _store.load();
    goals.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return goals;
  }

  Future<void> save(SavingsGoal goal) async {
    final goals = await load();
    final idx = goals.indexWhere((g) => g.id == goal.id);
    final next = [...goals];
    if (idx >= 0) next[idx] = goal; else next.add(goal);
    await _store.saveAll(next);
  }

  Future<void> delete(String id) async {
    final goals = await load();
    await _store.saveAll(goals.where((g) => g.id != id).toList());
  }
}
