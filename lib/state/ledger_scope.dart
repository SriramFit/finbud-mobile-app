import 'package:flutter/widgets.dart';

import 'app_state.dart';

/// Makes [AppState] available to the widget tree and rebuilds dependants
/// whenever the ledger changes.
class LedgerScope extends InheritedNotifier<AppState> {
  const LedgerScope({super.key, required AppState state, required super.child})
    : super(notifier: state);

  static AppState of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<LedgerScope>();
    assert(scope != null, 'LedgerScope was not found above this widget.');
    return scope!.notifier!;
  }

  /// Reads the state without registering a dependency. Safe to call during
  /// `initState`, unlike [of].
  static AppState read(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<LedgerScope>();
    assert(scope != null, 'LedgerScope was not found above this widget.');
    return scope!.notifier!;
  }
}
