import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'screens/login_screen.dart';
import 'screens/quick_setup_screen.dart';
import 'screens/shell.dart';
import 'services/app_lock_service.dart';
import 'state/app_state.dart';
import 'state/ledger_scope.dart';
import 'theme/app_theme.dart';

ThemeMode? _themeModeOverride() {
  const value = String.fromEnvironment('FINBUD_THEME_MODE');
  switch (value) {
    case 'dark':
      return ThemeMode.dark;
    case 'light':
      return ThemeMode.light;
    default:
      return null; // use the user's in-app setting
  }
}

class FamilyAccountsApp extends StatefulWidget {
  const FamilyAccountsApp({
    super.key,
    required this.state,
    this.enableAppLock = true,
  });

  final AppState state;
  final bool enableAppLock;

  @override
  State<FamilyAccountsApp> createState() => _FamilyAccountsAppState();
}

class _FamilyAccountsAppState extends State<FamilyAccountsApp>
    with WidgetsBindingObserver {
  bool _passwordRecovery = false;
  final AppLockService _appLock = AppLockService();
  bool _lockChecked = false;
  bool _unlocked = true;
  bool _authenticating = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkAppLock();
    try {
      Supabase.instance.client.auth.onAuthStateChange.listen((data) {
        if (data.event == AuthChangeEvent.passwordRecovery) {
          if (mounted) setState(() => _passwordRecovery = true);
        }
      });
    } catch (_) {
      // Supabase not initialized (offline mode).
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _lockOnBackground();
    } else if (state == AppLifecycleState.resumed) {
      _unlockIfNeeded();
    }
  }

  Future<void> _lockOnBackground() async {
    if (_authenticating || !_lockChecked || !_unlocked) return;
    final enabled = await _appLock.isEnabled();
    if (!mounted || !enabled) return;
    final supported = await _appLock.canAuthenticate();
    if (!mounted || !supported) return;
    setState(() => _unlocked = false);
  }

  Future<void> _unlockIfNeeded() async {
    if (_authenticating || _unlocked || !_lockChecked) return;
    final enabled = await _appLock.isEnabled();
    if (!mounted) return;
    if (!enabled) {
      setState(() => _unlocked = true);
      return;
    }
    final supported = await _appLock.canAuthenticate();
    if (!mounted) return;
    if (!supported) {
      setState(() => _unlocked = true);
      return;
    }
    await _checkAppLock(force: true);
  }

  Future<void> _checkAppLock({bool force = false}) async {
    if (_authenticating) return;
    if (!widget.enableAppLock) {
      if (mounted) {
        setState(() {
          _lockChecked = true;
          _unlocked = true;
        });
      }
      return;
    }
    final enabled = await _appLock.isEnabled();
    if (!mounted) return;
    if (!enabled) {
      setState(() {
        _lockChecked = true;
        _unlocked = true;
      });
      return;
    }
    // Never trap the user on a device with no PIN/biometric configured.
    final supported = await _appLock.canAuthenticate();
    if (!mounted) return;
    if (!supported) {
      setState(() {
        _lockChecked = true;
        _unlocked = true;
      });
      return;
    }
    setState(() {
      _lockChecked = true;
      _unlocked = false;
    });
    _authenticating = true;
    final ok = await _appLock.authenticate();
    _authenticating = false;
    if (!mounted) return;
    setState(() => _unlocked = ok);
  }

  void _clearRecovery() {
    if (mounted) setState(() => _passwordRecovery = false);
  }

  @override
  Widget build(BuildContext context) {
    return LedgerScope(
      state: widget.state,
      child: ListenableBuilder(
        listenable: widget.state,
        builder: (context, _) {
          final cloud = widget.state.cloud;
          final needsLogin =
              cloud != null && cloud.isConfigured && !cloud.isSignedIn;

          final needsQuickSetup = !needsLogin && widget.state.needsQuickSetup;

          final Widget home;
          if (!_lockChecked || widget.state.isLoading) {
            home = const _LoadingScreen(key: ValueKey('loading'));
          } else if (_passwordRecovery) {
            home = _PasswordResetScreen(
              key: const ValueKey('password-reset'),
              onDone: _clearRecovery,
            );
          } else if (needsLogin) {
            home = const LoginScreen(key: ValueKey('login'));
          } else if (needsQuickSetup) {
            home = QuickSetupScreen(
              key: const ValueKey('quick-setup'),
              isNewUser: widget.state.quickSetupIsNewUser,
            );
          } else {
            home = const Shell(key: ValueKey('shell'));
          }

          final showLock =
              _lockChecked &&
              !_unlocked &&
              !_passwordRecovery &&
              !needsLogin &&
              !needsQuickSetup &&
              !widget.state.isLoading;

          return MaterialApp(
            title: 'FinBud',
            debugShowCheckedModeBanner: false,
            theme: buildAppTheme(),
            darkTheme: buildAppTheme(brightness: Brightness.dark),
            // User setting controls appearance; FINBUD_THEME_MODE=dark|light
            // (dart-define) overrides for testing/screenshots.
            themeMode: _themeModeOverride() ?? widget.state.themeMode,
            home: home,
            builder: (context, child) {
              if (!showLock) return child ?? const SizedBox.shrink();
              return Stack(
                children: [
                  child ?? const SizedBox.shrink(),
                  Positioned.fill(
                    child: _LockScreen(
                      onUnlock: () => _checkAppLock(force: true),
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _LockScreen extends StatelessWidget {
  const _LockScreen({required this.onUnlock});

  final Future<void> Function() onUnlock;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Scaffold(
      backgroundColor: palette.background,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.lock_outline_rounded,
                  size: 44,
                  color: palette.primary,
                ),
                const SizedBox(height: 16),
                Text(
                  'FinBud is locked',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  'Use your device PIN, fingerprint, or face unlock to continue.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(color: palette.muted),
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: () => onUnlock(),
                  icon: const Icon(Icons.lock_open_rounded),
                  label: const Text('Unlock'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Shown while the first load (auth restore + ledger download) runs behind
/// the first frame.
class _LoadingScreen extends StatelessWidget {
  const _LoadingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Scaffold(
      backgroundColor: palette.background,
      body: SafeArea(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: Image.asset(
                  'assets/icon/app_icon.png',
                  width: 72,
                  height: 72,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Container(
                    width: 72,
                    height: 72,
                    color: palette.primary,
                    child: Icon(
                      Icons.account_balance_wallet_rounded,
                      size: 36,
                      color: contrastOnColor(palette.primary),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text('FinBud', style: Theme.of(context).textTheme.headlineMedium),
              const SizedBox(height: 6),
              Text(
                'Loading your ledger…',
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(color: palette.muted),
              ),
              const SizedBox(height: 22),
              const CircularProgressIndicator(),
            ],
          ),
        ),
      ),
    );
  }
}

class _PasswordResetScreen extends StatefulWidget {
  const _PasswordResetScreen({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  State<_PasswordResetScreen> createState() => _PasswordResetScreenState();
}

class _PasswordResetScreenState extends State<_PasswordResetScreen> {
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    final pw = _password.text;
    final cf = _confirm.text;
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
      widget.onDone();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Failed to update password: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Scaffold(
      backgroundColor: palette.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Column(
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
                    style: TextStyle(fontSize: 13.5, color: palette.muted),
                  ),
                  const SizedBox(height: 28),
                  TextField(
                    controller: _password,
                    obscureText: true,
                    autofillHints: const [AutofillHints.newPassword],
                    decoration: const InputDecoration(
                      labelText: 'New password',
                      hintText: 'At least 6 characters',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _confirm,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Confirm password',
                      hintText: 'Re-enter password',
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
                        color: palette.expense,
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  FilledButton(
                    onPressed: _busy ? null : _submit,
                    child: _busy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text('Update password'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
