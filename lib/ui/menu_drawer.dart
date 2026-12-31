import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Menü, das wie in Vibist von links hereingleitet.
class MenuDrawer extends StatelessWidget {
  /// `null`, solange es gerade nicht geht.
  final VoidCallback? onOpen;
  final VoidCallback? onRecent;
  final VoidCallback? onSave;
  final VoidCallback? onSaveAs;
  final VoidCallback onSettings;
  const MenuDrawer({
    super.key,
    required this.onOpen,
    required this.onRecent,
    required this.onSave,
    required this.onSaveAs,
    required this.onSettings,
  });

  @override
  Widget build(BuildContext context) => Drawer(
    backgroundColor: Palette.panel,
    // „Speichern unter“ samt Tasten passt so in eine Zeile.
    width: 304,
    child: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          _entry(Icons.folder_open_rounded, 'Bild öffnen', 'Strg+O', onOpen),
          _entry(Icons.history_rounded, 'Zuletzt geöffnet', null, onRecent),
          _line,
          _entry(Icons.save_outlined, 'Speichern', 'Strg+S', onSave),
          // In der Galerie entsteht ohnehin jedes Mal ein neues Bild.
          if (hasKeyboard)
            _entry(
              Icons.save_as_outlined,
              'Speichern unter',
              'Strg+Shift+S',
              onSaveAs,
            ),
          _line,
          _entry(settingsIcon, 'Einstellungen', null, onSettings),
        ],
      ),
    ),
  );

  static const _line = Divider(
    height: 17,
    indent: 12,
    endIndent: 12,
    color: Palette.line,
  );

  Widget _entry(
    IconData icon,
    String label,
    String? key,
    VoidCallback? onTap,
  ) => Semantics(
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
              if (key != null && hasKeyboard)
                Text(key, style: textStyle(13, color: Palette.muted)),
            ],
          ),
        ),
      ),
    ),
  );
}
