import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../theme_service.dart';

class SettingsPage extends StatefulWidget {
  final bool showScaffold;
  const SettingsPage({super.key, this.showScaffold = true});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {

  @override
  Widget build(BuildContext context) {
    final themeService = Provider.of<ThemeService>(context);

    final content = ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text("Appearance", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.blue)),
        const SizedBox(height: 12),
        Center(
          child: SegmentedButton<ThemeMode>(
            segments: const [
              ButtonSegment<ThemeMode>(
                value: ThemeMode.system,
                label: Text('System'),
                icon: Icon(Icons.settings_brightness),
              ),
              ButtonSegment<ThemeMode>(
                value: ThemeMode.light,
                label: Text('Light'),
                icon: Icon(Icons.light_mode),
              ),
              ButtonSegment<ThemeMode>(
                value: ThemeMode.dark,
                label: Text('Dark'),
                icon: Icon(Icons.dark_mode),
              ),
            ],
            selected: <ThemeMode>{themeService.themeMode},
            onSelectionChanged: (Set<ThemeMode> newSelection) {
              if (newSelection.isNotEmpty) {
                themeService.setThemeMode(newSelection.first);
              }
            },
            style: SegmentedButton.styleFrom(
              foregroundColor: Colors.blueGrey.shade800,
              selectedForegroundColor: Colors.white,
              selectedBackgroundColor: Theme.of(context).colorScheme.primary,
            ),
          ),
        ),
      ],
    );

    if (widget.showScaffold) {
      return Scaffold(
        appBar: AppBar(title: const Text("Settings")),
        body: content,
      );
    } else {
      return content;
    }
  }
}
