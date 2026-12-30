import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Menü, das wie in Vibist von links hereingleitet.
class MenuDrawer extends StatelessWidget {
  /// `null`, solange noch ein Dateivorgang läuft.
  final VoidCallback? onOpen;
  final VoidCallback? onSave;
  const MenuDrawer({super.key, required this.onOpen, required this.onSave});

  @override
  Widget build(BuildContext context) => Drawer(
    backgroundColor: Palette.panel,
    width: 290,
    child: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          _entry(Icons.folder_open_rounded, 'Bild öffnen', 'Strg+O', onOpen),
          _entry(Icons.save_outlined, 'Speichern', 'Strg+S', onSave),
        ],
      ),
    ),
  );

  Widget _entry(IconData icon, String label, String key, VoidCallback? onTap) =>
      Semantics(
        button: true,
        enabled: onTap != null,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Opacity(
            opacity: onTap == null ? 0.4 : 1,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
              child: Row(
                spacing: 12,
                children: [
                  Icon(icon, size: 22, color: Palette.accent),
                  Expanded(child: Text(label, style: textStyle(16))),
                  if (hasKeyboard)
                    Text(key, style: textStyle(13, color: Palette.muted)),
                ],
              ),
            ),
          ),
        ),
      );
}
