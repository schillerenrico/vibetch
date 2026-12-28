import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Fragt mitten im Fenster, was mit ungespeicherten Strichen geschieht: true
/// speichert, false verwirft, null (Esc oder daneben geklickt) bricht ab.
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
      constraints: const BoxConstraints(maxWidth: 360),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Zeichnung nicht gespeichert',
              textAlign: TextAlign.center,
              style: textStyle(20, weight: 900),
            ),
            const SizedBox(height: 22),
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
