import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme/app_theme.dart';
import '../widgets/common.dart';

const String kPrivacyPolicyUrl = String.fromEnvironment('PRIVACY_POLICY_URL');

class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  Future<void> _openUrl(BuildContext context) async {
    final uri = Uri.tryParse(kPrivacyPolicyUrl);
    if (uri == null || !(uri.isScheme('https') || uri.isScheme('http'))) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Privacy policy URL is not configured.')),
      );
      return;
    }
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open privacy policy link.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Scaffold(
      backgroundColor: p.background,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            Row(
              children: [
                IconButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.arrow_back_rounded),
                  tooltip: 'Back',
                ),
                const SizedBox(width: 4),
                const Expanded(
                  child: Text(
                    'Privacy Policy',
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (kPrivacyPolicyUrl.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.icon(
                    onPressed: () => _openUrl(context),
                    icon: const Icon(Icons.open_in_new_rounded, size: 18),
                    label: const Text('Open online version'),
                  ),
                ),
              ),
            SurfaceCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  _PolicySection(
                    title: 'Overview',
                    body:
                        'FinBud is a household finance tracker. You can use it locally on your device, or optionally sign in to sync a shared household using your configured Supabase project.',
                  ),
                  _PolicySection(
                    title: 'Data FinBud handles',
                    body:
                        'Account email (if you sign in), finance entries, categories, members, bills/reminders, budgets, recurring rules, savings goals, optional profile name/phone/photo, optional receipt images, and app preferences such as currency/theme/notifications.',
                  ),
                  _PolicySection(
                    title: 'Storage',
                    body:
                        'Data is stored locally on your device. If you enable sign-in/sync, selected data is stored in your Supabase project (Auth/Database/Storage) so household members can share it. The app developer does not receive your data unless they operate that Supabase project.',
                  ),
                  _PolicySection(
                    title: 'Permissions',
                    body:
                        'Notifications are used for reminders/digests you enable. Biometric/app-lock uses your device\'s system authentication. Photo/file access is used only when you choose a receipt/profile image or import/export a file. Internet is used for sign-in, sync, password reset links, and optional update checks.',
                  ),
                  _PolicySection(
                    title: 'Sharing & selling',
                    body:
                        'FinBud does not sell personal data. Data is shared only with services needed for features you enable (such as Supabase for sync) and OS services (notifications, biometrics, file/share sheets).',
                  ),
                  _PolicySection(
                    title: 'Deletion & contact',
                    body:
                        'You can erase local data from Settings. If cloud sync is enabled, cloud data is managed in your Supabase project. For privacy requests, contact the app publisher at the support email listed on the store listing or privacy policy URL.',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text(
              kPrivacyPolicyUrl.isEmpty
                  ? 'Publisher note: set PRIVACY_POLICY_URL with --dart-define to show the online policy link in release builds.'
                  : 'Online policy: $kPrivacyPolicyUrl',
              style: TextStyle(fontSize: 12, color: p.muted, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }
}

class _PolicySection extends StatelessWidget {
  const _PolicySection({required this.title, required this.body});
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
          const SizedBox(height: 4),
          Text(body, style: TextStyle(fontSize: 12.5, height: 1.5, color: p.muted)),
        ],
      ),
    );
  }
}
