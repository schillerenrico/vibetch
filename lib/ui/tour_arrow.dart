import 'package:material_ui/material_ui.dart';

/// Stellen der App, auf die Vibi zeigt.
enum TourTarget { open, zoom, tools }

/// Lage der Stelle im Fenster. Sie steht erst nach dem Layout fest, deshalb wird
/// sie beim Zeichnen gelesen.
Rect? _place(GlobalKey key) {
  final box = key.currentContext?.findRenderObject();
  return box is RenderBox && box.hasSize
      ? box.localToGlobal(Offset.zero) & box.size
      : null;
}

/// Dunkelt alles bis auf die gezeigte Stelle ab.
class TourDimPainter extends CustomPainter {
  final GlobalKey target;
  const TourDimPainter(this.target);

  @override
  void paint(Canvas canvas, Size size) {
    final dimmed = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size);
    if (_place(target) case final at?) {
      dimmed.addRRect(
        RRect.fromRectAndRadius(at, Radius.circular(at.shortestSide / 2)),
      );
    }
    canvas.drawPath(dimmed, Paint()..color = const Color(0xD9000000));
  }

  @override
  bool shouldRepaint(TourDimPainter old) => true;
}

/// Geschwungener Pfeil zur gezeigten Stelle.
class TourArrowPainter extends CustomPainter {
  final TourTarget kind;
  final GlobalKey target;

  /// Wie weit der Pfeil schon gezeichnet ist.
  final Animation<double> progress;
  TourArrowPainter(this.kind, this.target, this.progress)
    : super(repaint: progress);

  @override
  void paint(Canvas canvas, Size size) {
    final at = _place(target);
    if (at != null && progress.value > 0) _arrow(canvas, at);
  }

  /// Anfang, Biegung und Spitze.
  (Offset, Offset, Offset) _curve(Rect at) {
    switch (kind) {
      case TourTarget.open:
        final tip = at.bottomCenter + const Offset(10, 20);
        return (tip + const Offset(80, 66), tip + const Offset(14, 62), tip);
      case TourTarget.zoom:
        final tip = at.centerLeft - const Offset(18, 0);
        return (tip + const Offset(-76, -46), tip + const Offset(-64, -2), tip);
      case TourTarget.tools:
        if (at.top < 110) {
          // Darüber ist kein Platz, dann von links.
          final tip = at.centerLeft - const Offset(18, 0);
          return (
            tip + const Offset(-66, -46),
            tip + const Offset(-54, -2),
            tip,
          );
        }
        final tip = at.topCenter - const Offset(0, 20);
        return (tip + const Offset(-66, -76), tip + const Offset(4, -68), tip);
    }
  }

  void _arrow(Canvas canvas, Rect at) {
    final (start, bend, tip) = _curve(at);
    Offset point(double t) =>
        Offset.lerp(Offset.lerp(start, bend, t), Offset.lerp(bend, tip, t), t)!;
    final paint = Paint()..color = Colors.white;
    // Wie mit einem dicken Stift: am Anfang dünner, dicht an dicht getupft.
    void draw(Offset Function(double) line, double until, double a, double b) {
      const steps = 90;
      for (var i = 0; i <= steps * until; i++) {
        final t = i / steps;
        canvas.drawCircle(line(t), a + (b - a) * t, paint);
      }
    }

    // Erst der Bogen, dann die beiden Striche der Spitze.
    draw(point, (progress.value / 0.75).clamp(0, 1), 2, 3.4);
    final head = ((progress.value - 0.75) / 0.25).clamp(0.0, 1.0);
    if (head == 0) return;
    final back = (point(0.9) - tip).direction;
    for (final side in const [-1.0, 1.0]) {
      final wing = tip + Offset.fromDirection(back + side * 0.72, 21);
      final middle = tip + Offset.fromDirection(back + side * 0.5, 11);
      draw(
        (t) => Offset.lerp(
          Offset.lerp(tip, middle, t),
          Offset.lerp(middle, wing, t),
          t,
        )!,
        head,
        3.4,
        2.9,
      );
    }
  }

  @override
  bool shouldRepaint(TourArrowPainter old) => true;
}
