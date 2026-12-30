import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../cloud/cloud_config.dart';
import '../cloud/cloud_sync.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

/// Connect this install to a Supabase project.
Future<bool?> showCloudSetupDialog(BuildContext context, CloudSync cloud) {
  return showDialog<bool>(
    context: context,
    builder: (_) => _CloudSetupDialog(cloud: cloud),
  );
}

class _CloudSetupDialog extends StatefulWidget {
  const _CloudSetupDialog({required this.cloud});

  final CloudSync cloud;

  @override
  State<_CloudSetupDialog> createState() => _CloudSetupDialogState();
}

class _CloudSetupDialogState extends State<_CloudSetupDialog> {
  late final TextEditingController _url = TextEditingController(
    text: widget.cloud.config?.url ?? '',
  );
  late final TextEditingController _key = TextEditingController(
    text: widget.cloud.config?.key ?? '',
  );
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _url.dispose();
    _key.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    final problem = CloudConfig.validate(url: _url.text, key: _key.text);
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final ok = await widget.cloud.configure(url: _url.text, key: _key.text);
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context, true);
      return;
    }
    setState(() {
      _busy = false;
      _error = widget.cloud.error ?? 'Could not reach the project.';
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: const Text(
        'Connect Supabase',
        style: TextStyle(fontWeight: FontWeight.w700),
      ),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Both phones point at the same free Supabase project. The URL and '
              'anon key are public; row-level security keeps the ledger private.',
              style: TextStyle(
                fontSize: 12.5,
                height: 1.45,
                color: context.palette.muted,
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              key: const Key('cloud-url'),
              controller: _url,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'Project URL',
                hintText: 'https://abcd.supabase.co',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('cloud-key'),
              controller: _key,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(
                labelText: 'Anon / publishable key',
                hintText: 'eyJhbGciOi… or sb_publishable_…',
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.4,
                  color: context.palette.expense,
                ),
              ),
            ],
            const SizedBox(height: 14),
            const InfoNote(
              text:
                  'Setup: create a project at supabase.com, run supabase/schema.sql '
                  'in the SQL Editor, then copy Settings → API → Project URL and the '
                  'anon / publishable key here.',
              icon: Icons.help_outline_rounded,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _busy ? null : _save,
          style: FilledButton.styleFrom(minimumSize: const Size(120, 46)),
          child: _busy
              ? SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Theme.of(context).colorScheme.onPrimary,
                  ),
                )
              : const Text('Connect'),
        ),
      ],
    );
  }
}

/// Email + password sign-in. Returns true when a session was created.
Future<bool?> showCloudSignInDialog(BuildContext context, CloudSync cloud) {
  return showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _CloudSignInDialog(cloud: cloud),
  );
}

class _CloudSignInDialog extends StatefulWidget {
  const _CloudSignInDialog({required this.cloud});

  final CloudSync cloud;

  @override
  State<_CloudSignInDialog> createState() => _CloudSignInDialogState();
}

class _CloudSignInDialogState extends State<_CloudSignInDialog> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _showPassword = false;
  String? _error;
  bool _createMode = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit(bool create) async {
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
      _createMode = create;
    });
    final ok = create
        ? await widget.cloud.signUp(_email.text, _password.text)
        : await widget.cloud.signIn(_email.text, _password.text);
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context, true);
      return;
    }
    setState(() {
      _busy = false;
      _error =
          widget.cloud.error ??
          (create ? 'Could not create the account.' : 'Sign in failed.');
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: Text(
        _createMode ? 'Create account' : 'Sign in',
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _createMode
                  ? 'Create a shared account. Both phones use the same email '
                        'and password to open the household.'
                  : 'Sign in with the shared email and password.',
              style: TextStyle(
                fontSize: 12.5,
                height: 1.45,
                color: context.palette.muted,
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              key: const Key('cloud-email'),
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              autofillHints: const [AutofillHints.email],
              decoration: const InputDecoration(
                labelText: 'Email',
                hintText: 'you@example.com',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('cloud-password'),
              controller: _password,
              obscureText: !_showPassword,
              autofillHints: const [AutofillHints.password],
              decoration: InputDecoration(
                labelText: 'Password',
                hintText: 'At least 6 characters',
                suffixIcon: IconButton(
                  tooltip: _showPassword ? 'Hide password' : 'Show password',
                  icon: Icon(
                    _showPassword ? Icons.visibility_off : Icons.visibility,
                    color: context.palette.muted,
                  ),
                  onPressed: () =>
                      setState(() => _showPassword = !_showPassword),
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.4,
                  color: context.palette.expense,
                ),
              ),
            ],
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: _busy
                    ? null
                    : () => setState(() {
                        _createMode = !_createMode;
                        _error = null;
                      }),
                child: Text(
                  _createMode
                      ? 'Already have an account? Sign in'
                      : 'New household? Create an account',
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _busy ? null : () => _submit(_createMode),
          style: FilledButton.styleFrom(minimumSize: const Size(130, 46)),
          child: _busy
              ? SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Theme.of(context).colorScheme.onPrimary,
                  ),
                )
              : Text(_createMode ? 'Create' : 'Sign in'),
        ),
      ],
    );
  }
}

Future<bool?> showCreateHouseholdDialog(BuildContext context, CloudSync cloud) {
  return showDialog<bool>(
    context: context,
    builder: (_) => _CreateHouseholdDialog(cloud: cloud),
  );
}

class _CreateHouseholdDialog extends StatefulWidget {
  const _CreateHouseholdDialog({required this.cloud});

  final CloudSync cloud;

  @override
  State<_CreateHouseholdDialog> createState() => _CreateHouseholdDialogState();
}

class _CreateHouseholdDialogState extends State<_CreateHouseholdDialog> {
  final _name = TextEditingController(text: 'Our household');
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final ok = await widget.cloud.createHousehold(_name.text);
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context, true);
      return;
    }
    setState(() {
      _busy = false;
      _error = widget.cloud.error ?? 'Could not create the household.';
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text(
        'Create a household',
        style: TextStyle(fontWeight: FontWeight.w700),
      ),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'This uploads the ledger on this phone so the other phone can '
              'receive it after accepting your Gmail invite.',
              style: TextStyle(
                fontSize: 12.5,
                height: 1.45,
                color: context.palette.muted,
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              key: const Key('household-name'),
              controller: _name,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Household name'),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: TextStyle(
                  fontSize: 12.5,
                  color: context.palette.expense,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _busy ? null : _create,
          style: FilledButton.styleFrom(minimumSize: const Size(120, 46)),
          child: _busy
              ? SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Theme.of(context).colorScheme.onPrimary,
                  ),
                )
              : const Text('Create'),
        ),
      ],
    );
  }
}

/// Collects an invite email and creates the server-side invitation.
/// Returns the invited email address when stored.
Future<String?> showInviteDialog(BuildContext context, CloudSync cloud) {
  return showDialog<String>(
    context: context,
    builder: (_) => _InviteDialog(cloud: cloud),
  );
}

class _InviteDialog extends StatefulWidget {
  const _InviteDialog({required this.cloud});

  final CloudSync cloud;

  @override
  State<_InviteDialog> createState() => _InviteDialogState();
}

class _InviteDialogState extends State<_InviteDialog> {
  final _email = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final email = _email.text.trim();
    if (!email.contains('@')) {
      setState(() => _error = 'Enter a valid email address.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final id = await widget.cloud.invite(email);
    if (!mounted) return;
    if (id != null) {
      Navigator.pop(context, email);
      return;
    }
    setState(() {
      _busy = false;
      _error = widget.cloud.error ?? 'Could not create the invite.';
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: const Text(
        'Invite by email',
        style: TextStyle(fontWeight: FontWeight.w700),
      ),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Invite this person to your shared household. They will be added '
              'as a Person (by their email) so you can share expenses, and they '
              'can join by signing in with this email and accepting.',
              style: TextStyle(
                fontSize: 12.5,
                height: 1.45,
                color: context.palette.muted,
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              key: const Key('invite-email'),
              controller: _email,
              autofocus: true,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'Their email address',
                hintText: 'partner@gmail.com',
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: TextStyle(
                  fontSize: 12.5,
                  color: context.palette.expense,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _busy ? null : _send,
          style: FilledButton.styleFrom(minimumSize: const Size(130, 46)),
          child: _busy
              ? SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Theme.of(context).colorScheme.onPrimary,
                  ),
                )
              : const Text('Send invite'),
        ),
      ],
    );
  }
}

Future<void> openInviteInGmail(
  BuildContext context,
  AppState state,
  String email,
) async {
  final cloud = state.cloud;
  final config = cloud?.config;
  if (cloud == null || config == null) return;

  final body = buildInviteMessage(
    household: cloud.household?.name ?? 'our household',
    url: config.url,
    key: config.key,
    email: email,
  );
  const subject = 'Join our FinBud ledger';
  final uri = Uri(
    scheme: 'mailto',
    path: email,
    queryParameters: {'subject': subject, 'body': body},
  );

  var opened = false;
  try {
    opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    opened = false;
  }
  if (!context.mounted) return;

  if (opened) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Gmail opened with the invite message')),
    );
    return;
  }

  await showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text(
        'Invite message',
        style: TextStyle(fontWeight: FontWeight.w700),
      ),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: SelectableText(
            body,
            style: const TextStyle(fontSize: 12.5, height: 1.5),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: body));
            if (!dialogContext.mounted) return;
            Navigator.pop(dialogContext);
            if (!context.mounted) return;
            ScaffoldMessenger.of(context)
                .showSnackBar(const SnackBar(content: Text('Invite copied')));
          },
          child: const Text('Copy'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Done'),
        ),
      ],
    ),
  );
}

String buildInviteMessage({
  required String household,
  required String url,
  required String key,
  required String email,
}) {
  return '''
Hi,

I am sharing our family ledger with you. It is the FinBud app, and we both see the same entries once you join "$household".

1. Install the FinBud app on your phone.
2. Open Settings -> Shared household -> Connect Supabase.
3. Paste these project details:
   Project URL: $url
   Anon / publishable key: $key
4. Tap "Sign in with Gmail" and use this address: $email
   Supabase will email you a six-digit code. Enter it in the app.
5. Your invite for "$household" will appear. Tap Accept and the ledger syncs.

The key above is the public anon key; it is safe to share and only works through the app's row-level security rules.
''';
}
