import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../cloud/cloud_sync.dart';
import '../services/app_lock_service.dart';
import '../services/export_service.dart';
import '../services/notification_service.dart';
import '../models/member.dart';
import '../state/app_state.dart';
import '../state/ledger_scope.dart';
import '../theme/app_theme.dart';
import '../models/bill_reminder.dart';
import '../models/budget.dart';
import '../models/ledger_entry.dart';
import '../models/recurring_rule.dart';
import '../models/savings_goal.dart';
import '../utils/dates.dart';
import '../utils/money.dart';
import '../widgets/common.dart';
import 'bill_reminder_sheet.dart';
import 'member_editor_sheet.dart';
import 'privacy_policy_screen.dart';
import 'shared_household_section.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = LedgerScope.of(context);
    final cloud = state.cloud;

    return Scaffold(
      backgroundColor: context.palette.background,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          color: context.palette.primary,
          onRefresh: () async {
            await cloud?.refresh();
            await state.refreshFromCloud();
            if (context.mounted) {
              final err = cloud?.error ?? state.error;
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err != null ? 'Sync error: $err' : 'Synced.')));
            }
          },
          child: ListView(
            padding: const EdgeInsets.only(bottom: 110),
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              ScreenHeader(
                title: 'Settings',
                subtitle: 'Profile, people and your data',
                actions: [
                  if (cloud != null && cloud.isSignedIn)
                    IconButton(
                      tooltip: 'Sync now',
                      onPressed: () async { await cloud.refresh(); await state.refreshFromCloud(); if (!context.mounted) return; ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(cloud.error ?? 'Synced.'))); },
                      icon: const Icon(Icons.sync_rounded, size: 21),
                      color: context.palette.primary,
                    ),
                ],
              ),
              const SectionHeader(title: 'Profile'),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Builder(
                  builder: (context) {
                    final photoPath = state.profilePhotoPath;
                    final hasPhoto = photoPath != null &&
                        photoPath.isNotEmpty &&
                        File(photoPath).existsSync();
                    final displayName = state.profileName;
                    final phone = state.profilePhone;
                    final email = cloud?.email;
                    final primaryTitle = displayName ?? email ?? 'Local account';
                    return SurfaceCard(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          InkWell(
                            onTap: () => _showEditProfileSheet(context, state),
                            customBorder: const CircleBorder(),
                            child: CircleAvatar(
                              radius: 26,
                              backgroundColor: context.palette.primarySoft,
                              backgroundImage:
                                  hasPhoto ? FileImage(File(photoPath)) : null,
                              child: hasPhoto
                                  ? null
                                  : Icon(
                                      Icons.person_rounded,
                                      color: context.palette.primary,
                                    ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  primaryTitle,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                                if (displayName != null && email != null) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    email,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: context.palette.muted,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                                if (phone != null && phone.isNotEmpty) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    phone,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: context.palette.muted,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                                const SizedBox(height: 2),
                                Text(
                                  cloud?.household != null
                                      ? '${cloud!.household!.name} · ${cloud.isOwner ? 'Owner' : 'Member'}'
                                      : 'On this device',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: context.palette.muted,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              IconButton(
                                tooltip: 'Edit profile',
                                visualDensity: VisualDensity.compact,
                                onPressed: () =>
                                    _showEditProfileSheet(context, state),
                                icon: const Icon(Icons.edit_outlined, size: 19),
                              ),
                              if (cloud != null && cloud.isSignedIn)
                                TextButton(
                                  style: TextButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    minimumSize: Size.zero,
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  onPressed: () async {
                                    await state.signOut();
                                  },
                                  child: const Text(
                                    'Sign out',
                                    style: TextStyle(fontSize: 12.5),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              const SectionHeader(title: 'Preferences'),
              _SettingsGroup(children: [
                _SettingsNavRow(icon: Icons.dark_mode_outlined, title: 'Theme', value: _themeLabel(state.themeMode), onTap: () => _showThemeSheet(context, state)),
                _SettingsNavRow(icon: Icons.currency_rupee_rounded, title: 'Currency', value: state.currencyCode, onTap: () => _showCurrencySheet(context, state)),
                _AppLockToggle(),
              ]),
              const SectionHeader(title: 'Household & planning'),
              _SettingsGroup(children: [
                _SettingsNavRow(icon: Icons.people_outline_rounded, title: 'People', value: '${state.members.length} ${state.members.length == 1 ? 'person' : 'people'}', onTap: () => _openDetail(context, 'People', 'people')),
                _SettingsNavRow(icon: Icons.account_balance_wallet_outlined, title: 'Budgets', value: '${state.budgets.where((b) => b.isActive).length} active', onTap: () => _openDetail(context, 'Budgets', 'budgets')),
                _SettingsNavRow(icon: Icons.repeat_rounded, title: 'Recurring transactions', value: '${state.recurringRules.where((r) => r.isActive).length} rules', onTap: () => _openDetail(context, 'Recurring transactions', 'recurring')),
                _SettingsNavRow(icon: Icons.savings_outlined, title: 'Savings goals', value: '${state.goals.where((g) => g.isActive).length} active', onTap: () => _openDetail(context, 'Savings goals', 'goals')),
                _SettingsNavRow(icon: Icons.notifications_none_rounded, title: 'Bill reminders', value: '${state.billReminders.where((r) => r.isActive).length} reminders', onTap: () => _openDetail(context, 'Bill reminders', 'reminders')),
                _SettingsNavRow(icon: Icons.category_outlined, title: 'Categories', value: 'Manage', onTap: () => _openDetail(context, 'Categories', 'categories')),
                _SettingsNavRow(icon: Icons.home_work_outlined, title: 'Shared household', value: cloud?.household != null ? (cloud!.isOwner ? 'Owner · Synced' : 'Member · Synced') : (cloud?.isSignedIn == true ? 'Not joined' : 'Not connected'), onTap: () => _openDetail(context, 'Shared household', 'household')),
              ]),
              const SectionHeader(title: 'Data & about'),
              _SettingsGroup(children: [
                _SettingsNavRow(icon: Icons.folder_outlined, title: 'Backup, import & export', value: 'CSV / JSON', onTap: () => _openDetail(context, 'Data', 'data')),
                _SettingsNavRow(icon: Icons.info_outline_rounded, title: 'About & updates', value: 'Version info', onTap: () => _openDetail(context, 'About', 'about')),
              ]),
            ],
          ),
        ),
      ),
    );
  }
}
Future<void> _acceptInvite(
  BuildContext context,
  AppState state,
  CloudSync cloud,
  String inviteId,
) async {
  final email = cloud.email;
  final ok = await cloud.acceptInvite(inviteId);
  if (!context.mounted) return;
  if (!ok) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(cloud.error ?? 'Could not join')));
    return;
  }
  await state.refreshFromCloud();
  if (!context.mounted) return;
  await state.ensureMemberForUser(email: email ?? cloud.email);
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text('Joined ${cloud.household?.name ?? 'the household'}.'),
    ),
  );
}

Future<void> _declineInvite(
  BuildContext context,
  CloudSync cloud,
  String inviteId,
) async {
  await cloud.declineInvite(inviteId);
  if (!context.mounted) return;
  await cloud.refresh();
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(cloud.error ?? 'Invitation declined')),
  );
}

Future<void> _exportBackup(BuildContext context, AppState state) async {
  try {
    final path = await state.exportBackupJson();
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Backup exported'),
        content: Text('Saved to:\n$path'),
        actions: [
          TextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: path));
              if (dialogContext.mounted) Navigator.pop(dialogContext);
            },
            child: const Text('Copy path'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  } catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('Backup failed: $e')));
  }
}

Future<void> _importCsv(BuildContext context, AppState state) async {
  if (state.members.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Add a member first.')));
    return;
  }
  final result = await showDialog<_CsvImportRequest>(
    context: context,
    builder: (_) => _ImportCsvDialog(members: state.members, initialMemberId: state.memberFilter ?? state.members.first.id),
  );
  if (result == null) return;
  try {
    final raw = result.raw.trimLeft().startsWith('Date,') || result.raw.contains('\n')
        ? (result.raw.contains(',') ? result.raw : await File(result.raw).readAsString())
        : await File(result.raw).readAsString();
    final importResult = await state.importCsvFromText(raw, memberId: result.memberId);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Imported ${importResult.imported.length}, duplicates ${importResult.duplicates}, skipped ${importResult.skipped}.')),
    );
  } catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Import failed: $e')));
  }
}

Future<void> _importBackup(BuildContext context, AppState state) async {
  final rawInput = await showDialog<String>(
    context: context,
    builder: (_) => const _RestoreBackupDialog(),
  );
  if (rawInput == null || rawInput.trim().isEmpty) return;
  try {
    final raw = rawInput.trimLeft().startsWith('{') ? rawInput : await File(rawInput).readAsString();
    await state.importBackupJson(raw);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Backup restored.')));
  } catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Restore failed: $e')));
  }
}

Future<void> _export(BuildContext context, AppState state) async {
  try {
    final path = await const ExportService().exportCsv(
      members: state.members,
      entries: state.entries,
    );
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(
          'CSV exported',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'The CSV file has been exported. '
              'On mobile, use the share sheet to save it to your Downloads folder.',
              style: TextStyle(fontSize: 13, color: context.palette.muted),
            ),
            const SizedBox(height: 8),
            SelectableText(
              path,
              style: const TextStyle(fontSize: 11.5, height: 1.4),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: path));
              if (!context.mounted) return;
              Navigator.pop(context);
              ScaffoldMessenger.of(context)
                  .showSnackBar(const SnackBar(content: Text('Path copied')));
            },
            child: const Text('Copy path'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  } catch (error) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('Export failed: $error')));
  }
}

Future<void> _erase(BuildContext context, AppState state) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text(
        'Erase everything?',
        style: TextStyle(fontWeight: FontWeight.w700),
      ),
      content: const Text(
        'Every entry is deleted. All people are removed. '
        'This cannot be undone.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          style: TextButton.styleFrom(
            foregroundColor: context.palette.expense,
          ),
          child: const Text('Erase'),
        ),
      ],
    ),
  );
  if (confirmed != true) return;
  await state.eraseEverything();
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
      .showSnackBar(const SnackBar(content: Text('All data erased')));
}

String _themeLabel(ThemeMode mode) => switch (mode) { ThemeMode.system => 'System', ThemeMode.light => 'Light', ThemeMode.dark => 'Dark' };

void _openDetail(BuildContext context, String title, String section) {
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SettingsDetailScreen(title: title, section: section)));
}

Future<void> _showThemeSheet(BuildContext context, AppState state) async {
  await showModalBottomSheet<void>(context: context, builder: (ctx) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
    const SizedBox(height: 8),
    for (final mode in ThemeMode.values)
      ListTile(title: Text(_themeLabel(mode)), trailing: state.themeMode == mode ? const Icon(Icons.check_rounded) : null, onTap: () { state.setThemeMode(mode); Navigator.pop(ctx); }),
    const SizedBox(height: 8),
  ])));
}

Future<void> _showCurrencySheet(BuildContext context, AppState state) async {
  await showModalBottomSheet<void>(context: context, builder: (ctx) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
    const SizedBox(height: 8),
    for (final code in const ['CAD','USD','INR'])
      ListTile(title: Text(code), trailing: state.currencyCode == code ? const Icon(Icons.check_rounded) : null, onTap: () { state.setCurrencyCode(code); Navigator.pop(ctx); }),
    const SizedBox(height: 8),
  ])));
}

class _SettingsGroup extends StatelessWidget {
  const _SettingsGroup({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: SurfaceCard(
        padding: EdgeInsets.zero,
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(18),
          clipBehavior: Clip.antiAlias,
          child: Column(children: [
            for (var i = 0; i < children.length; i++) ...[
              children[i],
              if (i != children.length - 1)
                Divider(height: 1, indent: 52, endIndent: 12, color: context.palette.line),
            ],
          ]),
        ),
      ),
    );
  }
}

class _SettingsNavRow extends StatelessWidget {
  const _SettingsNavRow({required this.icon, required this.title, required this.value, required this.onTap});
  final IconData icon; final String title; final String value; final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon, color: context.palette.primary),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [Text(value, style: TextStyle(color: context.palette.muted, fontSize: 12)), const SizedBox(width: 4), Icon(Icons.chevron_right_rounded, color: context.palette.muted)]),
      onTap: onTap,
    );
  }
}

class SettingsDetailScreen extends StatelessWidget {
  const SettingsDetailScreen({super.key, required this.title, required this.section});
  final String title;
  final String section;

  @override
  Widget build(BuildContext context) {
    final state = LedgerScope.of(context);
    final cloud = state.cloud;
    return Scaffold(
      backgroundColor: context.palette.background,
      appBar: AppBar(title: Text(title)),
      body: ListView(padding: const EdgeInsets.only(bottom: 40), children: _sectionChildren(context, state, cloud, section)),
    );
  }
}

List<Widget> _sectionChildren(BuildContext context, AppState state, CloudSync? cloud, String section) {
  switch (section) {
    case 'people': return [
              // -- People ----------------------------------------
              const SectionHeader(title: 'People'),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: SurfaceCard(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    children: [
                      if (state.members.isEmpty)
                        Padding(
                          padding: EdgeInsets.all(16),
                          child: Text(
                            'No people yet. Add one below.',
                            style: TextStyle(
                              fontSize: 13,
                              color: context.palette.muted,
                            ),
                          ),
                        )
                      else
                        for (
                          var index = 0;
                          index < state.members.length;
                          index++
                        ) ...[
                          if (index > 0)
                            Divider(height: 1, color: context.palette.line),
                          _MemberRow(
                            state: state,
                            index: index,
                            onTap: () => showMemberEditor(
                              context,
                              member: state.members[index],
                            ),
                          ),
                        ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: OutlinedButton.icon(
                  onPressed: () => showMemberEditor(context),
                  icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                  label: const Text('Add a person'),
                ),
              ),
              // ── Bill Reminders ────────────────────────────────────

    ];
    case 'budgets': return [
              // -- Budgets ---------------------------------------
              const SectionHeader(title: 'Budgets'),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: SurfaceCard(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    children: [
                      if (state.budgets.isEmpty)
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(
                            'No budgets yet. Set a monthly limit per category.',
                            style: TextStyle(
                              fontSize: 13,
                              color: context.palette.muted,
                            ),
                          ),
                        )
                      else
                        for (final budget in state.budgets)
                          ListRow(
                            icon: Icons.speed_rounded,
                            title: budget.category,
                            subtitle:
                                '${formatMoney(budget.monthlyLimitCents)} / month${budget.memberId == null ? ' · Household' : ' · ${state.memberById(budget.memberId)?.name ?? 'Member'}'}',
                            trailing: IconButton(
                              icon: Icon(
                                Icons.delete_outline,
                                size: 18,
                                color: context.palette.expense,
                              ),
                              onPressed: () => state.deleteBudget(budget.id),
                            ),
                            onTap: () => _showBudgetDialog(
                              context,
                              state,
                              existing: budget,
                            ),
                          ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: OutlinedButton.icon(
                  onPressed: () => _showBudgetDialog(context, state),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Add budget'),
                ),
              ),

    ];
    case 'recurring': return [
              // -- Recurring transactions -------------------------
              const SectionHeader(title: 'Recurring transactions'),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: SurfaceCard(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    children: [
                      if (state.recurringRules.isEmpty)
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(
                            'No recurring rules yet. Auto-add rent, salary, or bills on schedule.',
                            style: TextStyle(
                              fontSize: 13,
                              color: context.palette.muted,
                            ),
                          ),
                        )
                      else
                        for (final rule in state.recurringRules)
                          ListRow(
                            icon: rule.isActive
                                ? Icons.repeat_rounded
                                : Icons.pause_circle_outline,
                            title: rule.particulars,
                            subtitle:
                                '${formatMoney(rule.amountCents)} · ${rule.frequency.label} · Next ${formatDateKey(rule.nextRunDate)}${rule.isActive ? '' : ' (Paused)'}',
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: rule.isActive ? 'Pause' : 'Resume',
                                  icon: Icon(
                                    rule.isActive
                                        ? Icons.pause_outlined
                                        : Icons.play_arrow_outlined,
                                    size: 18,
                                    color: context.palette.muted,
                                  ),
                                  onPressed: () => state.saveRecurringRule(
                                    rule.copyWith(
                                      isActive: !rule.isActive,
                                      updatedAt: DateTime.now(),
                                    ),
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Delete',
                                  icon: Icon(
                                    Icons.delete_outline,
                                    size: 18,
                                    color: context.palette.expense,
                                  ),
                                  onPressed: () =>
                                      state.deleteRecurringRule(rule.id),
                                ),
                              ],
                            ),
                            onTap: () => _showRecurringRuleDialog(
                              context,
                              state,
                              existing: rule,
                            ),
                          ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: OutlinedButton.icon(
                  onPressed: () => _showRecurringRuleDialog(context, state),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Add recurring rule'),
                ),
              ),

    ];
    case 'goals': return [
              const SectionHeader(title: 'Savings goals'),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: SurfaceCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Track savings goals and payoff targets.', style: TextStyle(fontSize: 13, color: context.palette.muted)),
                    const SizedBox(height: 10),
                    if (state.goals.isEmpty)
                      Text('No goals yet.', style: TextStyle(color: context.palette.muted))
                    else
                      for (final g in state.goals) ...[
                        _GoalRow(goal: g),
                        const SizedBox(height: 10),
                      ],
                    Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(onPressed: () => _showGoalDialog(context, state), icon: const Icon(Icons.add_rounded), label: const Text('Add goal')),
                    ),
                  ]),
                ),
              ),
    ];
    case 'reminders': return [
              const SectionHeader(title: 'Bill reminders'),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: SurfaceCard(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    children: [
                      if (state.billReminders.isEmpty)
                        Padding(
                          padding: EdgeInsets.all(16),
                          child: Text(
                            'No bill reminders yet.',
                            style: TextStyle(
                              fontSize: 13,
                              color: context.palette.muted,
                            ),
                          ),
                        )
                      else
                        for (
                          var i = 0;
                          i < state.billReminders.length;
                          i++
                        ) ...[
                          if (i > 0)
                            Divider(height: 1, color: context.palette.line),
                          _BillReminderRow(
                            state: state,
                            reminder: state.billReminders[i],
                          ),
                        ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: OutlinedButton.icon(
                  onPressed: () => showBillReminderEditor(context),
                  icon: const Icon(Icons.add_alarm_rounded, size: 18),
                  label: const Text('Add bill reminder'),
                ),
              ),
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: OutlinedButton.icon(
                  onPressed: () async {
                    final messenger = ScaffoldMessenger.of(context);
                    try {
                      await NotificationService.instance.showTestNotification();
                      messenger.showSnackBar(
                        const SnackBar(
                          content: Text('Test notification sent.'),
                        ),
                      );
                    } catch (e) {
                      messenger.showSnackBar(
                        SnackBar(content: Text('Notification unavailable: $e')),
                      );
                    }
                  },
                  icon: const Icon(
                    Icons.notifications_active_outlined,
                    size: 18,
                  ),
                  label: const Text('Send test notification'),
                ),
              ),

    ];
    case 'categories': return [
              // ── Invite People ────────────────────────────────────
              const SectionHeader(title: 'Categories'),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: SurfaceCard(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _CategoryEditor(
                        title: 'Expense categories',
                        items: state.customExpenseCategories,
                        onAdd: () => _addCategory(
                          context,
                          state,
                          income: false,
                          cardPayment: false,
                        ),
                        onRemove: (name) => state.removeCustomCategory(
                          name,
                          income: false,
                          cardPayment: false,
                        ),
                      ),
                      Divider(height: 20, color: context.palette.line),
                      _CategoryEditor(
                        title: 'Income categories',
                        items: state.customIncomeCategories,
                        onAdd: () => _addCategory(
                          context,
                          state,
                          income: true,
                          cardPayment: false,
                        ),
                        onRemove: (name) => state.removeCustomCategory(
                          name,
                          income: true,
                          cardPayment: false,
                        ),
                      ),
                      Divider(height: 20, color: context.palette.line),
                      _CategoryEditor(
                        title: 'Card payment categories',
                        items: state.customCardPaymentCategories,
                        onAdd: () => _addCategory(
                          context,
                          state,
                          income: false,
                          cardPayment: true,
                        ),
                        onRemove: (name) => state.removeCustomCategory(
                          name,
                          income: false,
                          cardPayment: true,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

    ];
    case 'household': return [
              const SectionHeader(title: 'Invite people'),
              const SharedHouseholdSection(),

    ];
    case 'data': return [
              // ── Data ─────────────────────────────────────────────
              const SectionHeader(title: 'Data'),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: SurfaceCard(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    children: [
                      ListRow(
                        icon: Icons.file_download_outlined,
                        title: 'Export CSV',
                        subtitle: 'Save every entry as a spreadsheet file',
                        onTap: () => _export(context, state),
                      ),
                      Divider(height: 1, color: context.palette.line),
                      ListRow(
                        icon: Icons.backup_outlined,
                        title: 'Backup JSON',
                        subtitle: 'Export members, entries, budgets, rules and categories',
                        onTap: () => _exportBackup(context, state),
                      ),
                      Divider(height: 1, color: context.palette.line),
                      ListRow(
                        icon: Icons.restore_outlined,
                        title: 'Restore backup',
                        subtitle: 'Import a FinBud JSON backup (file path or pasted JSON)',
                        onTap: () => _importBackup(context, state),
                      ),
                      Divider(height: 1, color: context.palette.line),
                      ListRow(
                        icon: Icons.upload_file_outlined,
                        title: 'Import CSV',
                        subtitle: 'Import bank/statement CSV with duplicate detection',
                        onTap: () => _importCsv(context, state),
                      ),
                      Divider(height: 1, color: context.palette.line),
                      ListRow(
                        icon: Icons.delete_sweep_outlined,
                        title: 'Erase all data',
                        subtitle: 'Delete every entry and reset people',
                        iconColor: context.palette.expense,
                        onTap: () => _erase(context, state),
                      ),
                    ],
                  ),
                ),
              ),

    ];
    case 'about': return [
              // ── About ────────────────────────────────────────────
              const SectionHeader(title: 'About'),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: SurfaceCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.asset(
                              'assets/icon/app_icon.png',
                              width: 42,
                              height: 42,
                              fit: BoxFit.cover,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'FinBud',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                SizedBox(height: 2),
                                Text(
                                  'Version 1.0.0',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: context.palette.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'A household ledger for couples, families, and roommates. Entries stay on '
                        'this device unless you connect the optional shared household '
                        'in Settings.',
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.5,
                          color: context.palette.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: SurfaceCard(
                  padding: EdgeInsets.zero,
                  child: ListRow(
                    icon: Icons.privacy_tip_outlined,
                    title: 'Privacy Policy',
                    subtitle: 'How FinBud handles your data',
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const PrivacyPolicyScreen(),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
    ];
    default: return const [];
  }
}

class _GoalRow extends StatelessWidget {
  const _GoalRow({required this.goal});
  final SavingsGoal goal;

  @override
  Widget build(BuildContext context) {
    final state = LedgerScope.of(context);
    final pct = (goal.progress * 100).round();
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: context.palette.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.palette.line),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(goal.name, style: const TextStyle(fontWeight: FontWeight.w700))),
          Text('%', style: TextStyle(fontSize: 12, color: context.palette.muted)),
          IconButton(icon: const Icon(Icons.add_circle_outline_rounded, size: 20), tooltip: 'Add saved amount', onPressed: () => _showAddToGoalDialog(context, state, goal)),
          IconButton(icon: const Icon(Icons.edit_outlined, size: 20), onPressed: () => _showGoalDialog(context, state, existing: goal)),
          IconButton(icon: Icon(Icons.delete_outline_rounded, size: 20, color: context.palette.expense), onPressed: () => state.deleteGoal(goal.id)),
        ]),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            value: goal.progress,
            minHeight: 8,
            backgroundColor: context.palette.line,
            color: goal.isDone ? context.palette.income : context.palette.primary,
          ),
        ),
        const SizedBox(height: 6),
        Text(' /  • ',
          style: TextStyle(fontSize: 12, color: context.palette.muted)),
      ]),
    );
  }
}

Future<void> _showGoalDialog(BuildContext context, AppState state, {SavingsGoal? existing}) async {
  final name = TextEditingController(text: existing?.name ?? '');
  final target = TextEditingController(text: existing == null ? '' : (existing.targetCents / 100).toStringAsFixed(2));
  final saved = TextEditingController(text: existing == null ? '0' : (existing.savedCents / 100).toStringAsFixed(2));
  String kind = existing?.kind ?? 'goal';
  final ok = await showDialog<bool>(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, setLocal) => AlertDialog(
    title: Text(existing == null ? 'Add goal' : 'Edit goal'),
    content: Column(mainAxisSize: MainAxisSize.min, children: [
      TextField(controller: name, decoration: const InputDecoration(labelText: 'Name')),
      const SizedBox(height: 8),
      TextField(controller: target, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Target amount')),
      const SizedBox(height: 8),
      TextField(controller: saved, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Saved so far')),
      const SizedBox(height: 8),
      DropdownButtonFormField<String>(value: kind, items: const [
        DropdownMenuItem(value: 'goal', child: Text('Savings goal')),
        DropdownMenuItem(value: 'payoff', child: Text('Payoff target')),
      ], onChanged: (v) => setLocal(() => kind = v ?? 'goal'), decoration: const InputDecoration(labelText: 'Type')),
    ]),
    actions: [
      TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
      FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
    ],
  )));
  if (ok != true) { name.dispose(); target.dispose(); saved.dispose(); return; }
  final cleanName = name.text.trim();
  final targetCents = ((double.tryParse(target.text.trim()) ?? 0) * 100).round();
  final savedCents = ((double.tryParse(saved.text.trim()) ?? 0) * 100).round();
  name.dispose(); target.dispose(); saved.dispose();
  if (cleanName.isEmpty || targetCents <= 0) return;
  final now = DateTime.now().toUtc();
  final goal = SavingsGoal(
    id: existing?.id ?? 'goal_',
    name: cleanName,
    targetCents: targetCents,
    savedCents: savedCents < 0 ? 0 : savedCents,
    kind: kind,
    isActive: existing?.isActive ?? true,
    updatedAt: now,
  );
  await state.saveGoal(goal);
}

Future<void> _showAddToGoalDialog(BuildContext context, AppState state, SavingsGoal goal) async {
  final amount = TextEditingController();
  final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
    title: Text('Add to '),
    content: TextField(controller: amount, autofocus: true, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Amount to add')),
    actions: [
      TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
      FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Add')),
    ],
  ));
  if (ok != true) { amount.dispose(); return; }
  final cents = ((double.tryParse(amount.text.trim()) ?? 0) * 100).round();
  amount.dispose();
  if (cents <= 0) return;
  await state.addGoalSavedAmount(goal.id, cents);
}

class _BillReminderRow extends StatelessWidget {
  const _BillReminderRow({required this.state, required this.reminder});

  final AppState state;
  final BillReminder reminder;

  @override
  Widget build(BuildContext context) {
    final member = state.memberById(reminder.memberId);
    final name = member?.name ?? 'Unknown';
    final amount = reminder.amountCents > 0
        ? '  \${formatMoney(reminder.amountCents)}'
        : '';
    return ListRow(
      icon: reminder.billType == 'creditCard'
          ? Icons.credit_card_rounded
          : Icons.phone_android_rounded,
      title: '$name - ${reminder.billTypeLabel}$amount',
      subtitle: 'Due on day ${reminder.dueDay} of each month',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            icon: Icon(
              reminder.isActive
                  ? Icons.notifications_active
                  : Icons.notifications_off,
              size: 18,
              color: reminder.isActive
                  ? context.palette.primary
                  : context.palette.muted,
            ),
            onPressed: () async {
              final updated = reminder.copyWith(isActive: !reminder.isActive);
              await state.saveBillReminder(updated);
            },
          ),
          IconButton(
            icon: Icon(
              Icons.delete_outline,
              size: 18,
              color: context.palette.expense,
            ),
            onPressed: () async {
              final confirmed = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Delete reminder?'),
                  content: Text(
                    'Remove ${reminder.billTypeLabel} reminder for $name?',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Cancel'),
                    ),
                    TextButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      style: TextButton.styleFrom(
                        foregroundColor: context.palette.expense,
                      ),
                      child: const Text('Delete'),
                    ),
                  ],
                ),
              );
              if (confirmed == true) {
                await state.deleteBillReminder(reminder.id);
              }
            },
          ),
        ],
      ),
      onTap: () => showBillReminderEditor(context, reminder: reminder),
    );
  }
}

class _MemberRow extends StatelessWidget {
  const _MemberRow({
    required this.state,
    required this.index,
    required this.onTap,
  });

  final AppState state;
  final int index;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final member = state.members[index];
    final live = state.view.memberById(member.id);

    return ListRow(
      icon: Icons.person_outline_rounded,
      title: member.name,
      subtitle: live == null
          ? 'Bank ${formatMoney(member.openingBankCents)}'
          : 'Bank ${formatMoney(live.summary.closingBankCents)}  Card ${formatMoney(live.summary.cardDueCents)}',
      onTap: onTap,
    );
  }
}

Future<void> _addCategory(
  BuildContext context,
  AppState state, {
  required bool income,
  required bool cardPayment,
}) async {
  final name = await showDialog<String>(
    context: context,
    builder: (_) => const _AddCategoryDialog(),
  );
  if (name == null || name.isEmpty) return;
  final ok = await state.addCustomCategory(
    name,
    income: income,
    cardPayment: cardPayment,
  );
  if (!context.mounted) return;
  if (!ok) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('"$name" already exists.')));
  }
}

class _AddCategoryDialog extends StatefulWidget {
  const _AddCategoryDialog();

  @override
  State<_AddCategoryDialog> createState() => _AddCategoryDialogState();
}

class _AddCategoryDialogState extends State<_AddCategoryDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add category'),
      content: TextField(
        controller: _controller,
        textCapitalization: TextCapitalization.words,
        decoration: const InputDecoration(hintText: 'Category name'),
        onSubmitted: (value) => Navigator.pop(context, value.trim()),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _controller.text.trim()),
          child: const Text('Add'),
        ),
      ],
    );
  }
}

class _CategoryEditor extends StatelessWidget {
  const _CategoryEditor({
    required this.title,
    required this.items,
    required this.onAdd,
    required this.onRemove,
  });

  final String title;
  final List<String> items;
  final VoidCallback onAdd;
  final ValueChanged<String> onRemove;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            IconButton(
              tooltip: 'Add category',
              onPressed: onAdd,
              icon: const Icon(Icons.add_circle_outline_rounded),
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            ),
          ],
        ),
        if (items.isEmpty)
          Text(
            'No custom categories yet.',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: context.palette.muted),
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final name in items)
                InputChip(
                  label: Text(name),
                  onDeleted: () => onRemove(name),
                  deleteButtonTooltipMessage: 'Remove ',
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                  visualDensity: VisualDensity.standard,
                ),
            ],
          ),
      ],
    );
  }
}

class _AppLockToggle extends StatefulWidget {
  @override
  State<_AppLockToggle> createState() => _AppLockToggleState();
}

class _AppLockToggleState extends State<_AppLockToggle> {
  final AppLockService _service = AppLockService();
  bool _enabled = false;
  bool _available = false;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final enabled = await _service.isEnabled();
    final available = await _service.canAuthenticate();
    if (!mounted) return;
    setState(() {
      _enabled = enabled;
      _available = available;
      _loaded = true;
    });
  }

  Future<void> _toggle(bool value) async {
    if (value) {
      final available = await _service.canAuthenticate();
      if (!available) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Device PIN/biometric unlock is not available on this device.',
            ),
          ),
        );
        return;
      }
      final ok = await _service.authenticate();
      if (!ok) return;
    }
    await _service.setEnabled(value);
    if (!mounted) return;
    setState(() => _enabled = value);
  }

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(Icons.lock_outline_rounded, color: context.palette.primary),
      title: const Text('App lock', style: TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(
        !_loaded
            ? 'Checking device unlock...'
            : (_available
                ? 'Require device PIN or biometric'
                : 'Device unlock is not available'),
        style: TextStyle(fontSize: 12, color: context.palette.muted),
      ),
      trailing: _loaded
          ? Switch.adaptive(value: _enabled, onChanged: _toggle)
          : const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
      onTap: _loaded ? () => _toggle(!_enabled) : null,
    );
  }
}

Future<void> _showBudgetDialog(
  BuildContext context,
  AppState state, {
  Budget? existing,
}) async {
  final budget = await showDialog<Budget>(
    context: context,
    builder: (_) => _BudgetDialog(state: state, existing: existing),
  );
  if (budget == null) return;
  await state.saveBudget(budget);
}

class _BudgetDialog extends StatefulWidget {
  const _BudgetDialog({required this.state, this.existing});

  final AppState state;
  final Budget? existing;

  @override
  State<_BudgetDialog> createState() => _BudgetDialogState();
}

class _BudgetDialogState extends State<_BudgetDialog> {
  late final TextEditingController _amountController;
  late String _category;
  String? _memberId;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _amountController = TextEditingController(
      text: existing == null
          ? ''
          : (existing.monthlyLimitCents / 100).toStringAsFixed(2),
    );
    final categories = widget.state.categoriesFor(
      income: false,
      cardPayment: false,
    );
    _category =
        existing?.category ??
        (categories.isNotEmpty ? categories.first : 'Other');
    _memberId = existing?.memberId;
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  void _submit() {
    final amount = double.tryParse(
      _amountController.text.trim().replaceAll(',', ''),
    );
    if (amount == null || amount <= 0) {
      Navigator.pop(context);
      return;
    }
    final cents = (amount * 100).round();
    Navigator.pop(
      context,
      Budget(
        id:
            widget.existing?.id ??
            'budget-${DateTime.now().microsecondsSinceEpoch}',
        memberId: _memberId,
        category: _category,
        monthlyLimitCents: cents,
        isActive: true,
        updatedAt: DateTime.now(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final categories = widget.state.categoriesFor(
      income: false,
      cardPayment: false,
    );
    if (!categories.contains(_category) && categories.isNotEmpty) {
      _category = categories.first;
    }
    return AlertDialog(
      title: Text(widget.existing == null ? 'Add budget' : 'Edit budget'),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DropdownButtonFormField<String>(
            initialValue: _category,
            decoration: const InputDecoration(labelText: 'Category'),
            items: [
              for (final c in categories)
                DropdownMenuItem(value: c, child: Text(c)),
            ],
            onChanged: (v) => setState(() => _category = v ?? _category),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _amountController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Monthly limit (${CurrencyConfig.code})',
              prefixText: '${CurrencyConfig.symbolFor(CurrencyConfig.code)} ',
            ),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String?>(
            initialValue: _memberId,
            decoration: const InputDecoration(labelText: 'Scope'),
            items: [
              const DropdownMenuItem<String?>(
                value: null,
                child: Text('Household'),
              ),
              for (final m in widget.state.members)
                DropdownMenuItem<String?>(value: m.id, child: Text(m.name)),
            ],
            onChanged: (v) => setState(() => _memberId = v),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submit,
          style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
          child: const Text('Save'),
        ),
      ],
    );
  }
}

Future<void> _showRecurringRuleDialog(
  BuildContext context,
  AppState state, {
  RecurringRule? existing,
}) async {
  if (state.members.isEmpty) return;
  final rule = await showDialog<RecurringRule>(
    context: context,
    builder: (_) => _RecurringRuleDialog(state: state, existing: existing),
  );
  if (rule == null) return;
  await state.saveRecurringRule(rule);
}

class _RecurringRuleDialog extends StatefulWidget {
  const _RecurringRuleDialog({required this.state, this.existing});

  final AppState state;
  final RecurringRule? existing;

  @override
  State<_RecurringRuleDialog> createState() => _RecurringRuleDialogState();
}

class _RecurringRuleDialogState extends State<_RecurringRuleDialog> {
  late final TextEditingController _particularsController;
  late final TextEditingController _amountController;
  late String _memberId;
  late EntryType _type;
  late LedgerAccount _account;
  late RecurringFrequency _frequency;
  late DateTime _nextRunDate;
  late String _category;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _particularsController = TextEditingController(
      text: existing?.particulars ?? '',
    );
    _amountController = TextEditingController(
      text: existing == null
          ? ''
          : (existing.amountCents / 100).toStringAsFixed(2),
    );
    _memberId = existing?.memberId ?? widget.state.members.first.id;
    _type = existing?.type ?? EntryType.expense;
    _account = existing?.account ?? LedgerAccount.bank;
    _frequency = existing?.frequency ?? RecurringFrequency.monthly;
    _nextRunDate = existing?.nextRunDate ?? DateTime.now();
    final categories = widget.state.categoriesFor(
      income: _type == EntryType.income,
      cardPayment: _type == EntryType.cardPayment,
    );
    _category = existing?.category ?? categories.first;
  }

  @override
  void dispose() {
    _particularsController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _particularsController.text.trim();
    final amount = double.tryParse(
      _amountController.text.trim().replaceAll(',', ''),
    );
    if (name.isEmpty || amount == null || amount <= 0) {
      Navigator.pop(context);
      return;
    }
    final existing = widget.existing;
    final cents = (amount * 100).round();
    final cleanDate = DateTime(
      _nextRunDate.year,
      _nextRunDate.month,
      _nextRunDate.day,
    );
    Navigator.pop(
      context,
      RecurringRule(
        id: existing?.id ?? 'rec-${DateTime.now().microsecondsSinceEpoch}',
        memberId: _memberId,
        paidByMemberId: existing?.paidByMemberId,
        particulars: name,
        type: _type,
        account: _account,
        amountCents: cents,
        category: _category,
        note: existing?.note,
        frequency: _frequency,
        dayOfMonth: cleanDate.day,
        nextRunDate: cleanDate,
        lastGeneratedDate: existing?.lastGeneratedDate,
        isActive: existing?.isActive ?? true,
        updatedAt: DateTime.now(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentCategories = widget.state.categoriesFor(
      income: _type == EntryType.income,
      cardPayment: _type == EntryType.cardPayment,
    );
    if (!currentCategories.contains(_category)) {
      _category = currentCategories.first;
    }
    return AlertDialog(
      title: Text(
        widget.existing == null ? 'Add recurring rule' : 'Edit recurring rule',
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _particularsController,
              decoration: const InputDecoration(
                labelText: 'Name (e.g. House rent)',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _amountController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: 'Amount (${CurrencyConfig.code})',
                prefixText: '${CurrencyConfig.symbolFor(CurrencyConfig.code)} ',
              ),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<EntryType>(
              initialValue: _type,
              decoration: const InputDecoration(labelText: 'Type'),
              items: [
                for (final t in EntryType.values)
                  DropdownMenuItem(value: t, child: Text(t.label)),
              ],
              onChanged: (v) {
                if (v == null) return;
                setState(() {
                  _type = v;
                  if (_type != EntryType.expense) {
                    _account = LedgerAccount.bank;
                  }
                });
              },
            ),
            const SizedBox(height: 10),
            if (_type == EntryType.expense) ...[
              DropdownButtonFormField<LedgerAccount>(
                initialValue: _account,
                decoration: const InputDecoration(labelText: 'Account'),
                items: [
                  for (final a in LedgerAccount.values)
                    DropdownMenuItem(value: a, child: Text(a.label)),
                ],
                onChanged: (v) => setState(() => _account = v ?? _account),
              ),
              const SizedBox(height: 10),
            ],
            DropdownButtonFormField<String>(
              initialValue: _category,
              decoration: const InputDecoration(labelText: 'Category'),
              items: [
                for (final c in currentCategories)
                  DropdownMenuItem(value: c, child: Text(c)),
              ],
              onChanged: (v) => setState(() => _category = v ?? _category),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: _memberId,
              decoration: const InputDecoration(labelText: 'Member'),
              items: [
                for (final m in widget.state.members)
                  DropdownMenuItem(value: m.id, child: Text(m.name)),
              ],
              onChanged: (v) => setState(() => _memberId = v ?? _memberId),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<RecurringFrequency>(
              initialValue: _frequency,
              decoration: const InputDecoration(labelText: 'Frequency'),
              items: [
                for (final f in RecurringFrequency.values)
                  DropdownMenuItem(value: f, child: Text(f.label)),
              ],
              onChanged: (v) => setState(() => _frequency = v ?? _frequency),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              icon: const Icon(Icons.calendar_today_outlined, size: 16),
              label: Text('Next run: ${formatDateKey(_nextRunDate)}'),
              onPressed: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _nextRunDate,
                  firstDate: DateTime(2020),
                  lastDate: DateTime(2100),
                );
                if (picked != null && mounted) {
                  setState(() => _nextRunDate = picked);
                }
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submit,
          style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _CsvImportRequest {
  const _CsvImportRequest({required this.memberId, required this.raw});
  final String memberId;
  final String raw;
}

class _ImportCsvDialog extends StatefulWidget {
  const _ImportCsvDialog({required this.members, required this.initialMemberId});
  final List<Member> members;
  final String initialMemberId;

  @override
  State<_ImportCsvDialog> createState() => _ImportCsvDialogState();
}

class _ImportCsvDialogState extends State<_ImportCsvDialog> {
  late String _memberId = widget.initialMemberId;
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Import CSV'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DropdownButtonFormField<String>(
            value: _memberId,
            decoration: const InputDecoration(labelText: 'Assign to member'),
            items: [for (final m in widget.members) DropdownMenuItem(value: m.id, child: Text(m.name))],
            onChanged: (v) => setState(() => _memberId = v ?? _memberId),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _controller,
            maxLines: 5,
            decoration: const InputDecoration(hintText: 'Paste CSV here, or enter a .csv file path'),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            final raw = _controller.text.trim();
            if (raw.isEmpty) return;
            Navigator.pop(context, _CsvImportRequest(memberId: _memberId, raw: raw));
          },
          child: const Text('Import'),
        ),
      ],
    );
  }
}

class _RestoreBackupDialog extends StatefulWidget {
  const _RestoreBackupDialog();

  @override
  State<_RestoreBackupDialog> createState() => _RestoreBackupDialogState();
}

class _RestoreBackupDialogState extends State<_RestoreBackupDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Restore backup'),
      content: TextField(
        controller: _controller,
        maxLines: 4,
        decoration: const InputDecoration(hintText: 'Paste backup JSON or a file path to a .json backup'),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            final raw = _controller.text.trim();
            if (raw.isEmpty) return;
            Navigator.pop(context, raw);
          },
          child: const Text('Restore'),
        ),
      ],
    );
  }
}

void _showEditProfileSheet(BuildContext context, AppState state) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _EditProfileSheet(state: state),
  );
}

class _EditProfileSheet extends StatefulWidget {
  const _EditProfileSheet({required this.state});

  final AppState state;

  @override
  State<_EditProfileSheet> createState() => _EditProfileSheetState();
}

class _EditProfileSheetState extends State<_EditProfileSheet> {
  late final TextEditingController _nameController;
  late final TextEditingController _phoneController;
  String? _photoPath;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(
      text: widget.state.profileName ??
          (widget.state.cloud?.email?.split('@').first ?? ''),
    );
    _phoneController = TextEditingController(
      text: widget.state.profilePhone ?? '',
    );
    _photoPath = widget.state.profilePhotoPath;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto(ImageSource source) async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: source,
        imageQuality: 85,
        maxWidth: 800,
      );
      if (picked == null) return;
      final dir = await getApplicationDocumentsDirectory();
      final profilesDir = Directory(p.join(dir.path, 'profiles'));
      if (!await profilesDir.exists()) {
        await profilesDir.create(recursive: true);
      }
      final ext = p.extension(picked.path).isNotEmpty
          ? p.extension(picked.path)
          : '.jpg';
      final name = 'dp_${DateTime.now().microsecondsSinceEpoch}$ext';
      final saved = await File(picked.path).copy(p.join(profilesDir.path, name));
      if (!mounted) return;
      setState(() => _photoPath = saved.path);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not pick photo: $e')),
      );
    }
  }

  void _showPhotoOptions() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take photo'),
              onTap: () {
                Navigator.pop(sheetContext);
                _pickPhoto(ImageSource.camera);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from gallery'),
              onTap: () {
                Navigator.pop(sheetContext);
                _pickPhoto(ImageSource.gallery);
              },
            ),
            if (_photoPath != null)
              ListTile(
                leading:
                    Icon(Icons.delete_outline, color: context.palette.expense),
                title: Text(
                  'Remove photo',
                  style: TextStyle(color: context.palette.expense),
                ),
                onTap: () {
                  Navigator.pop(sheetContext);
                  setState(() => _photoPath = null);
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.state.saveUserProfile(
        displayName: _nameController.text,
        phone: _phoneController.text,
        photoPath: _photoPath,
        clearPhoto: _photoPath == null,
      );
      if (!mounted) return;
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final hasPhoto = _photoPath != null &&
        _photoPath!.isNotEmpty &&
        File(_photoPath!).existsSync();

    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 8,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Edit profile', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 16),
            Center(
              child: Stack(
                children: [
                  InkWell(
                    onTap: _saving ? null : _showPhotoOptions,
                    customBorder: const CircleBorder(),
                    child: CircleAvatar(
                      radius: 40,
                      backgroundColor: palette.primarySoft,
                      backgroundImage:
                          hasPhoto ? FileImage(File(_photoPath!)) : null,
                      child: hasPhoto
                          ? null
                          : Icon(
                              Icons.person_rounded,
                              size: 38,
                              color: palette.primary,
                            ),
                    ),
                  ),
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: Material(
                      color: palette.primary,
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: _saving ? null : _showPhotoOptions,
                        child: Padding(
                          padding: const EdgeInsets.all(6),
                          child: Icon(
                            Icons.camera_alt_rounded,
                            size: 15,
                            color: Theme.of(context).colorScheme.onPrimary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _nameController,
              textInputAction: TextInputAction.next,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Display name',
                prefixIcon: Icon(Icons.badge_outlined),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _phoneController,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.done,
              decoration: const InputDecoration(
                labelText: 'Phone number',
                prefixIcon: Icon(Icons.phone_outlined),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: TextStyle(
                  fontSize: 12.5,
                  color: palette.expense,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: _saving ? null : () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 42),
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                  ),
                  onPressed: _saving ? null : _save,
                  child: const Text('Save'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
