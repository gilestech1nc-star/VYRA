import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../app/theme/vyra_theme_controller.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  String _label(ThemeMode mode) => switch (mode) {
    ThemeMode.light => 'Light',
    ThemeMode.dark => 'Dark',
    ThemeMode.system => 'Follow device settings',
  };

  IconData _icon(ThemeMode mode) => switch (mode) {
    ThemeMode.light => Icons.light_mode_rounded,
    ThemeMode.dark => Icons.dark_mode_rounded,
    ThemeMode.system => Icons.brightness_auto_rounded,
  };

  Future<void> _signOut(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Sign out of VYRA?'),
        content: const Text('You can sign in again whenever you return.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Sign out')),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await Supabase.instance.client.auth.signOut();
      if (context.mounted) Navigator.of(context).popUntil((route) => route.isFirst);
    } catch (_) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not sign out. Check your connection and try again.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        Text('Appearance', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
        const SizedBox(height: 8),
        Text('Choose how VYRA looks on your device.', style: TextStyle(color: colors.onSurfaceVariant)),
        const SizedBox(height: 18),
        ValueListenableBuilder<ThemeMode>(
          valueListenable: VyraThemeController.mode,
          builder: (context, selected, _) => Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(children: ThemeMode.values.map((mode) => RadioListTile<ThemeMode>(
                value: mode,
                groupValue: selected,
                onChanged: (value) { if (value != null) VyraThemeController.setMode(value); },
                secondary: Icon(_icon(mode)),
                title: Text(_label(mode), style: const TextStyle(fontWeight: FontWeight.w700)),
                contentPadding: EdgeInsets.zero,
              )).toList()),
            ),
          ),
        ),
        const SizedBox(height: 24),
        Text('Your VYRA experience', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
        const SizedBox(height: 8),
        const ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.shield_outlined),
          title: Text('Privacy and safety'),
          subtitle: Text('Privacy and community safety controls are being prepared.'),
        ),
        const ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.info_outline_rounded),
          title: Text('About VYRA'),
          subtitle: Text('A social, learning and creator platform by Giles Tech.'),
        ),
        const SizedBox(height: 24),
        const Divider(),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.logout_rounded, color: colors.error),
          title: Text('Sign out', style: TextStyle(color: colors.error, fontWeight: FontWeight.w700)),
          subtitle: const Text('Sign out of this VYRA account on this device.'),
          onTap: () => _signOut(context),
        ),
      ]),
    );
  }
}
