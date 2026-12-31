import 'package:material_ui/material_ui.dart';

import 'dialog_title.dart';
import 'theme.dart';

/// Fragt mitten im Fenster, was mit ungespeicherten Strichen geschieht: true
/// speichert, false verwirft, null (X, Esc oder daneben geklickt) bricht ab.
Future<bool?> askToSave(BuildContext context) => showDialog<bool>(
  context: context,
  barrierColor: const Color(0xD0000000),
  animationStyle: const AnimationStyle(
    duration: Duration(milliseconds: 100),
    reverseDuration: Duration(milliseconds: 80),
  ),
  builder: (context) => Dialog(
    backgroundColor: Palette.panel,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 400),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 18, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const DialogTitle('Nicht gespeichert', size: 22),
            const SizedBox(height: 8),
            Text(
              'Ohne Speichern gehen die Änderungen an deinem Bild verloren.',
              style: textStyle(14, color: Colors.white70),
            ),
            const SizedBox(height: 24),
            Row(
              spacing: 12,
              children: [
                Expanded(
                  child: _choice(context, 'Verwerfen', Palette.surface, false),
                ),
                Expanded(
                  child: _choice(context, 'Speichern', Palette.accent, true),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  ),
);

Widget _choice(BuildContext context, String label, Color color, bool save) {
  final text = save ? Palette.background : Palette.text;
  return FilledButton(
    autofocus: save,
    onPressed: () => Navigator.of(context).pop(save),
    style: FilledButton.styleFrom(
      backgroundColor: color,
      foregroundColor: text,
      minimumSize: const Size.fromHeight(46),
    ),
    child: Text(label, style: textStyle(15, weight: 800, color: text)),
  );
}
