import 'package:material_ui/material_ui.dart';

import 'floating_panel.dart';

/// Farbwähler: oben Sättigung und Helligkeit, darunter die aktive Farbe und
/// der Farbton.
class ColorPicker extends StatelessWidget {
  final HSVColor color;
  final ValueChanged<HSVColor> onChanged;

  final double width;

  /// Höhe des Farbfelds.
  final double shadeHeight;
  const ColorPicker({
    super.key,
    required this.color,
    required this.onChanged,
    this.width = 350,
    this.shadeHeight = 180,
  });

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    child: Row(
      children: [
        const PanelGrip(),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 14, right: 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: shadeHeight,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: _DragArea(
                      key: const ValueKey('shade'),
                      onChanged: (at) => onChanged(
                        color.withSaturation(at.dx).withValue(1 - at.dy),
                      ),
                      painter: _ShadePainter(color),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(
                    children: [
                      Container(
                        key: const ValueKey('preview'),
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: color.toColor(),
                          border: Border.all(color: Colors.white, width: 2),
                        ),
                      ),
                      const SizedBox(width: 24),
                      Expanded(
                        child: SizedBox(
                          height: 32,
                          child: _DragArea(
                            key: const ValueKey('hue'),
                            // 360 wäre wieder Rot am Anfang, der Punkt spränge
                            // zurück.
                            onChanged: (at) =>
                                onChanged(color.withHue(at.dx * 359.9)),
                            painter: _HuePainter(color.hue),
                          ),
                        ),
                      ),
                      // So schließt der Punkt ganz rechts mit dem Farbfeld ab.
                      const SizedBox(width: 12),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

/// Meldet beim Drücken und Ziehen die Stelle von (0, 0) bis (1, 1).
class _DragArea extends StatelessWidget {
  final ValueChanged<Offset> onChanged;
  final CustomPainter painter;
  const _DragArea({super.key, required this.onChanged, required this.painter});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      void report(Offset p) => onChanged(
        Offset(
          (p.dx / box.maxWidth).clamp(0, 1),
          (p.dy / box.maxHeight).clamp(0, 1),
        ),
      );
      // Reagiert sofort; Gesten warten beim Finger erst ein Stück Weg ab.
      return Listener(
        onPointerDown: (event) => report(event.localPosition),
        onPointerMove: (event) => report(event.localPosition),
        // Hält das Ziehen vom Fenster fern, das sich sonst mitbewegt.
        child: GestureDetector(
          onPanUpdate: (_) {},
          child: CustomPaint(size: Size.infinite, painter: painter),
        ),
      );
    },
  );
}

final _ring = Paint()
  ..style = PaintingStyle.stroke
  ..strokeWidth = 2
  ..color = Colors.white;

class _ShadePainter extends CustomPainter {
  final HSVColor color;
  const _ShadePainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final full = HSVColor.fromAHSV(1, color.hue, 1, 1).toColor();
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(colors: [Colors.white, full])
            .createShader(rect),
    );
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x00000000), Color(0xFF000000)],
        ).createShader(rect),
    );
    canvas.clipRect(rect);
    final at = Offset(
      color.saturation * size.width,
      (1 - color.value) * size.height,
    );
    // Der dunkle Rand hält den Ring auch auf Weiß sichtbar.
    canvas.drawCircle(
      at,
      10,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..color = Colors.black38,
    );
    canvas.drawCircle(at, 10, _ring);
  }

  @override
  bool shouldRepaint(_ShadePainter old) => old.color != color;
}

class _HuePainter extends CustomPainter {
  final double hue;
  const _HuePainter(this.hue);

  @override
  void paint(Canvas canvas, Size size) {
    final bar = Rect.fromLTWH(0, size.height / 2 - 4, size.width, 8);
    canvas.drawRRect(
      RRect.fromRectAndRadius(bar, const Radius.circular(4)),
      Paint()
        ..shader = LinearGradient(
          colors: [
            for (var h = 0; h <= 360; h += 60)
              HSVColor.fromAHSV(1, h % 360, 1, 1).toColor(),
          ],
        ).createShader(bar),
    );
    final at = Offset(hue / 360 * size.width, size.height / 2);
    canvas.drawCircle(
      at,
      11,
      Paint()..color = HSVColor.fromAHSV(1, hue, 1, 1).toColor(),
    );
    canvas.drawCircle(at, 11, _ring);
  }

  @override
  bool shouldRepaint(_HuePainter old) => old.hue != hue;
}
