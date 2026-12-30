import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Stellen der App, auf die Vibi zeigt.
enum TourTarget { menu, zoom, tools }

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
    if (at != null && progress.value > 0) _arrow(canvas, at, size);
  }

  /// Anfang, Biegung und Spitze.
  (Offset, Offset, Offset) _curve(Rect at, Size size) {
    switch (kind) {
      case TourTarget.menu:
        final tip = at.bottomCenter + const Offset(10, 20);
        return (tip + const Offset(80, 66), tip + const Offset(14, 62), tip);
      case TourTarget.zoom:
        return _fromAbove(at, size);
      case TourTarget.tools:
        if (at.width > at.height) {
          if (at.center.dy < size.height / 2) {
            // Leiste oben: von unten, im Querformat ist nur daneben Platz.
            if (size.height < 520) return _fromRight(at);
            final tip = at.bottomRight + Offset(-at.width / 4, 16);
            return (tip + const Offset(62, 48), tip + const Offset(2, 44), tip);
          }
          // Im Querformat sitzt die Blase direkt darüber.
          return size.width < 600 || size.height >= 520
              ? _fromAbove(at, size)
              : _fromRight(at);
        }
        final isLeft = at.center.dx < size.width / 2;
        final isNarrow = size.width < 600;
        if (at.top < 110 && isNarrow) {
          // In der Ecke zum obersten Knopf, darunter sitzt die Blase.
          final side = isLeft ? 1.0 : -1.0;
          final tip = Offset(isLeft ? at.right : at.left, at.top + 28);
          return (
            tip + Offset(side * 84, -34),
            tip + Offset(side * 72, 2),
            tip + Offset(side * 18, 0),
          );
        }
        if (at.top < 110) {
          // Darüber ist kein Platz, dann von der Seite.
          if (isLeft) return _fromRight(at);
          final tip = at.centerLeft - const Offset(18, 0);
          return (
            tip + const Offset(-66, -46),
            tip + const Offset(-54, -2),
            tip,
          );
        }
        final tip = at.topCenter - const Offset(0, 20);
        final side = isLeft ? 1.0 : -1.0;
        return (
          tip + Offset(side * (isNarrow ? 42 : 66), -76),
          tip + Offset(side * -4, -68),
          tip,
        );
    }
  }

  static (Offset, Offset, Offset) _fromRight(Rect at) {
    final tip = at.centerRight + const Offset(18, 0);
    return (tip + const Offset(66, -34), tip + const Offset(54, 2), tip);
  }

  /// Zu Leisten am unteren Rand. Auf schmalen Displays steht links Vibi, dann
  /// kommt der Pfeil von rechts.
  (Offset, Offset, Offset) _fromAbove(Rect at, Size size) {
    final side = size.width < 600 ? 1.0 : -1.0;
    // Der Bogen von rechts bleibt im Bild.
    final tip = Offset(
      math.min(at.right - at.width / 4, size.width - 86),
      at.top - 16,
    );
    return (tip + Offset(side * 62, -50), tip + Offset(side * 2, -46), tip);
  }

  void _arrow(Canvas canvas, Rect at, Size size) {
    final (start, bend, tip) = _curve(at, size);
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
