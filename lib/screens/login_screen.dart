import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../cloud/cloud_sync.dart';
import '../state/ledger_scope.dart';
import '../theme/app_theme.dart';

/// Full-screen gate shown when a shared household is configured but no one is
/// signed in yet. Once sign-in succeeds the app swaps this for the main shell.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _newPassword = TextEditingController();
  final _confirmPassword = TextEditingController();

  bool _busy = false;
  bool _createMode = false;
  String? _error;
  bool _showPassword = false;
  bool _showNewPassword = false;
  bool _showConfirmPassword = false;
  // 0 = login/signup, 1 = waiting for email link, 2 = new password
  int _resetStep = 0;
  String _resetEmail = '';


  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _newPassword.dispose();
    _confirmPassword.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    final state = LedgerScope.of(context);
    final cloud = state.cloud;
    if (cloud == null) return;

    setState(() {
      _busy = true;
      _error = null;
    });

    final ok = _createMode
        ? await cloud.signUp(_email.text, _password.text)
        : await cloud.signIn(_email.text, _password.text);

    if (!mounted) return;
    if (ok) {
      if (_createMode) {
        await state.startFreshForUser(email: cloud.email);
        // Auto-create a household so data is stored in the cloud.
        if (cloud.isSignedIn && cloud.household == null) {
          await cloud.createHousehold('My Household');
          await state.uploadLedgerToCloud();
        }
      } else {
        await state.prepareForSignedInUser(email: cloud.email);
      }
      if (!mounted) return;
      if (!mounted) return;
      setState(() => _busy = false);
      return;
    }
    setState(() {
      _busy = false;
      _error =
          cloud.error ??
          (_createMode ? 'Could not create the account.' : 'Sign in failed.');
    });
  }

  Future<void> _startReset() async {
    FocusScope.of(context).unfocus();
    final state = LedgerScope.of(context);
    final cloud = state.cloud;
    if (cloud == null) return;

    final email = _email.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      setState(() => _error = 'Enter your email address first.');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    final ok = await cloud.resetPasswordForEmail(email);
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      _resetEmail = email;
      setState(() => _resetStep = 1);
    } else {
      setState(() => _error = cloud.error ?? 'Could not send reset email.');
    }
  }

  Future<void> _updatePassword() async {
    FocusScope.of(context).unfocus();
    final pw = _newPassword.text;
    final cf = _confirmPassword.text;
    if (pw.length < 6) {
      setState(() => _error = 'Password must be at least 6 characters.');
      return;
    }
    if (pw != cf) {
      setState(() => _error = 'Passwords do not match.');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      await Supabase.instance.client.auth.updateUser(
        UserAttributes(password: pw),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Password updated. Please sign in.')),
      );
      await Supabase.instance.client.auth.signOut();
      if (!mounted) return;
      setState(() {
        _resetStep = 0;
        _resetEmail = '';
        _newPassword.clear();
        _confirmPassword.clear();
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Failed to update password: $e';
      });
    }
  }

  void _cancelReset() {
    setState(() {
      _resetStep = 0;
      _resetEmail = '';
      _newPassword.clear();
      _confirmPassword.clear();
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final cloud = LedgerScope.of(context).cloud;

    return Scaffold(
      backgroundColor: context.palette.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: _resetStep == 0
                  ? _buildLogin(cloud)
                  : _resetStep == 1
                  ? _buildWaiting(cloud)
                  : _buildNewPassword(cloud),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLogin(CloudSync? cloud) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: Image.asset(
              'assets/icon/app_icon.png',
              width: 84,
              height: 84,
              fit: BoxFit.cover,
            ),
          ),
        ),
        const SizedBox(height: 18),
        const Text(
          'FinBud',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.6,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          _createMode
              ? 'Create the shared household account'
              : 'Sign in to your shared household',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13.5, color: context.palette.muted),
        ),
        const SizedBox(height: 28),
        TextField(
          key: const Key('login-email'),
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
          key: const Key('login-password'),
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
              onPressed: () => setState(() => _showPassword = !_showPassword),
            ),
          ),
          onSubmitted: (_) => _busy ? null : _submit(),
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
        const SizedBox(height: 18),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: _busy
              ? SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Theme.of(context).colorScheme.onPrimary,
                  ),
                )
              : Text(_createMode ? 'Create account' : 'Sign in'),
        ),
        const SizedBox(height: 8),
        TextButton(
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
        if (!_createMode) ...[
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: _busy ? null : _startReset,
              child: const Text(
                'Forgot password?',
                style: TextStyle(fontSize: 12.5),
              ),
            ),
          ),
        ],
        if (cloud != null) ...[
          const SizedBox(height: 16),
          Text(
            cloud.config?.host ?? '',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, color: context.palette.muted),
          ),
        ],
      ],
    );
  }

  Widget _buildWaiting(CloudSync? cloud) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'FinBud',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.6,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Check your email',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13.5, color: context.palette.muted),
        ),
        const SizedBox(height: 28),
        Text(
          'We sent a password reset link to $_resetEmail. '
          'Click the link in the email to reset your password. '
          'The link will open this app automatically.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 14,
            height: 1.5,
            color: context.palette.muted,
          ),
        ),
        const SizedBox(height: 24),
        Text(
          'If the link opens a browser instead of this app, '
          'try copying the link and opening it, or check your spam folder.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 12,
            height: 1.5,
            color: context.palette.muted,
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
        const SizedBox(height: 18),
        TextButton(
          onPressed: _busy ? null : _cancelReset,
          child: const Text('Back to sign in'),
        ),
      ],
    );
  }

  Widget _buildNewPassword(CloudSync? cloud) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'FinBud',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.6,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Set a new password',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13.5, color: context.palette.muted),
        ),
        const SizedBox(height: 28),
        TextField(
          controller: _newPassword,
          obscureText: !_showNewPassword,
          autofillHints: const [AutofillHints.newPassword],
          decoration: InputDecoration(
            labelText: 'New password',
            hintText: 'At least 6 characters',
            suffixIcon: IconButton(
              tooltip: _showNewPassword ? 'Hide password' : 'Show password',
              icon: Icon(
                _showNewPassword ? Icons.visibility_off : Icons.visibility,
                color: context.palette.muted,
              ),
              onPressed: () =>
                  setState(() => _showNewPassword = !_showNewPassword),
            ),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _confirmPassword,
          obscureText: !_showConfirmPassword,
          decoration: InputDecoration(
            labelText: 'Confirm password',
            hintText: 'Re-enter password',
            suffixIcon: IconButton(
              tooltip: _showConfirmPassword ? 'Hide password' : 'Show password',
              icon: Icon(
                _showConfirmPassword ? Icons.visibility_off : Icons.visibility,
                color: context.palette.muted,
              ),
              onPressed: () =>
                  setState(() => _showConfirmPassword = !_showConfirmPassword),
            ),
          ),
          onSubmitted: (_) => _busy ? null : _updatePassword(),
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
        const SizedBox(height: 18),
        FilledButton(
          onPressed: _busy ? null : _updatePassword,
          child: _busy
              ? SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Theme.of(context).colorScheme.onPrimary,
                  ),
                )
              : const Text('Update password'),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: _busy ? null : _cancelReset,
          child: const Text('Cancel'),
        ),
      ],
    );
  }
}
