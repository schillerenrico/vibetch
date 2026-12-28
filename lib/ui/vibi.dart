import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Haltung von Vibi. Alle Punkte gelten ab der Mitte der Körperunterkante,
/// Winkel in Bogenmaß.
class VibiPose {
  /// Rechts hält er den Pinsel.
  final Offset leftElbow, leftHand, rightElbow, rightHand;
  final double brushAngle;

  /// Neigung des Körpers.
  final double lean;

  /// Blick zur Seite, 1 ist ganz rechts.
  final double look;

  /// Wie stark die Hand mit dem Pinsel winkt.
  final double wave;

  const VibiPose({
    required this.leftElbow,
    required this.leftHand,
    required this.rightElbow,
    required this.rightHand,
    required this.brushAngle,
    this.lean = 0,
    this.look = 0,
    this.wave = 0,
  });

  /// Eine Hand in der Hüfte, in der anderen schwenkt er den Pinsel.
  static const greeting = VibiPose(
    leftElbow: Offset(-10.4, -2.9),
    leftHand: Offset(-7.8, -0.6),
    rightElbow: Offset(10, -2.4),
    rightHand: Offset(12.6, -4.2),
    brushAngle: -1.1,
    lean: 0.03,
    wave: 1,
  );

  /// Zeigt mit dem Pinsel auf die Sprechblase.
  static const pointing = VibiPose(
    leftElbow: Offset(-8.2, -2.3),
    leftHand: Offset(-8.6, -0.8),
    rightElbow: Offset(9.6, -3),
    rightHand: Offset(12.2, -4.6),
    brushAngle: -0.45,
    lean: 0.05,
    look: 1,
  );

  /// Locker, der Pinsel hängt nach unten.
  static const relaxed = VibiPose(
    leftElbow: Offset(-9.8, -2.6),
    leftHand: Offset(-12.2, -2.6),
    rightElbow: Offset(9.4, -2.4),
    rightHand: Offset(11, -0.8),
    brushAngle: 0.35,
    lean: -0.05,
    look: 0.4,
  );

  static VibiPose lerp(VibiPose a, VibiPose b, double t) => VibiPose(
    leftElbow: Offset.lerp(a.leftElbow, b.leftElbow, t)!,
    leftHand: Offset.lerp(a.leftHand, b.leftHand, t)!,
    rightElbow: Offset.lerp(a.rightElbow, b.rightElbow, t)!,
    rightHand: Offset.lerp(a.rightHand, b.rightHand, t)!,
    brushAngle: lerpDouble(a.brushAngle, b.brushAngle, t)!,
    lean: lerpDouble(a.lean, b.lean, t)!,
    look: lerpDouble(a.look, b.look, t)!,
    wave: lerpDouble(a.wave, b.wave, t)!,
  );
}

/// Vibi, das weiße Männchen aus Vibify und Vibess, hier als Maler mit
/// Lockenkopf und Bart. Es wippt und blinzelt; eine neue Haltung nimmt es
/// fließend ein.
class VibiView extends StatefulWidget {
  final VibiPose pose;
  final double width;
  const VibiView({super.key, required this.pose, required this.width});

  /// Höhe im Verhältnis zur Breite.
  static const aspect = _VibiPainter.height / _VibiPainter.width;

  @override
  State<VibiView> createState() => _VibiViewState();
}

class _VibiViewState extends State<VibiView> with TickerProviderStateMixin {
  late final _time = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 4400),
  );
  late final _change = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
    value: 1,
  );
  late VibiPose _from = widget.pose;

  VibiPose get _pose => VibiPose.lerp(
    _from,
    widget.pose,
    Curves.easeOutBack.transform(_change.value),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Wer Animationen im System abschaltet, sieht ein ruhendes Männchen.
    if (MediaQuery.disableAnimationsOf(context)) {
      _time.stop();
    } else if (!_time.isAnimating) {
      _time.repeat();
    }
  }

  @override
  void didUpdateWidget(VibiView old) {
    super.didUpdateWidget(old);
    if (old.pose == widget.pose) return;
    _from = VibiPose.lerp(
      _from,
      old.pose,
      Curves.easeOutBack.transform(_change.value),
    );
    _change.forward(from: 0);
  }

  @override
  void dispose() {
    _time.dispose();
    _change.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: RepaintBoundary(
      child: CustomPaint(
        size: Size(widget.width, widget.width * VibiView.aspect),
        painter: _VibiPainter(_time, _change, () => _pose),
      ),
    ),
  );
}

/// Zeichnet in einem Feld von [width] × [height] Einheiten. Der Nullpunkt
/// liegt unten in der Mitte auf dem Boden, nach oben wird y kleiner.
class _VibiPainter extends CustomPainter {
  static const width = 38.0, height = 27.0;

  static const _white = Colors.white;
  static const _dark = Color(0xFF11161C);
  static const _hair = Color(0xFF8A5431);
  static const _curl = Color(0xFF6B3E22);
  static const _grip = Color(0xFFDDE4EA);

  /// Zeitpunkte im Durchlauf, zu denen es blinzelt.
  static const _blinks = [0.28, 0.35, 0.8];

  final Animation<double> time;
  final Animation<double> change;
  final VibiPose Function() pose;

  _VibiPainter(this.time, this.change, this.pose)
    : super(repaint: Listenable.merge([time, change]));

  /// Schwingung von -1 bis 1, [times]-mal pro Durchlauf. Nur ganze Zahlen,
  /// sonst ruckelt es am Ende des Durchlaufs.
  double _wave(int times) => math.sin(2 * math.pi * time.value * times);

  @override
  void paint(Canvas canvas, Size size) {
    final pose = this.pose();
    canvas
      ..save()
      ..scale(size.width / width)
      ..translate(width / 2, height - 0.6)
      ..drawOval(
        Rect.fromCenter(center: Offset.zero, width: 15, height: 1),
        _fill(Colors.black38),
      );

    // Unterkante des Körpers; er federt auf den Beinen.
    final bottom = -3.6 + 0.35 * _wave(2);
    // Reichen in den Körper hinein, damit beim Wiegen keine Lücke entsteht.
    for (final x in const [-5.4, -2.6, 2.6, 5.4]) {
      _box(canvas, x - 0.9, bottom - 1.8, x + 0.9, 0, _white);
    }

    canvas
      ..save()
      ..rotate(pose.lean + 0.02 * _wave(1))
      ..translate(0, bottom);
    _afro(canvas);

    final wag = 0.16 * pose.wave * _wave(4);
    final hand = pose.rightElbow + _turn(pose.rightHand - pose.rightElbow, wag);
    // Oberarme hinter dem Körper, Unterarme davor.
    canvas
      ..drawLine(const Offset(-6.6, -3.6), pose.leftElbow, _stroke(_white, 2.2))
      ..drawLine(
        const Offset(6.6, -3.6),
        pose.rightElbow,
        _stroke(_white, 2.2),
      );
    _box(canvas, -7, -9.2, 7, 0, _white);
    _fringe(canvas);
    _beard(canvas);
    _eyes(canvas, pose.look);

    canvas.drawLine(pose.leftElbow, pose.leftHand, _stroke(_white, 2.2));
    _brush(canvas, hand, pose.brushAngle + wag);
    canvas
      ..drawLine(pose.rightElbow, hand, _stroke(_white, 2.2))
      ..restore()
      ..restore();
  }

  static Offset _turn(Offset offset, double angle) =>
      Offset.fromDirection(offset.direction + angle, offset.distance);

  /// Runder Lockenkopf hinter dem Körper.
  void _afro(Canvas canvas) {
    const center = Offset(0, -10.6);
    canvas.drawOval(
      Rect.fromCenter(center: center, width: 19.6, height: 17),
      _fill(_hair),
    );
    for (var i = 0; i < 18; i++) {
      final angle = i * math.pi / 9;
      canvas.drawCircle(
        center + Offset(math.cos(angle) * 9, math.sin(angle) * 7.8),
        2.1,
        _fill(_hair),
      );
    }
    // Locken, oben im Bogen angeordnet.
    for (final (count, rx, ry) in const [(9, 8.6, 7.2), (6, 5.6, 4.4)]) {
      for (var i = 0; i < count; i++) {
        final angle = math.pi + (i + 0.5) * math.pi / count;
        _lock(
          canvas,
          center + Offset(math.cos(angle) * rx, math.sin(angle) * ry),
          angle,
        );
      }
    }
  }

  void _lock(Canvas canvas, Offset at, double angle) => canvas.drawArc(
    Rect.fromCircle(center: at, radius: 0.95),
    angle - 1.4,
    3.6,
    false,
    _stroke(_curl, 0.45),
  );

  /// Haaransatz vor der Stirn.
  void _fringe(Canvas canvas) {
    for (var x = -6.4; x < 7; x += 2.13) {
      canvas.drawCircle(Offset(x, -9.1 + 0.018 * x * x), 1.45, _fill(_hair));
    }
  }

  /// Kurzer, anliegender Vollbart mit Schnauzer.
  void _beard(Canvas canvas) {
    canvas.drawPath(
      Path()
        ..moveTo(-7.2, -8.2)
        ..lineTo(-6.3, -8.2)
        ..quadraticBezierTo(-6.4, -3.4, -4, -2.9)
        ..quadraticBezierTo(-1.9, -4.1, 0, -3.4)
        ..quadraticBezierTo(1.9, -4.1, 4, -2.9)
        ..quadraticBezierTo(6.4, -3.4, 6.3, -8.2)
        ..lineTo(7.2, -8.2)
        ..lineTo(7.2, 0)
        ..lineTo(-7.2, 0)
        ..close(),
      _fill(_hair),
    );
    // Gelockter Rand, in der Mitte etwas länger.
    for (var x = -6.3; x < 7; x += 1.8) {
      canvas.drawCircle(Offset(x, -0.1 - 0.018 * x * x), 1.05, _fill(_hair));
    }
    for (final (at, angle) in const [
      (Offset(-4.4, -1.2), 2.2),
      (Offset(0, -1), 1.6),
      (Offset(4.4, -1.2), 1.0),
    ]) {
      _lock(canvas, at, angle);
    }
  }

  /// 1 offen, 0 geschlossen.
  double _eyelids() {
    var open = 1.0;
    for (final blink in _blinks) {
      open = math.min(open, (time.value - blink).abs() / 0.025);
    }
    return open;
  }

  void _eyes(Canvas canvas, double look) {
    final open = _eyelids();
    for (final x in [-3.6 + look, 3.6 + look]) {
      if (open > 0.2) {
        final half = 1.3 * open;
        _box(canvas, x - 0.8, -5.6 - half, x + 0.8, -5.6 + half, _dark);
      } else {
        canvas.drawArc(
          Rect.fromCenter(center: Offset(x, -5.9), width: 2.8, height: 1.8),
          0,
          math.pi,
          false,
          _stroke(_dark, 0.7),
        );
      }
    }
  }

  /// Breiter Malerpinsel mit weißem Griff.
  void _brush(Canvas canvas, Offset hand, double angle) {
    final bristles = Path()
      ..moveTo(4.2, -1.7)
      ..lineTo(8, -2.1)
      ..quadraticBezierTo(8.6, 0, 8, 2.1)
      ..lineTo(4.2, 1.7)
      ..close();
    canvas
      ..save()
      ..translate(hand.dx, hand.dy)
      ..rotate(angle)
      ..drawLine(const Offset(-3, 0), const Offset(1.4, 0), _stroke(_grip, 1.1))
      ..drawPath(
        Path()
          ..moveTo(0.8, -0.5)
          ..quadraticBezierTo(1.8, -0.6, 2.4, -1.7)
          ..lineTo(2.4, 1.7)
          ..quadraticBezierTo(1.8, 0.6, 0.8, 0.5)
          ..close(),
        _fill(_grip),
      )
      ..drawPath(bristles, _fill(const Color(0xFF5E3A22)))
      // Frische Farbe an der Spitze.
      ..save()
      ..clipPath(bristles)
      ..drawRect(const Rect.fromLTRB(6.7, -3, 9, 3), _fill(Palette.accent))
      ..restore();
    _box(canvas, 2.3, -1.8, 4.4, 1.8, const Color(0xFFC9A45C));
    canvas
      ..drawLine(
        const Offset(2.9, -1.7),
        const Offset(2.9, 1.7),
        _stroke(const Color(0xFF8F7038), 0.25),
      )
      ..drawLine(
        const Offset(3.8, -1.7),
        const Offset(3.8, 1.7),
        _stroke(const Color(0xFF8F7038), 0.25),
      )
      ..restore();
  }

  void _box(
    Canvas canvas,
    double left,
    double top,
    double right,
    double bottom,
    Color color,
  ) => canvas.drawRRect(
    RRect.fromLTRBR(left, top, right, bottom, const Radius.circular(0.35)),
    _fill(color),
  );

  Paint _fill(Color color) => Paint()..color = color;

  Paint _stroke(Color color, double width) => Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round;

  @override
  bool shouldRepaint(_VibiPainter old) => true;
}
