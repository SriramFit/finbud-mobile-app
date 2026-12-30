import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../cloud/cloud_sync.dart';
import '../models/member.dart';
import '../state/app_state.dart';
import '../state/ledger_scope.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import 'cloud_dialogs.dart';

/// Settings -> Shared household. Walks from "not connected" to "two phones,
/// one ledger" without ever leaving the app.
class SharedHouseholdSection extends StatelessWidget {
  const SharedHouseholdSection({super.key});

  @override
  Widget build(BuildContext context) {
    final state = LedgerScope.of(context);
    final cloud = state.cloud;
    if (cloud == null) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader(title: 'Shared household'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: _buildCard(context, state, cloud),
        ),
      ],
    );
  }

  Widget _buildCard(BuildContext context, AppState state, CloudSync cloud) {
    if (!cloud.isReady) {
      return SurfaceCard(
        child: Row(
          children: [
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            SizedBox(width: 12),
            Text(
              'Checking the shared connection...',
              style: TextStyle(fontSize: 13, color: context.palette.muted),
            ),
          ],
        ),
      );
    }

    if (!cloud.isConfigured) {
      return _connectCard(context, cloud);
    }
    if (!cloud.isSignedIn) {
      return _signInCard(context, state, cloud);
    }
    if (cloud.household == null) {
      return _joinCard(context, state, cloud);
    }
    return _householdCard(context, state, cloud);
  }

  Widget _connectCard(BuildContext context, CloudSync cloud) {
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _CardHeading(
            icon: Icons.cloud_sync_outlined,
            title: 'Sync across phones',
            subtitle: 'Not connected',
          ),
          const SizedBox(height: 12),
          Text(
            'Connect a free Supabase project so both phones read and write the '
            'same household ledger. Until then everything stays on this device.',
            style: TextStyle(
              fontSize: 12.5,
              height: 1.5,
              color: context.palette.muted,
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () => _connect(context, cloud),
            icon: const Icon(Icons.link_rounded, size: 18),
            label: const Text('Connect Supabase'),
          ),
        ],
      ),
    );
  }

  Widget _signInCard(BuildContext context, AppState state, CloudSync cloud) {
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _CardHeading(
            icon: Icons.lock_outline_rounded,
            title: 'Sign in to share',
            subtitle: cloud.config?.host ?? '',
          ),
          const SizedBox(height: 12),
          Text(
            'Use the shared email and password for this household. The project '
            'is already connected, so there is nothing else to set up.',
            style: TextStyle(
              fontSize: 12.5,
              height: 1.5,
              color: context.palette.muted,
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () => _signIn(context, state, cloud),
            icon: const Icon(Icons.login_rounded, size: 18),
            label: const Text('Sign in'),
          ),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => _disconnect(context, cloud),
              style: TextButton.styleFrom(
                foregroundColor: context.palette.muted,
              ),
              child: const Text('Disconnect'),
            ),
          ),
          _errorLine(context, cloud),
        ],
      ),
    );
  }

  Widget _joinCard(BuildContext context, AppState state, CloudSync cloud) {
    final invites = cloud.invites;
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _CardHeading(
            icon: Icons.person_outline_rounded,
            title: cloud.email ?? 'Signed in',
            subtitle: 'Signed in - no household yet',
          ),
          if (invites.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(
              'INVITATIONS',
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
                color: context.palette.muted,
              ),
            ),
            const SizedBox(height: 4),
            for (final invite in invites)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: ListRow(
                  icon: Icons.mark_email_unread_outlined,
                  title: invite.householdName,
                  subtitle: invite.invitedByEmail.isEmpty
                      ? 'Shared with this email address'
                      : 'Invited by ${invite.invitedByEmail}',
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextButton(
                        onPressed: () => _decline(context, cloud, invite.id),
                        style: TextButton.styleFrom(
                          foregroundColor: context.palette.muted,
                        ),
                        child: const Text('Decline'),
                      ),
                      TextButton(
                        onPressed: () =>
                            _accept(context, state, cloud, invite.id),
                        child: const Text('Accept'),
                      ),
                    ],
                  ),
                ),
              ),
            Divider(height: 22, color: context.palette.line),
          ] else ...[
            const SizedBox(height: 12),
            Text(
              'No invitation yet. Ask the other person to invite this email '
              'address, then tap "Sync invites". If you are the first one, '
              'create a household and invite them (the owner is part of the '
              'same household - do not create a second one).',
              style: TextStyle(
                fontSize: 12.5,
                height: 1.5,
                color: context.palette.muted,
              ),
            ),
            const SizedBox(height: 10),
          ],
          if (invites.isEmpty)
            FilledButton.icon(
              onPressed: () => _createHousehold(context, state, cloud),
              icon: const Icon(Icons.add_home_work_outlined, size: 18),
              label: const Text('Create a household'),
            )
          else
            const InfoNote(
              text:
                  'Accept the invitation above to join the shared household. '
                  'Do not create a separate household, or you will have two different ledgers.',
              icon: Icons.info_outline_rounded,
            ),
          const SizedBox(height: 4),
          Row(
            children: [
              TextButton(
                onPressed: () async {
                  await cloud.refresh();
                  if (!context.mounted) return;
                  _snack(context, cloud.error ?? 'Invitations refreshed');
                },
                child: const Text('Sync invites'),
              ),
              const Spacer(),
              TextButton(
                onPressed: () => _signOut(context, state),
                style: TextButton.styleFrom(
                  foregroundColor: context.palette.muted,
                ),
                child: const Text('Sign out'),
              ),
            ],
          ),
          _errorLine(context, cloud),
        ],
      ),
    );
  }

  Widget _householdCard(BuildContext context, AppState state, CloudSync cloud) {
    final household = cloud.household!;
    final synced = cloud.lastSyncedAt;
    final status = synced == null
        ? 'Not synced yet'
        : 'Synced ${DateFormat('d MMM, h:mm a').format(synced)}';
    final pending = cloud.pendingCount;

    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _CardHeading(
            icon: Icons.home_work_outlined,
            title: household.name,
            subtitle:
                '${state.members.length} '
                '${state.members.length == 1 ? 'person' : 'people'} sharing '
                'this ledger',
            trailing: Tag(
              cloud.isOwner ? 'Owner' : 'Member',
              color: context.palette.primary,
              background: context.palette.primarySoft,
            ),
          ),
          const SizedBox(height: 14),
          Divider(height: 1, color: context.palette.line),
          for (final member in state.members)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 14,
                    backgroundColor: context.palette.primarySoft,
                    child: Text(
                      member.name.isEmpty
                          ? '?'
                          : member.name.characters.first.toUpperCase(),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: context.palette.primaryDeep,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          member.name,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (member.email != null && member.email!.isNotEmpty)
                          Text(
                            member.email!,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: context.palette.muted,
                            ),
                          ),
                      ],
                    ),
                  ),
                  Text(
                    (member.email != null && member.email == cloud.email)
                        ? (cloud.isOwner ? 'Owner' : 'Member')
                        : 'Member',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: context.palette.muted,
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 14),
          Text(
            pending > 0 ? '$status - $pending waiting to upload' : status,
            style: TextStyle(fontSize: 11.5, color: context.palette.muted),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () => _invite(context, state, cloud),
            icon: const Icon(Icons.mail_outline_rounded, size: 18),
            label: const Text('Invite by email'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => _sync(context, state, cloud),
            icon: const Icon(Icons.sync_rounded, size: 18),
            label: const Text('Sync now'),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              if (!cloud.isOwner)
                TextButton(
                  onPressed: () => _leave(context, cloud),
                  style: TextButton.styleFrom(
                    foregroundColor: context.palette.expense,
                  ),
                  child: const Text('Leave household'),
                ),
              const Spacer(),
              TextButton(
                onPressed: () => _signOut(context, state),
                style: TextButton.styleFrom(
                  foregroundColor: context.palette.muted,
                ),
                child: const Text('Sign out'),
              ),
            ],
          ),
          _errorLine(context, cloud),
        ],
      ),
    );
  }

  Widget _errorLine(BuildContext context, CloudSync cloud) {
    final error = cloud.error;
    if (error == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Text(
        error,
        style: TextStyle(
          fontSize: 12,
          height: 1.4,
          color: context.palette.expense,
        ),
      ),
    );
  }

  Future<void> _connect(BuildContext context, CloudSync cloud) async {
    final ok = await showCloudSetupDialog(context, cloud);
    if (!context.mounted || ok != true) return;
    _snack(context, cloud.error ?? 'Supabase connected');
  }

  Future<void> _signIn(
    BuildContext context,
    AppState state,
    CloudSync cloud,
  ) async {
    final ok = await showCloudSignInDialog(context, cloud);
    if (!context.mounted || ok != true) return;
    if (cloud.canSync) {
      await state.refreshFromCloud();
    }
    if (!context.mounted) return;
    _snack(context, 'Signed in as ${cloud.email ?? 'your account'}');
  }

  Future<void> _createHousehold(
    BuildContext context,
    AppState state,
    CloudSync cloud,
  ) async {
    await state.ensureMemberForUser(email: cloud.email);
    if (!context.mounted) return;
    final created = await showCreateHouseholdDialog(context, cloud);
    if (!context.mounted || created != true) return;
    await state.uploadLedgerToCloud();
    if (!context.mounted) return;
    _snack(
      context,
      cloud.error ?? 'Household created - invite the other phone',
    );
  }

  Future<void> _accept(
    BuildContext context,
    AppState state,
    CloudSync cloud,
    String inviteId,
  ) async {
    final email = cloud.email;
    final ok = await cloud.acceptInvite(inviteId);
    if (!context.mounted) return;
    if (!ok) {
      _snack(context, cloud.error ?? 'Could not join the household');
      return;
    }
    await state.refreshFromCloud();
    if (!context.mounted) return;
    await state.ensureMemberForUser(email: email ?? cloud.email);
    if (!context.mounted) return;
    _snack(context, 'Joined ${cloud.household?.name ?? 'the household'}.');
  }

  Future<void> _invite(
    BuildContext context,
    AppState state,
    CloudSync cloud,
  ) async {
    final emailRaw = await showInviteDialog(context, cloud);
    if (!context.mounted || emailRaw == null) return;

    final email = emailRaw.trim().toLowerCase();
    final defaultName = email.split('@').first;
    Member? existing;
    for (final m in state.members) {
      if (m.email?.trim().toLowerCase() == email) {
        existing = m;
        break;
      }
    }
    if (existing == null) {
      await state.addMember(
        name: defaultName,
        colorValue: AppColors
            .memberPalette[state.members.length %
                AppColors.memberPalette.length]
            .toARGB32(),
        openingDate: DateTime.now(),
        email: email,
      );
    } else if (existing.email == null || existing.email!.trim().isEmpty) {
      await state.saveMember(existing.copyWith(email: email));
    }

    if (!context.mounted) return;
    _snack(
      context,
      'Invite sent to $email. They are added as a Person; they sign in with that email to accept and share this ledger.',
    );
  }

  Future<void> _decline(
    BuildContext context,
    CloudSync cloud,
    String inviteId,
  ) async {
    await cloud.declineInvite(inviteId);
    if (!context.mounted) return;
    await cloud.refresh();
    if (!context.mounted) return;
    _snack(context, cloud.error ?? 'Invitation declined');
  }

  Future<void> _sync(
    BuildContext context,
    AppState state,
    CloudSync cloud,
  ) async {
    await state.refreshFromCloud();
    if (!context.mounted) return;
    _snack(context, cloud.error ?? 'Ledger is up to date');
  }

  Future<void> _signOut(BuildContext context, AppState state) async {
    await state.signOut();
    if (!context.mounted) return;
    _snack(context, 'Signed out on this device');
  }

  Future<void> _disconnect(BuildContext context, CloudSync cloud) async {
    final ok = await _confirm(
      context,
      title: 'Disconnect Supabase?',
      message:
          'The app stops syncing with the shared household. Entries already on '
          'this phone stay here.',
      action: 'Disconnect',
    );
    if (!ok || !context.mounted) return;
    await cloud.disconnect();
    if (!context.mounted) return;
    _snack(context, 'Disconnected');
  }

  Future<void> _leave(BuildContext context, CloudSync cloud) async {
    final ok = await _confirm(
      context,
      title: 'Leave the household?',
      message:
          'This phone stops seeing the shared ledger. Entries already here '
          'remain on the device.',
      action: 'Leave',
    );
    if (!ok || !context.mounted) return;
    await cloud.leaveHousehold();
    if (!context.mounted) return;
    _snack(context, cloud.error ?? 'You left the household');
  }

  Future<bool> _confirm(
    BuildContext context, {
    required String title,
    required String message,
    required String action,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: TextButton.styleFrom(
              foregroundColor: context.palette.expense,
            ),
            child: Text(action),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  void _snack(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}

class _CardHeading extends StatelessWidget {
  const _CardHeading({
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: context.palette.primarySoft,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, size: 19, color: context.palette.primaryDeep),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle!,
                  style: TextStyle(fontSize: 12, color: context.palette.muted),
                ),
              ],
            ],
          ),
        ),
        ?trailing,
      ],
    );
  }
}
