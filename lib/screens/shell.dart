import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/notification_service.dart';
import '../state/ledger_scope.dart';
import '../theme/app_theme.dart';
import 'card_screen.dart';
import 'ledger_screen.dart';
import 'settings_screen.dart';
import 'statement_screen.dart';
import 'summary_screen.dart';
import 'category_detail_screen.dart';
import 'entry_editor_sheet.dart';
import '../models/ledger_entry.dart';

class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with WidgetsBindingObserver {
  int _index = 0;

  /// Tabs build on first visit, then stay mounted (IndexedStack retains
  /// their State and scroll positions) — startup no longer builds all five.
  final Set<int> _builtTabs = {0};

  static const _pages = [
    LedgerScreen(),
    CardScreen(),
    SummaryScreen(),
    StatementScreen(),
    SettingsScreen(),
  ];

  void _selectTab(int index) {
    setState(() {
      _index = index;
      _builtTabs.add(index);
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    NotificationService.instance.pendingPayload.addListener(_handleNotificationPayload);
    // Auto-create household if signed in but no household.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _ensureHousehold();
      _handleNotificationPayload();
      _scheduleWeeklyDigest();
      _handleWidgetAction();
    });
  }

  Future<void> _scheduleWeeklyDigest() async {
    try {
      final ledger = LedgerScope.read(context);
      await NotificationService.instance.scheduleWeeklyDigest(body: ledger.weeklyDigestBody());
    } catch (_) {}
  }

  Future<void> _handleWidgetAction() async {
    try {
      const channel = MethodChannel('finbud/widget');
      final action = await channel.invokeMethod<String>('getPendingAction');
      if (!mounted || action != 'add_expense') return;
      _selectTab(0);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final state = LedgerScope.read(context);
        final member = state.members.isNotEmpty ? state.members.first : null;
        showEntryEditor(context, member: member, type: EntryType.expense, account: LedgerAccount.bank);
      });
    } catch (_) {}
  }

  void _handleNotificationPayload() {
    final payload = NotificationService.instance.pendingPayload.value;
    if (payload == null || payload.isEmpty || !mounted) return;
    NotificationService.instance.pendingPayload.value = null;
    if (payload.startsWith('budget:')) {
      final category = payload.substring('budget:'.length);
      _selectTab(2);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => CategoryDetailScreen(categoryName: category),
          ),
        );
      });
      return;
    }
    if (payload.startsWith('bill:')) {
      final parts = payload.split(':');
      final memberId = parts.length > 1 ? parts[1] : null;
      final amountCents = parts.length > 2 ? int.tryParse(parts[2]) ?? 0 : 0;
      final billType = parts.length > 3 ? parts[3] : 'creditCard';
      _selectTab(0);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final state = LedgerScope.read(context);
        final member = memberId == null ? state.members.firstOrNull : (state.memberById(memberId) ?? state.members.firstOrNull);
        if (member == null) return;
        final seed = LedgerEntry(
          id: 'seed',
          memberId: member.id,
          date: DateTime.now(),
          category: billType == 'creditCard' ? 'Bills' : 'Mobile',
          particulars: billType == 'creditCard' ? 'Credit card bill payment' : 'Mobile bill payment',
          amountCents: amountCents,
          type: EntryType.expense,
          account: LedgerAccount.bank,
          createdAt: DateTime.now(),
        );
        showEntryEditor(
          context,
          member: member,
          type: seed.type,
          account: seed.account,
          amountCents: seed.amountCents,
          particulars: seed.particulars,
        );
      });
      return;
    }
    if (payload == 'weekly') {
      _selectTab(2);
      return;
    }
  }

  Future<void> _ensureHousehold() async {
    final ledger = LedgerScope.read(context);
    final cloud = ledger.cloud;
    if (cloud == null || !cloud.isSignedIn || cloud.household != null) return;
    try {
      await cloud.createHousehold('My Household');
      await ledger.uploadLedgerToCloud();
      await ledger.refreshFromCloud();
    } catch (_) {}
  }

  @override
  void dispose() {
    NotificationService.instance.pendingPayload.removeListener(_handleNotificationPayload);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    final ledger = LedgerScope.read(context);
    unawaited(ledger.materializeDueRecurring());
    unawaited(_scheduleWeeklyDigest());
    unawaited(_handleWidgetAction());
    if (ledger.cloud?.canSync == true) {
      unawaited(ledger.refreshFromCloud());
    }
  }

  @override
  Widget build(BuildContext context) {
    final ledger = LedgerScope.read(context);
    final inviteCount = ledger.cloud?.invites.length ?? 0;
    final destinations = <NavigationDestination>[
      const NavigationDestination(
        icon: Icon(Icons.receipt_long_outlined),
        selectedIcon: Icon(Icons.receipt_long_rounded),
        label: 'Ledger',
      ),
      const NavigationDestination(
        icon: Icon(Icons.credit_card_outlined),
        selectedIcon: Icon(Icons.credit_card_rounded),
        label: 'Cards',
      ),
      const NavigationDestination(
        icon: Icon(Icons.donut_small_outlined),
        selectedIcon: Icon(Icons.donut_small_rounded),
        label: 'Summary',
      ),
      const NavigationDestination(
        icon: Icon(Icons.account_balance_outlined),
        selectedIcon: Icon(Icons.account_balance_rounded),
        label: 'Statement',
      ),
      NavigationDestination(
        icon: Badge(
          isLabelVisible: inviteCount > 0,
          label: Text('$inviteCount'),
          child: const Icon(Icons.tune_outlined),
        ),
        selectedIcon: Badge(
          isLabelVisible: inviteCount > 0,
          label: Text('$inviteCount'),
          child: const Icon(Icons.tune_rounded),
        ),
        label: 'Settings',
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth > 840;
        final stack = IndexedStack(
          index: _index,
          children: [
            for (var i = 0; i < _pages.length; i++)
              _builtTabs.contains(i) ? _pages[i] : const SizedBox.shrink(),
          ],
        );
        // On tablet/desktop widths, a navigation rail replaces the bottom
        // bar and the content keeps a readable measure instead of
        // stretching full-bleed.
        final body = wide
            ? Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: stack,
                ),
              )
            : stack;
        if (!wide) {
          return Scaffold(
            body: body,
            bottomNavigationBar: DecoratedBox(
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: context.palette.line)),
              ),
              child: SafeArea(
                top: false,
                child: NavigationBar(
                  selectedIndex: _index,
                  onDestinationSelected: _selectTab,
                  destinations: destinations,
                ),
              ),
            ),
          );
        }
        return Scaffold(
          body: Row(
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(
                    right: BorderSide(color: context.palette.line),
                  ),
                ),
                child: NavigationRail(
                  selectedIndex: _index,
                  onDestinationSelected: _selectTab,
                  labelType: NavigationRailLabelType.all,
                  destinations: [
                    for (final d in destinations)
                      NavigationRailDestination(
                        icon: d.icon,
                        selectedIcon: d.selectedIcon,
                        label: Text(d.label),
                      ),
                  ],
                ),
              ),
              Expanded(child: body),
            ],
          ),
        );
      },
    );
  }
}
