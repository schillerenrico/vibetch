import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Überschrift eines Dialogs mit dem X ganz rechts.
class DialogTitle extends StatelessWidget {
  final String text;
  final double size;
  const DialogTitle(this.text, {super.key, this.size = 26});

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: Text(text, style: textStyle(size, weight: 800))),
      // Das X selbst schließt rechts mit den Bedienelementen ab.
      Transform.translate(
        offset: const Offset(11, 0),
        child: IconButton(
          tooltip: 'Schließen',
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.close, size: 24),
          color: Colors.white70,
          style: IconButton.styleFrom(
            fixedSize: const Size.square(40),
            padding: EdgeInsets.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ),
      ),
    ],
  );
}
