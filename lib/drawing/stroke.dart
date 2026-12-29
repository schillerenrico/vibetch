import 'dart:math' as math;
import 'dart:ui';

enum Tool {
  brush('Pinsel'),
  shape('Formpinsel'),
  marker('Marker');

  final String label;
  const Tool(this.label);
}

Offset rotate(Offset p, double angle) {
  final c = math.cos(angle), s = math.sin(angle);
  return Offset(p.dx * c - p.dy * s, p.dx * s + p.dy * c);
}

/// Ein Strich in Bildpixeln.
class Stroke {
  /// Deckkraft einer Lage Marker. Innerhalb eines Strichs bleibt sie gleich,
  /// jeder weitere Strich darüber deckt stärker.
  static const markerOpacity = 0.5;

  /// Unschärfe des Markerrands im Verhältnis zur Größe, wie bei etwa 95 %
  /// Härte. Nicht einstellbar.
  static const _markerBlur = 0.01;

  /// Breite der Markerspitze im Verhältnis zu ihrer Höhe.
  static const nibRatio = 0.2;

  final Tool tool;
  final double size;
  final Color color;

  /// Weiche Kante des Pinsels von 0 (hart) bis 1.
  final double softness;

  /// Neigung der Markerspitze im Bild; sie steht aus Sicht des Betrachters
  /// senkrecht, auch wenn die Ansicht gedreht ist.
  final double nibAngle;
  final bool closed;

  /// Gerade Kanten statt weicher Bögen zwischen den Punkten.
  final bool sharp;
  final List<Offset> points;
  Path? _path;

  Stroke({
    required this.tool,
    required this.size,
    required this.color,
    required this.points,
    this.softness = 0,
    this.nibAngle = 0,
    this.closed = false,
    this.sharp = false,
  });

  Stroke withShape(
    List<Offset> points, {
    bool closed = false,
    bool sharp = false,
  }) => Stroke(
    tool: tool,
    size: size,
    color: color,
    points: points,
    softness: softness,
    nibAngle: nibAngle,
    closed: closed,
    sharp: sharp,
  );

  void add(Offset point) {
    points.add(point);
    _path = _nib = null;
  }

  // Fertige Teile eines wachsenden Strichs. Neu berechnet wird immer nur das
  // Ende, sonst würden lange Striche beim Zeichnen immer langsamer.
  final _curve = Path();
  int _curved = 0;
  final _line = <Offset>[];
  int _lined = 1;
  final _core = _Grown(), _full = _Grown();
  Path? _nib;

  /// Mitte des Strichs, beim Marker seine ganze Fläche.
  Path get _outline => _path ??= switch (tool) {
    Tool.marker => _nibPath(_full, 0),
    _ when sharp => _withArea(Path()..addPolygon(points, closed)),
    _ => _withArea(_smoothPath()),
  };

  /// Die Grafikkarte lässt weiche Striche ohne jede Höhe oder Breite weg, etwa
  /// genau waagerechte. Ein unsichtbar kleiner Haken am Ende verhindert das.
  Path _withArea(Path path) {
    final bounds = path.getBounds();
    if (bounds.width > 0 && bounds.height > 0) return path;
    final end = points.last;
    return path
      ..moveTo(end.dx, end.dy)
      ..lineTo(end.dx + 0.01, end.dy + 0.01);
  }

  Rect get bounds => tool == Tool.marker
      ? _outline.getBounds()
      : _outline.getBounds().inflate(size / 2);

  bool get isSoft => tool == Tool.marker || softness > 0;

  /// [opacity] ersetzt für Vorschauen die Deckkraft des Markers.
  /// [mask] zeichnet nur die Deckkraft, ohne die Farbe.
  void paint(
    Canvas canvas, {
    double opacity = markerOpacity,
    bool mask = false,
  }) {
    final ink = mask
        ? const Color(0xFFFFFFFF)
        : tool == Tool.marker
        ? color.withValues(alpha: color.a * opacity)
        : color;
    if (!isSoft) {
      _draw(canvas, _outline, size, Paint()..color = ink);
      return;
    }
    // Eine Maske aus weichem Kern, abgeschnitten an der vollen Größe: Der
    // Strich bleibt dadurch im Umriss am Zeiger. Weiter außen wäre er kaum zu
    // sehen, würde aber beim Übermalen durch Rundung auf ganze Farbwerte grau.
    final area = bounds.inflate(1);
    canvas
      ..save()
      ..clipRect(area)
      ..saveLayer(
        area,
        Paint()..colorFilter = ColorFilter.mode(ink, BlendMode.srcIn),
      );
    if (tool == Tool.marker) {
      final blur = size * _markerBlur;
      _draw(
        canvas,
        _nib ??= _nibPath(_core, blur * 2),
        size,
        Paint()..maskFilter = MaskFilter.blur(BlurStyle.normal, blur),
      );
    } else {
      // Der Kern wird schmaler und läuft bis zur vollen Größe aus.
      _draw(
        canvas,
        _outline,
        size * (1 - softness / 2),
        Paint()
          ..maskFilter = MaskFilter.blur(
            BlurStyle.normal,
            size * softness / 8.6,
          ),
      );
    }
    canvas.saveLayer(area, Paint()..blendMode = BlendMode.dstIn);
    _draw(canvas, _outline, size, Paint()..isAntiAlias = false);
    canvas
      ..restore()
      ..restore()
      ..restore();
  }

  void _draw(Canvas canvas, Path path, double width, Paint paint) {
    if (tool == Tool.marker) {
      canvas.drawPath(path, paint);
    } else if (points.length == 1) {
      canvas.drawCircle(points.first, width / 2, paint);
    } else {
      canvas.drawPath(
        path,
        paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }
  }

  static Offset _mid(Offset a, Offset b) => (a + b) / 2;

  /// Bögen von Mitte zu Mitte, die Punkte selbst sind die Stützpunkte.
  Path _smoothPath() {
    final n = points.length;
    if (closed && n > 2) {
      final path = Path();
      final start = _mid(points.last, points.first);
      path.moveTo(start.dx, start.dy);
      for (var i = 0; i < n; i++) {
        final end = _mid(points[i], points[(i + 1) % n]);
        path.quadraticBezierTo(points[i].dx, points[i].dy, end.dx, end.dy);
      }
      return path..close();
    }
    if (_curved == 0) {
      _curve.moveTo(points.first.dx, points.first.dy);
      _curved = 1;
    }
    for (; _curved < n - 1; _curved++) {
      final control = points[_curved];
      final end = _mid(control, points[_curved + 1]);
      _curve.quadraticBezierTo(control.dx, control.dy, end.dx, end.dy);
    }
    return Path.from(_curve)..lineTo(points.last.dx, points.last.dy);
  }

  /// Fläche, die die senkrechte Spitze überstreicht, ringsum um [inset]
  /// kleiner. Alle Teile laufen gleich herum und liegen in einem Pfad, deshalb
  /// deckt der Strich überall gleich.
  Path _nibPath(_Grown grown, double inset) {
    _growLine();
    for (; grown.count < _line.length; grown.count++) {
      grown.path.addPolygon(
        _nibHull(_line[grown.count - 1], _line[grown.count], inset),
        true,
      );
    }
    return Path.from(grown.path)
      ..addPolygon(_nibHull(_line.last, points.last, inset), true);
  }

  /// Dichte Punkte auf den Bögen, ohne das noch offene Ende.
  void _growLine() {
    if (_line.isEmpty) _line.add(points.first);
    for (; _lined < points.length - 1; _lined++) {
      final from = _line.last, control = points[_lined];
      final to = _mid(control, points[_lined + 1]);
      final steps = ((to - from).distance / (size * 0.2)).ceil().clamp(1, 6);
      for (var s = 1; s <= steps; s++) {
        final t = s / steps;
        _line.add(
          from * ((1 - t) * (1 - t)) +
              control * (2 * t * (1 - t)) +
              to * (t * t),
        );
      }
    }
  }

  /// Hülle um die Spitze an zwei Stellen. Für zwei gleiche, konvexe Formen
  /// reicht es, je nach Richtung die passenden Ecken zu verbinden.
  List<Offset> _nibHull(Offset a, Offset b, double inset) {
    final w = size * nibRatio / 2 - inset, h = size / 2 - inset;
    // Im Uhrzeigersinn (y zeigt nach unten): oben links, oben rechts, unten
    // rechts, unten links.
    final corners = [
      Offset(-w, -h),
      Offset(w, -h),
      Offset(w, h),
      Offset(-w, h),
    ];
    final d = rotate(b - a, -nibAngle);
    Offset at(Offset origin, int corner) =>
        origin + rotate(corners[corner % 4], nibAngle);
    if (d.dx == 0 && d.dy == 0) return [for (var i = 0; i < 4; i++) at(a, i)];
    // Ecke, die in Bewegungsrichtung am weitesten vorn liegt.
    final front = d.dx >= 0 ? (d.dy >= 0 ? 2 : 1) : (d.dy >= 0 ? 3 : 0);
    return [
      at(b, front + 3),
      at(b, front),
      at(b, front + 1),
      at(a, front + 1),
      at(a, front + 2),
      at(a, front + 3),
    ];
  }
}

/// Fertiger Teil einer Markerfläche und bis zu welchem Punkt er reicht.
class _Grown {
  final path = Path()..fillType = PathFillType.nonZero;
  int count = 1;
}
