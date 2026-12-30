import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../state/ledger_scope.dart';
import '../theme/app_theme.dart';

class QuickSetupScreen extends StatefulWidget {
  const QuickSetupScreen({super.key, required this.isNewUser});

  final bool isNewUser;

  @override
  State<QuickSetupScreen> createState() => _QuickSetupScreenState();
}

class _QuickSetupScreenState extends State<QuickSetupScreen> {
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();

  late String _currency;
  String? _photoPath;
  bool _appLock = false;
  bool _busy = false;
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      final state = LedgerScope.of(context);
      _currency = state.currencyCode;
      _photoPath = state.profilePhotoPath;
      _nameController.text =
          state.profileName ??
          (state.cloud?.email?.split('@').first ?? '');
      _phoneController.text = state.profilePhone ?? '';
      _initialized = true;
    }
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
                leading: Icon(Icons.delete_outline, color: context.palette.expense),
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

  Future<void> _submit({required bool skipped}) async {
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    await LedgerScope.of(context).completeQuickSetup(
      currencyCode: _currency,
      enableAppLock: _appLock,
      displayName: _nameController.text,
      phone: _phoneController.text,
      photoPath: _photoPath,
      skipped: skipped,
    );
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final hasPhoto = _photoPath != null && File(_photoPath!).existsSync();

    return Scaffold(
      backgroundColor: palette.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Quick setup',
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Set up your profile, currency, and security. You can update these anytime in Settings.',
                    style: TextStyle(color: palette.muted),
                  ),
                  const SizedBox(height: 24),
                  Center(
                    child: Stack(
                      children: [
                        InkWell(
                          onTap: _busy ? null : _showPhotoOptions,
                          customBorder: const CircleBorder(),
                          child: CircleAvatar(
                            radius: 44,
                            backgroundColor: palette.primarySoft,
                            backgroundImage:
                                hasPhoto ? FileImage(File(_photoPath!)) : null,
                            child: hasPhoto
                                ? null
                                : Icon(
                                    Icons.person_rounded,
                                    size: 42,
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
                              onTap: _busy ? null : _showPhotoOptions,
                              child: Padding(
                                padding: const EdgeInsets.all(7),
                                child: Icon(
                                  Icons.camera_alt_rounded,
                                  size: 16,
                                  color: Theme.of(context).colorScheme.onPrimary,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Center(
                    child: TextButton(
                      onPressed: _busy ? null : _showPhotoOptions,
                      child: Text(hasPhoto ? 'Change photo' : 'Add profile photo'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _nameController,
                    textInputAction: TextInputAction.next,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Display name',
                      hintText: 'e.g. Sriram',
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
                      hintText: 'e.g. +91 98765 43210',
                      prefixIcon: Icon(Icons.phone_outlined),
                    ),
                  ),
                  const SizedBox(height: 22),
                  Text('Currency', style: Theme.of(context).textTheme.titleSmall),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (final item in const [
                        ('CAD', r'CAD $'),
                        ('USD', r'USD $'),
                        ('INR', 'INR ₹'),
                      ])
                        ChoiceChip(
                          label: Text(item.$2),
                          selected: _currency == item.$1,
                          onSelected: (_) => setState(() => _currency = item.$1),
                          selectedColor: palette.primarySoft,
                          side: BorderSide(
                            color: _currency == item.$1
                                ? palette.primary
                                : palette.line,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: palette.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: palette.line),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'App lock',
                                style: TextStyle(fontWeight: FontWeight.w600),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Require device PIN or biometric',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: palette.muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Switch.adaptive(
                          value: _appLock,
                          onChanged: (v) => setState(() => _appLock = v),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _busy ? null : () => _submit(skipped: false),
                      child: const Text('Continue'),
                    ),
                  ),
                  if (!widget.isNewUser) ...[
                    const SizedBox(height: 8),
                    Center(
                      child: TextButton(
                        onPressed: _busy ? null : () => _submit(skipped: true),
                        child: const Text('Skip for now'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
