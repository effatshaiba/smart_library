import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/app_settings_provider.dart';

/// Reusable AppBar/Header button that toggles app-wide Dark Mode.
class DarkModeToggleButton extends StatelessWidget {
  final bool outlined;

  const DarkModeToggleButton({super.key, this.outlined = false});

  @override
  Widget build(BuildContext context) {
    final settings = Provider.of<AppSettingsProvider>(context);
    final isDark = settings.isDarkMode;

    final icon = Icon(
      isDark ? Icons.wb_sunny_rounded : Icons.nightlight_round,
      size: outlined ? 20 : 22,
      color: isDark ? Colors.amber : const Color(0xFF64748B),
    );

    if (outlined) {
      return IconButton(
        tooltip: isDark ? 'Switch to Light Mode' : 'Switch to Dark Mode',
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(),
        icon: Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isDark ? Colors.grey.shade700 : Colors.grey.shade300,
            ),
          ),
          child: icon,
        ),
        onPressed: settings.toggleDarkMode,
      );
    }

    return IconButton(
      tooltip: isDark ? 'Switch to Light Mode' : 'Switch to Dark Mode',
      icon: icon,
      onPressed: settings.toggleDarkMode,
    );
  }
}
