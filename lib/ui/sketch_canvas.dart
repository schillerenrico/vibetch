import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../drawing/shape_recognizer.dart';
import '../drawing/sketch.dart';
import '../drawing/stroke.dart';
import '../drawing/view_transform.dart';
import 'theme.dart';

/// Zeichenfläche. Ein Finger, Stift oder die linke Maustaste zeichnet; zwei
/// Finger verschieben, zoomen und drehen die Ansicht. Mit der Maus: Rad zoomt,
/// rechte oder mittlere Taste verschiebt, mit Strg oder Umschalt dreht sie.
/// Umschalt und Rad dreht ebenfalls. Beim Zuschneiden bewegen auch ein Finger
/// und die linke Taste nur das Bild.
class SketchCanvas extends StatefulWidget {
  final Sketch sketch;
  final ViewTransform view;
  final Tool tool;

  /// In Bildpixeln.
  final double size;
  final Color color;

  /// Weiche Kante von 0 bis 1.
  final double softness;

  final bool isCropping;

  /// Macht die Fläche zur Pipette und meldet die Farbe beim Loslassen.
  final ValueChanged<Color>? onPick;

  /// Vor jedem Zeichnen; liefert, ob der Druck dabei etwas geschlossen hat.
  final bool Function()? onPress;
  const SketchCanvas({
    super.key,
    required this.sketch,
    required this.view,
    required this.tool,
    required this.size,
    required this.color,
    required this.softness,
    this.isCropping = false,
    this.onPick,
    this.onPress,
  });

  @override
  State<SketchCanvas> createState() => _SketchCanvasState();
}

class _SketchCanvasState extends State<SketchCanvas> {
  Sketch get _sketch => widget.sketch;
  ViewTransform get _view => widget.view;

  /// Finger auf der Fläche in der Reihenfolge, in der sie kamen.
  final _touches = <int, Offset>{};

  /// Finger, Stift oder Maus, womit gerade gezeichnet wird.
  int? _drawing;
  PointerDeviceKind? _drawingKind;
  int? _panning;

  /// Der Druck hat ein Fenster geschlossen. Ein bloßer Klick zeichnet dann
  /// keinen Punkt, ein Strich schon.
  bool _dismissed = false;

  /// Die rechte Maustaste dreht, statt zu verschieben.
  bool _rotating = false;

  /// Ab dem zweiten Finger wird bis zum Loslassen aller nicht mehr gezeichnet.
  bool _pinching = false;

  double _trackpadScale = 1;
  double _trackpadRotation = 0;

  /// Stelle des Zeigers, um die der Umriss der Werkzeuggröße liegt.
  final _pointer = ValueNotifier<Offset?>(null);

  late final _pick = _LatestColor(_sketch, (color) {
    if (mounted && color != null) widget.onPick?.call(color);
  });

  /// Farbe unter dem Zeiger, solange die Pipette aktiv ist.
  final _underPointer = ValueNotifier<Color?>(null);
  late final _peek = _LatestColor(_sketch, (color) {
    if (mounted) _underPointer.value = color;
  });

  void _pointAt(Offset? position) {
    _pointer.value = position;
    if (position != null && widget.onPick != null) {
      _peek.read(_view.toImage(position));
    }
  }

  @override
  void didUpdateWidget(SketchCanvas old) {
    super.didUpdateWidget(old);
    // Beim nächsten Einschalten nicht kurz die alte Farbe zeigen.
    if (widget.onPick == null) _underPointer.value = null;
  }

  @override
  void dispose() {
    _pointer.dispose();
    _underPointer.dispose();
    super.dispose();
  }

  void _down(PointerDownEvent event) {
    if (event.kind == PointerDeviceKind.touch) {
      // Handballen, während der Stift zeichnet.
      if (_drawing != null && _drawingKind != PointerDeviceKind.touch) return;
      _touches[event.pointer] = event.localPosition;
      if (_touches.length == 1) {
        _begin(event);
      } else if (!_pinching) {
        _stop();
        _pinching = true;
      }
    } else if (event.kind == PointerDeviceKind.mouse &&
        event.buttons & kPrimaryButton == 0) {
      _hold(event);
    } else if (_drawing == null || _drawingKind == PointerDeviceKind.touch) {
      _stop();
      _touches.clear();
      _pinching = false;
      _begin(event);
    }
  }

  /// Ab jetzt bewegt [event] das Bild.
  void _hold(PointerDownEvent event) {
    final keys = HardwareKeyboard.instance;
    setState(() {
      _panning = event.pointer;
      _rotating =
          event.kind == PointerDeviceKind.mouse &&
          (keys.isControlPressed || keys.isShiftPressed);
    });
    _pointAt(event.localPosition);
  }

  void _begin(PointerDownEvent event) {
    if (widget.isCropping) return _hold(event);
    _drawing = event.pointer;
    _drawingKind = event.kind;
    _pointAt(event.localPosition);
    _dismissed = widget.onPress?.call() ?? false;
    if (widget.onPick != null) return;
    final point = _view.toImage(event.localPosition);
    _sketch.begin(
      Stroke(
        tool: widget.tool,
        size: widget.size,
        color: widget.color,
        softness: widget.softness,
        points: [point],
        nibAngle: -_view.rotation,
      ),
    );
  }

  void _move(PointerMoveEvent event) {
    if (event.pointer == _drawing || event.pointer == _panning) {
      _pointAt(event.localPosition);
    }
    if (event.pointer == _drawing) {
      final point = _view.toImage(event.localPosition);
      final live = _sketch.live;
      if (live != null &&
          (point - live.points.last).distance * _view.scale >= 1) {
        _sketch.extend(point);
      }
    } else if (event.pointer == _panning) {
      _rotating ? _swing(event) : _view.transform(pan: event.localDelta);
    }
    if (!_touches.containsKey(event.pointer)) return;
    if (_pinching && _touches.length >= 2) {
      final (oldA, oldB) = _pair;
      _touches[event.pointer] = event.localPosition;
      final (a, b) = _pair;
      final before = oldB - oldA, after = b - a;
      if (before.distance < 1 || after.distance < 1) return;
      _view.transform(
        focal: (oldA + oldB) / 2,
        pan: (a + b) / 2 - (oldA + oldB) / 2,
        scale: after.distance / before.distance,
        rotation: _angle(before, after),
      );
    } else {
      _touches[event.pointer] = event.localPosition;
    }
  }

  /// Dreht um die Mitte, als hielte die Maus das Blatt fest.
  void _swing(PointerMoveEvent event) {
    final center = _view.middle;
    final after = event.localPosition - center;
    final before = after - event.localDelta;
    // Dicht an der Mitte würde schon ein Zittern wild drehen.
    if (before.distance < 15 || after.distance < 15) return;
    _view.transform(focal: center, rotation: _angle(before, after));
  }

  static double _angle(Offset from, Offset to) => math.atan2(
    from.dx * to.dy - from.dy * to.dx,
    from.dx * to.dx + from.dy * to.dy,
  );

  (Offset, Offset) get _pair {
    final positions = _touches.values.take(2).toList();
    return (positions[0], positions[1]);
  }

  void _up(PointerEvent event) {
    if (event.pointer == _drawing) {
      final live = _sketch.live;
      if (live != null) {
        event is PointerCancelEvent || (_dismissed && _isClick(live))
            ? _sketch.cancel()
            : _sketch.commit(_finished(live));
      } else if (widget.onPick != null && event is! PointerCancelEvent) {
        _pick.read(_view.toImage(event.localPosition));
      }
      _drawing = null;
    }
    if (event.pointer == _panning) {
      setState(() {
        _panning = null;
        _rotating = false;
      });
    }
    // Ein Finger hinterlässt keinen Zeiger.
    if (event.kind == PointerDeviceKind.touch) _pointer.value = null;
    _touches.remove(event.pointer);
    if (_touches.isEmpty) _pinching = false;
  }

  bool _isClick(Stroke stroke) => stroke.points.every(
    (p) => (p - stroke.points.first).distance * _view.scale < 6,
  );

  Stroke _finished(Stroke stroke) {
    if (stroke.tool != Tool.shape) return stroke;
    final shape = recognizeShape(stroke.points, viewRotation: _view.rotation);
    return stroke.withShape(
      shape.points,
      closed: shape.closed,
      sharp: shape.sharp,
    );
  }

  void _stop() {
    _sketch.cancel();
    _drawing = null;
    _pointer.value = null;
    // Ein Finger, der beim Zuschneiden schob, zoomt mit dem zweiten.
    if (_touches.containsKey(_panning)) setState(() => _panning = null);
  }

  void _signal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent || _sketch.live != null) return;
    final turns = (event.scrollDelta.dx + event.scrollDelta.dy) / 100;
    if (HardwareKeyboard.instance.isShiftPressed) {
      _view.transform(
        focal: event.localPosition,
        rotation: turns.clamp(-3, 3) * 5 * math.pi / 180,
      );
    } else {
      _view.transform(
        focal: event.localPosition,
        scale: math.pow(1.15, -turns).toDouble(),
      );
    }
  }

  Widget _rotateCursor() => ValueListenableBuilder(
    valueListenable: _pointer,
    builder: (context, at, icon) => at == null
        ? const SizedBox()
        : CustomSingleChildLayout(delegate: _CenteredAt(at), child: icon),
    child: const Icon(
      Icons.sync_rounded,
      key: ValueKey('rotate-cursor'),
      size: 30,
      color: Colors.white,
      shadows: [Shadow(blurRadius: 4), Shadow(blurRadius: 2)],
    ),
  );

  @override
  Widget build(BuildContext context) => MouseRegion(
    // Pipette und Drehen kennt Windows nicht, die werden unten gezeichnet.
    cursor: _rotating
        ? SystemMouseCursors.none
        : _panning != null || widget.isCropping
        ? SystemMouseCursors.move
        : widget.onPick != null
        ? SystemMouseCursors.none
        : SystemMouseCursors.precise,
    onExit: (_) => _pointer.value = null,
    child: Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _down,
      onPointerMove: _move,
      onPointerHover: (event) => _pointAt(event.localPosition),
      onPointerUp: _up,
      onPointerCancel: _up,
      onPointerSignal: _signal,
      onPointerPanZoomStart: (_) {
        _trackpadScale = 1;
        _trackpadRotation = 0;
      },
      onPointerPanZoomUpdate: (event) {
        _view.transform(
          focal: event.localPosition,
          pan: event.localPanDelta,
          scale: event.scale / _trackpadScale,
          rotation: event.rotation - _trackpadRotation,
        );
        _trackpadScale = event.scale;
        _trackpadRotation = event.rotation;
      },
      child: ClipRect(
        child: Stack(
          fit: StackFit.expand,
          children: [
            RepaintBoundary(
              child: CustomPaint(painter: _SketchPainter(_sketch, _view)),
            ),
            RepaintBoundary(
              child: CustomPaint(painter: _LivePainter(_sketch, _view)),
            ),
            if (_rotating) _rotateCursor(),
            if (widget.onPick != null && _panning == null)
              RepaintBoundary(
                child: CustomPaint(
                  key: const ValueKey('pick-preview'),
                  painter: _PickPreview(_pointer, _underPointer),
                ),
              ),
            if (_panning == null && widget.onPick == null && !widget.isCropping)
              RepaintBoundary(
                child: CustomPaint(
                  key: const ValueKey('cursor'),
                  painter: _CursorPainter(
                    _pointer,
                    _view,
                    widget.size,
                    widget.tool,
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

/// Umriss der Werkzeuggröße um den Zeiger.
class _CursorPainter extends CustomPainter {
  final ValueListenable<Offset?> pointer;
  final ViewTransform view;
  final double size;
  final Tool tool;
  _CursorPainter(this.pointer, this.view, this.size, this.tool)
    : super(repaint: Listenable.merge([pointer, view]));

  @override
  void paint(Canvas canvas, Size _) {
    final at = pointer.value;
    if (at == null) return;
    paintToolOutline(
      canvas,
      at,
      size * view.scale,
      circle: tool != Tool.marker,
      nib: tool == Tool.marker,
    );
  }

  @override
  bool shouldRepaint(_CursorPainter old) =>
      old.size != size || old.tool != tool;
}

/// Umriss von Pinsel ([circle]) und Markerspitze ([nib]), innen weiß und außen
/// dunkel, damit er auf jedem Bild zu sehen ist. Er liegt ganz außerhalb der
/// bemalten Fläche.
void paintToolOutline(
  Canvas canvas,
  Offset center,
  double diameter, {
  required bool circle,
  required bool nib,
}) {
  const line = 1.5;
  for (final (width, color) in const [
    (line * 2, Colors.black54),
    (line, Colors.white),
  ]) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..color = color;
    if (circle) canvas.drawCircle(center, (diameter + line) / 2, paint);
    if (nib) {
      canvas.drawRect(
        Rect.fromCenter(
          center: center,
          width: diameter * Stroke.nibRatio + line,
          height: diameter + line,
        ),
        paint,
      );
    }
  }
}

void _toImage(Canvas canvas, Sketch sketch, ViewTransform view) => canvas
  ..translate(view.center.dx, view.center.dy)
  ..rotate(view.rotation)
  ..scale(view.scale)
  ..translate(-sketch.size.width / 2, -sketch.size.height / 2);

/// Nur der Strich, der gerade gezogen wird.
class _LivePainter extends CustomPainter {
  final Sketch sketch;
  final ViewTransform view;
  _LivePainter(this.sketch, this.view)
    : super(repaint: Listenable.merge([sketch.liveChanges, view]));

  @override
  void paint(Canvas canvas, Size size) {
    if (sketch.live == null) return;
    _toImage(canvas, sketch, view);
    sketch.paintLive(canvas);
  }

  @override
  bool shouldRepaint(_LivePainter old) =>
      old.sketch != sketch || old.view != view;
}

class _SketchPainter extends CustomPainter {
  final Sketch sketch;
  final ViewTransform view;
  _SketchPainter(this.sketch, this.view)
    : super(repaint: Listenable.merge([sketch, view]));

  @override
  void paint(Canvas canvas, Size size) {
    _toImage(canvas, sketch, view);
    // Durchsichtige Stellen heben sich vom Hintergrund ab.
    canvas.drawRect(
      Offset.zero & sketch.size,
      Paint()..color = Palette.surface,
    );
    sketch.paint(canvas, zoom: view.zoom, quality: FilterQuality.medium);
  }

  @override
  bool shouldRepaint(_SketchPainter old) =>
      old.sketch != sketch || old.view != view;
}

class _CenteredAt extends SingleChildLayoutDelegate {
  final Offset at;
  const _CenteredAt(this.at);

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      constraints.loosen();

  @override
  Offset getPositionForChild(Size size, Size childSize) =>
      at - childSize.center(Offset.zero);

  @override
  bool shouldRelayout(_CenteredAt old) => old.at != at;
}

/// Liest Farben aus dem Bild, eine nach der anderen. Kommen neue Stellen
/// schneller dazu, zählt nur die letzte.
class _LatestColor {
  final Sketch sketch;
  final ValueChanged<Color?> onColor;
  Offset? _wanted;
  bool _isReading = false;
  _LatestColor(this.sketch, this.onColor);

  Future<void> read(Offset point) async {
    _wanted = point;
    if (_isReading) return;
    _isReading = true;
    try {
      while (_wanted != null) {
        final next = _wanted!;
        _wanted = null;
        onColor(await sketch.colorAt(next));
      }
    } finally {
      _isReading = false;
    }
  }
}

/// Pipette als Zeiger, darüber ein Kreis mit der Farbe, die ein Klick nehmen
/// würde.
class _PickPreview extends CustomPainter {
  static const _radius = 20.0;
  static const _iconSize = 26.0;

  /// Spitze der Pipette im Symbol.
  static const _tip = Offset(_iconSize * 0.13, _iconSize * 0.87);
  static const _above = Offset(12, -50);
  static const _below = Offset(12, 34);

  static final _icon = TextPainter(
    textDirection: TextDirection.ltr,
    text: TextSpan(
      text: String.fromCharCode(Icons.colorize_rounded.codePoint),
      style: TextStyle(
        fontFamily: Icons.colorize_rounded.fontFamily,
        package: Icons.colorize_rounded.fontPackage,
        fontSize: _iconSize,
        height: 1,
        color: Colors.white,
        shadows: const [
          Shadow(blurRadius: 2),
          Shadow(blurRadius: 2),
          Shadow(blurRadius: 4),
        ],
      ),
    ),
  )..layout();

  final ValueListenable<Offset?> pointer;
  final ValueListenable<Color?> color;
  _PickPreview(this.pointer, this.color)
    : super(repaint: Listenable.merge([pointer, color]));

  @override
  void paint(Canvas canvas, Size size) {
    final at = pointer.value, fill = color.value;
    if (at == null) return;
    _icon.paint(canvas, at - _tip);
    if (fill == null) return;
    // Am oberen Rand wäre darüber kein Platz.
    final hasRoom = at.dy + _above.dy > _radius + 4;
    final center = at + (hasRoom ? _above : _below);
    canvas
      ..drawCircle(center, _radius + 2.5, Paint()..color = Colors.black54)
      ..drawCircle(center, _radius + 1.5, Paint()..color = Colors.white)
      ..drawCircle(center, _radius - 1, Paint()..color = fill);
  }

  @override
  bool shouldRepaint(_PickPreview old) => false;
}
