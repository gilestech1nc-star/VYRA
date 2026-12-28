import 'package:flutter/material.dart';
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

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text('Appearance', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          Text('Choose how VYRA looks on your device.', style: TextStyle(color: colors.onSurfaceVariant)),
          const SizedBox(height: 18),
          ValueListenableBuilder<ThemeMode>(
            valueListenable: VyraThemeController.mode,
            builder: (context, selected, _) => Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: ThemeMode.values.map((mode) => RadioListTile<ThemeMode>(
                    value: mode,
                    groupValue: selected,
                    onChanged: (value) {
                      if (value != null) VyraThemeController.setMode(value);
                    },
                    secondary: Icon(_icon(mode)),
                    title: Text(_label(mode), style: const TextStyle(fontWeight: FontWeight.w700)),
                    contentPadding: EdgeInsets.zero,
                  )).toList(),
                ),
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
        ],
      ),
    );
  }
}
