import 'dart:math' as math;

import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:material_ui/material_ui.dart';

import '../drawing/view_transform.dart';

/// Rahmen beim Zuschneiden: Alles außerhalb ist abgedunkelt. Liegt unter der
/// Bedienung, darüber gehören [CropHandles]. Eingaben gehen an das Bild, außer
/// an den Ecken.
class CropFrame extends StatelessWidget {
  final ViewTransform view;
  const CropFrame({super.key, required this.view});

  @override
  Widget build(BuildContext context) => _AtCorners(
    view: view,
    painter: _FramePainter.new,
    // Sonst bewegte das Ziehen einer Ecke auch das Bild.
    corner: (_, _) => const AbsorbPointer(child: SizedBox.expand()),
  );
}

/// Die Winkel an den Ecken des Rahmens. Sie liegen auch über Leiste und
/// Knöpfen: Ziehen bewegt die Ecke, ein Klick geht an das, was darunter liegt.
class CropHandles extends StatelessWidget {
  final ViewTransform view;
  const CropHandles({super.key, required this.view});

  @override
  Widget build(BuildContext context) => _AtCorners(
    view: view,
    painter: _CornerPainter.new,
    corner: (left, top) => _Handle(
      key: ValueKey(
        'crop-${top ? 'top' : 'bottom'}-${left ? 'left' : 'right'}',
      ),
      view: view,
      left: left,
      top: top,
    ),
  );
}

/// Zeichnung über die ganze Fläche und je ein Feld um jede Ecke des Rahmens,
/// groß genug für einen Finger.
class _AtCorners extends StatelessWidget {
  static const _size = 52.0;
  final ViewTransform view;
  final CustomPainter Function(Rect crop) painter;
  final Widget Function(bool left, bool top) corner;
  const _AtCorners({
    required this.view,
    required this.painter,
    required this.corner,
  });

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: view,
    builder: (context, _) {
      final crop = view.crop;
      if (crop == null) return const SizedBox();
      return Stack(
        fit: StackFit.expand,
        children: [
          IgnorePointer(child: CustomPaint(painter: painter(crop))),
          for (final top in const [true, false])
            for (final left in const [true, false])
              Positioned.fromRect(
                rect: Rect.fromCenter(
                  center: _corner(crop, left: left, top: top),
                  width: _size,
                  height: _size,
                ),
                child: corner(left, top),
              ),
        ],
      );
    },
  );
}

Offset _corner(Rect crop, {required bool left, required bool top}) =>
    Offset(left ? crop.left : crop.right, top ? crop.top : crop.bottom);

class _Handle extends StatefulWidget {
  final ViewTransform view;
  final bool left;
  final bool top;
  const _Handle({
    super.key,
    required this.view,
    required this.left,
    required this.top,
  });

  @override
  State<_Handle> createState() => _HandleState();
}

class _HandleState extends State<_Handle> {
  /// Wohin die Ecke soll; am Anschlag bleibt sie dahinter zurück.
  Offset _wanted = Offset.zero;

  @override
  Widget build(BuildContext context) => MouseRegion(
    opaque: false,
    hitTestBehavior: HitTestBehavior.translucent,
    cursor: widget.left == widget.top
        ? SystemMouseCursors.resizeUpLeftDownRight
        : SystemMouseCursors.resizeUpRightDownLeft,
    child: GestureDetector(
      behavior: HitTestBehavior.translucent,
      dragStartBehavior: DragStartBehavior.down,
      onPanStart: (_) => _wanted = _corner(
        widget.view.crop!,
        left: widget.left,
        top: widget.top,
      ),
      onPanUpdate: (details) {
        // Eine Taste kann das Zuschneiden mitten im Ziehen beenden.
        if (widget.view.crop == null) return;
        _wanted += details.delta;
        widget.view.moveCrop(left: widget.left, top: widget.top, to: _wanted);
      },
    ),
  );
}

class _FramePainter extends CustomPainter {
  final Rect crop;
  const _FramePainter(this.crop);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(Offset.zero & size)
        ..addRect(crop),
      Paint()..color = Colors.black.withValues(alpha: 0.65),
    );
    // Die dunkle Kontur hebt ihn auch von einem weißen Bild ab.
    final line = Paint()..style = PaintingStyle.stroke;
    canvas
      ..drawRect(
        crop,
        line
          ..color = Colors.black54
          ..strokeWidth = 3,
      )
      ..drawRect(
        crop.inflate(0.75),
        line
          ..color = Colors.white
          ..strokeWidth = 1.5,
      );
  }

  @override
  bool shouldRepaint(_FramePainter old) => old.crop != crop;
}

class _CornerPainter extends CustomPainter {
  final Rect crop;
  const _CornerPainter(this.crop);

  @override
  void paint(Canvas canvas, Size size) {
    // Die Winkel liegen außen an, vom Ausschnitt verdecken sie fast nichts.
    final outer = crop.inflate(2);
    final length = math.min(24.0, crop.shortestSide / 3 + 2);
    final corners = Path();
    for (final (corner, x, y) in [
      (outer.topLeft, 1, 1),
      (outer.topRight, -1, 1),
      (outer.bottomLeft, 1, -1),
      (outer.bottomRight, -1, -1),
    ]) {
      corners
        ..moveTo(corner.dx + x * length, corner.dy)
        ..lineTo(corner.dx, corner.dy)
        ..lineTo(corner.dx, corner.dy + y * length);
    }
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.square;
    canvas
      ..drawPath(
        corners,
        line
          ..color = Colors.black54
          ..strokeWidth = 7,
      )
      ..drawPath(
        corners,
        line
          ..color = Colors.white
          ..strokeWidth = 4,
      );
  }

  @override
  bool shouldRepaint(_CornerPainter old) => old.crop != crop;
}
