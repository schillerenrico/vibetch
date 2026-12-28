import 'dart:math' as math;
import 'dart:ui';

import 'stroke.dart' show rotate;

enum ShapeKind {
  freehand,
  line,
  circle,
  ellipse,
  triangle,
  rectangle,
  square,
  rhombus,
  polygon,
  star,
}

class Shape {
  final ShapeKind kind;
  final List<Offset> points;
  final bool closed;

  /// Eckige Formen; sonst liegen die Punkte auf einem Bogen.
  final bool sharp;
  const Shape(
    this.kind,
    this.points, {
    this.closed = false,
    this.sharp = false,
  });
}

const _degree = math.pi / 180;

/// Macht aus einem freihändigen Zug die gemeinte Form. Passt keine, wird er nur
/// geglättet. [viewRotation] ist die Drehung der Ansicht: „Waagerecht“ gilt aus
/// Sicht des Betrachters.
Shape recognizeShape(List<Offset> drawn, {double viewRotation = 0}) {
  final shape = _recognize([for (final p in drawn) rotate(p, viewRotation)]);
  return Shape(
    shape.kind,
    [for (final p in shape.points) rotate(p, -viewRotation)],
    closed: shape.closed,
    sharp: shape.sharp,
  );
}

Shape _recognize(List<Offset> drawn) {
  final length = _length(drawn);
  if (drawn.length < 3 || length == 0) return Shape(ShapeKind.freehand, drawn);
  final diagonal = _bounds(drawn).size.bottomRight(Offset.zero).distance;

  final line = _asLine(drawn, length);
  if (line != null) return line;

  // Anfang und Ende treffen sich selten genau, oft laufen sie übereinander.
  const samples = 128;
  final points = _resample(drawn, samples);
  const reach = samples ~/ 6;
  var from = 0, to = samples - 1;
  var gap = (points[from] - points[to]).distance;
  for (var i = 0; i < reach; i++) {
    for (var j = samples - reach; j < samples; j++) {
      final distance = (points[i] - points[j]).distance;
      if (distance < gap) (from, to, gap) = (i, j, distance);
    }
  }
  if (gap > diagonal * 0.2) return _smooth(drawn, length, diagonal);

  final ring = _resample([
    ...points.getRange(from, to + 1),
    points[from],
  ], samples + 1)..removeLast();

  final corners = _corners(ring, diagonal);
  final vertices = _refine(ring, corners, diagonal);
  final turns = _turns(vertices);
  final fullTurn = turns.fold(0.0, (sum, turn) => sum + turn).abs();
  if (vertices.length == 5 &&
      fullTurn > 3 * math.pi &&
      turns.every((turn) => turn.abs() > 100 * _degree)) {
    // In einem Zug mit sich kreuzenden Linien.
    final step = turns.first.sign * 144 * _degree;
    return _regular(ShapeKind.star, vertices, step);
  }

  final (ellipse, axes) = _fitEllipse(ring);
  final scale = math.sqrt(axes.dx * axes.dy);
  // Fast flach: ein Strich hin und zurück.
  if (scale < diagonal * 0.05) return _smooth(drawn, length, diagonal);
  final ellipseError = _outlineError(ring, ellipse.points) / scale;
  final isStar = _isStar(turns);
  if (isStar || (vertices.length >= 3 && vertices.length <= 6)) {
    final error = _outlineError(ring, vertices) / scale;
    if (error < 0.1 && error * 1.4 < ellipseError) {
      return isStar ? _star(vertices) : _polygon(vertices);
    }
  }
  if (ellipseError < 0.12) return ellipse;
  return _smooth(ring, length, diagonal, closed: true);
}

// Formen ---------------------------------------------------------------------

Shape? _asLine(List<Offset> drawn, double length) {
  final chord = drawn.last - drawn.first;
  if (chord.distance < length * 0.88) return null;
  for (final p in drawn) {
    if (_segmentDistance(p, drawn.first, drawn.last) > chord.distance * 0.06) {
      return null;
    }
  }
  final middle = (drawn.first + drawn.last) / 2;
  final half = rotate(chord / 2, _snapBy(chord.direction));
  return Shape(ShapeKind.line, [middle - half, middle + half], sharp: true);
}

/// Ellipse mit denselben Flächenmomenten wie die Hülle, dazu ihre Halbachsen.
(Shape, Offset) _fitEllipse(List<Offset> ring) {
  final hull = _hull(ring);
  final origin = hull.first;
  var area = 0.0, sx = 0.0, sy = 0.0, sxx = 0.0, syy = 0.0, sxy = 0.0;
  for (var i = 0; i < hull.length; i++) {
    final a = hull[i] - origin, b = hull[(i + 1) % hull.length] - origin;
    final cross = _cross(a, b);
    area += cross / 2;
    sx += (a.dx + b.dx) * cross / 6;
    sy += (a.dy + b.dy) * cross / 6;
    sxx += (a.dx * a.dx + a.dx * b.dx + b.dx * b.dx) * cross / 12;
    syy += (a.dy * a.dy + a.dy * b.dy + b.dy * b.dy) * cross / 12;
    sxy +=
        (a.dx * b.dy + 2 * a.dx * a.dy + 2 * b.dx * b.dy + b.dx * a.dy) *
        cross /
        24;
  }
  if (area.abs() < 1e-9) {
    return (Shape(ShapeKind.freehand, ring, closed: true), Offset.zero);
  }
  final cx = sx / area, cy = sy / area;
  final vx = sxx / area - cx * cx, vy = syy / area - cy * cy;
  final vxy = sxy / area - cx * cy;
  final middle = (vx + vy) / 2;
  final spread = math.sqrt(math.pow((vx - vy) / 2, 2) + vxy * vxy);
  var a = 2 * math.sqrt(middle + spread);
  var b = 2 * math.sqrt(math.max(0, middle - spread));
  var angle = math.atan2(2 * vxy, vx - vy) / 2;
  final isCircle = b / a > 0.84;
  if (isCircle) {
    a = b = math.sqrt(a * b);
    angle = 0;
  } else {
    angle += _snapBy(angle, tolerance: 10 * _degree);
  }
  final center = origin + Offset(cx, cy);
  const steps = 72;
  return (
    Shape(isCircle ? ShapeKind.circle : ShapeKind.ellipse, [
      for (var i = 0; i < steps; i++)
        center +
            rotate(
              Offset(
                a * math.cos(i * 2 * math.pi / steps),
                b * math.sin(i * 2 * math.pi / steps),
              ),
              angle,
            ),
    ], closed: true),
    Offset(a, b),
  );
}

Shape _polygon(List<Offset> v) => switch (v.length) {
  3 => _triangle(v),
  4 => _quad(v),
  _ => _evenPolygon(v),
};

Shape _triangle(List<Offset> v) {
  if (_isEven(_sides(v), 0.13)) {
    return _regular(ShapeKind.triangle, v, _turnSign(v) * 120 * _degree);
  }
  var result = [...v];
  for (var i = 0; i < 3; i++) {
    final apex = v[i], b = v[(i + 1) % 3], c = v[(i + 2) % 3];
    final toB = b - apex, toC = c - apex;
    if (_isEven([toB.distance, toC.distance], 0.06)) {
      // Gleichschenklig: Grundseite quer zur Achse.
      final foot = (b + c) / 2;
      final axis = (foot - apex) / (foot - apex).distance;
      final side = Offset(-axis.dy, axis.dx) * ((b - c).distance / 2);
      final sign = _cross(axis, toB) > 0 ? 1.0 : -1.0;
      result = [apex, foot + side * sign, foot - side * sign];
      break;
    }
    final angle = _turn(toB, toC);
    if ((angle.abs() - math.pi / 2).abs() < 8 * _degree) {
      final right = Offset(-toB.dy, toB.dx) / toB.distance;
      result = [apex, b, apex + right * (toC.distance * angle.sign)];
      break;
    }
  }
  // Die Seite, die am ehesten waagerecht oder senkrecht ist, wird es ganz.
  var by = 0.0;
  for (var i = 0; i < 3; i++) {
    final snap = _snapBy((result[(i + 1) % 3] - result[i]).direction);
    if (snap != 0 && (by == 0 || snap.abs() < by.abs())) by = snap;
  }
  return Shape(
    ShapeKind.triangle,
    _rotateAll(result, by),
    closed: true,
    sharp: true,
  );
}

Shape _quad(List<Offset> v) {
  final center = _mean(v);
  final sides = _sides(v);
  if (_turns(v).every((t) => (t.abs() - math.pi / 2).abs() < 20 * _degree)) {
    // Richtung aller Seiten, um Vierteldrehungen bereinigt.
    var sum = Offset.zero;
    for (var i = 0; i < 4; i++) {
      final direction = (v[(i + 1) % 4] - v[i]).direction;
      sum += Offset.fromDirection(direction * 4, sides[i]);
    }
    var angle = sum.direction / 4;
    // Auf die Richtung der ersten Seite bringen, damit Breite und Höhe passen.
    final first = (v[1] - v[0]).direction;
    angle += ((first - angle) / (math.pi / 2)).round() * math.pi / 2;
    angle += _snapBy(angle, tolerance: 10 * _degree);
    var width = (sides[0] + sides[2]) / 2, height = (sides[1] + sides[3]) / 2;
    final isSquare = _isEven([width, height], 0.07);
    if (isSquare) width = height = (width + height) / 2;
    return Shape(
      isSquare ? ShapeKind.square : ShapeKind.rectangle,
      [
        for (final (x, y) in const [(-1, -1), (1, -1), (1, 1), (-1, 1)])
          center + rotate(Offset(x * width / 2, y * height / 2), angle),
      ],
      closed: true,
      sharp: true,
    );
  }
  if (_isEven(sides, 0.2)) {
    final long = (v[2] - v[0]) / 2, short = (v[3] - v[1]) / 2;
    var angle = long.direction;
    angle += _snapBy(angle, tolerance: 10 * _degree);
    final a = Offset.fromDirection(angle, long.distance);
    final b = Offset.fromDirection(angle + math.pi / 2, short.distance);
    return Shape(
      ShapeKind.rhombus,
      [center - a, center - b, center + a, center + b],
      closed: true,
      sharp: true,
    );
  }
  return Shape(ShapeKind.polygon, v, closed: true, sharp: true);
}

Shape _evenPolygon(List<Offset> v) {
  final center = _mean(v);
  final radii = [for (final p in v) (p - center).distance];
  if (_isEven(radii, 0.2) && _isEven(_sides(v), 0.3)) {
    return _regular(
      ShapeKind.polygon,
      v,
      _turnSign(v) * 2 * math.pi / v.length,
    );
  }
  return Shape(ShapeKind.polygon, v, closed: true, sharp: true);
}

/// Abwechselnd Spitzen und Kerben.
bool _isStar(List<double> turns) {
  if (turns.length < 8 || turns.length > 16 || turns.length.isOdd) return false;
  for (var i = 0; i < turns.length; i++) {
    if (turns[i].sign == turns[(i + 1) % turns.length].sign) return false;
  }
  return true;
}

Shape _star(List<Offset> v) {
  final center = _mean(v);
  double radius(int start) {
    var sum = 0.0;
    for (var i = start; i < v.length; i += 2) {
      sum += (v[i] - center).distance;
    }
    return sum / (v.length / 2);
  }

  final even = radius(0), odd = radius(1);
  final tips = [for (var i = even > odd ? 0 : 1; i < v.length; i += 2) v[i]];
  final step = _turnSign(tips) * 2 * math.pi / tips.length;
  final outer = _regular(ShapeKind.star, tips, step, center: center).points;
  var ratio = math.min(even, odd) / math.max(even, odd);
  // Beim klassischen Stern liegen gegenüberliegende Kanten auf einer Geraden.
  final classic =
      math.cos(2 * math.pi / tips.length) / math.cos(math.pi / tips.length);
  if ((ratio - classic).abs() < 0.1) ratio = classic;
  return Shape(
    ShapeKind.star,
    [
      for (final tip in outer) ...[
        tip,
        center + rotate(tip - center, step / 2) * ratio,
      ],
    ],
    closed: true,
    sharp: true,
  );
}

/// Regelmäßiges Vieleck; [step] ist der Winkel von Ecke zu Ecke.
Shape _regular(ShapeKind kind, List<Offset> v, double step, {Offset? center}) {
  final middle = center ?? _mean(v);
  var radius = 0.0;
  var direction = Offset.zero;
  for (final (i, p) in v.indexed) {
    final arm = p - middle;
    radius += arm.distance / v.length;
    direction += Offset.fromDirection(arm.direction - i * step);
  }
  var start = direction.direction;
  // Aufrecht: Oben liegt eine Ecke oder die Mitte einer Seite.
  final period = math.pi / v.length;
  start += _snapBy(
    start + math.pi / 2,
    period: period,
    tolerance: math.min(10 * _degree, period / 3),
  );
  return Shape(
    kind,
    [
      for (var i = 0; i < v.length; i++)
        middle + Offset.fromDirection(start + i * step, radius),
    ],
    closed: true,
    sharp: true,
  );
}

Shape _smooth(
  List<Offset> drawn,
  double length,
  double diagonal, {
  bool closed = false,
}) {
  final count = (length / diagonal * 64).round().clamp(32, 600);
  var points = _resample(closed ? [...drawn, drawn.first] : drawn, count);
  if (closed) points.removeLast();
  final n = points.length;
  const reach = 5;
  points = [
    for (var i = 0; i < n; i++)
      () {
        // Zum Rand hin schmaler, damit Anfang und Ende bleiben, wo sie sind.
        final r = closed ? reach : math.min(reach, math.min(i, n - 1 - i));
        var sum = Offset.zero, weights = 0.0;
        for (var k = -r; k <= r; k++) {
          final weight = math.exp(-k * k / 12);
          sum += points[(i + k) % n] * weight;
          weights += weight;
        }
        return sum / weights;
      }(),
  ];
  return Shape(ShapeKind.freehand, points, closed: closed);
}

// Ecken ----------------------------------------------------------------------

/// Nummern der Ecken von [ring], grobe Abweichungen zählen, Zittern nicht.
List<int> _corners(List<Offset> ring, double diagonal) {
  final center = _mean(ring);
  int farthest(Offset from) {
    var best = 0;
    for (var i = 1; i < ring.length; i++) {
      if ((ring[i] - from).distance > (ring[best] - from).distance) best = i;
    }
    return best;
  }

  final a = farthest(center), b = farthest(ring[a]);
  final first = math.min(a, b), second = math.max(a, b);
  final n = ring.length;
  final corners = <int>[];
  void split(int from, int to) {
    var far = -1, distance = diagonal * 0.055;
    for (var i = from + 1; i < to; i++) {
      final d = _segmentDistance(ring[i % n], ring[from % n], ring[to % n]);
      if (d > distance) (far, distance) = (i, d);
    }
    if (far < 0) return;
    split(from, far);
    corners.add(far % n);
    split(far, to);
  }

  corners.add(first);
  split(first, second);
  corners.add(second);
  split(second, first + n);
  corners.sort();

  // Runde Ecken liefern zwei Punkte dicht beieinander.
  for (var i = 0; corners.length > 3 && i < corners.length;) {
    final next = (i + 1) % corners.length;
    final steps = (corners[next] - corners[i]) % n;
    if (steps < n * 0.05) {
      corners[i] = (corners[i] + steps ~/ 2) % n;
      corners.removeAt(next);
      i = 0;
    } else {
      i++;
    }
  }
  corners.sort();

  while (corners.length > 3) {
    final turns = _turns([for (final i in corners) ring[i]]);
    var flat = 0;
    for (var i = 1; i < turns.length; i++) {
      if (turns[i].abs() < turns[flat].abs()) flat = i;
    }
    if (turns[flat].abs() > 25 * _degree) break;
    corners.removeAt(flat);
  }
  return corners;
}

/// Legt durch jede Seite eine Gerade; ihre Schnittpunkte sind die Ecken.
List<Offset> _refine(List<Offset> ring, List<int> corners, double diagonal) {
  final n = ring.length, count = corners.length;
  final lines = <(Offset, Offset)?>[];
  for (var k = 0; k < count; k++) {
    final from = corners[k];
    final steps = (corners[(k + 1) % count] - from) % n;
    final side = [
      for (var i = (steps * 0.15).ceil(); i <= (steps * 0.85).floor(); i++)
        ring[(from + i) % n],
    ];
    if (side.length < 3) {
      lines.add(null);
      continue;
    }
    final middle = _mean(side);
    var xx = 0.0, yy = 0.0, xy = 0.0;
    for (final p in side) {
      final d = p - middle;
      xx += d.dx * d.dx;
      yy += d.dy * d.dy;
      xy += d.dx * d.dy;
    }
    lines.add((middle, Offset.fromDirection(math.atan2(2 * xy, xx - yy) / 2)));
  }
  return [
    for (var k = 0; k < count; k++)
      () {
        final corner = ring[corners[k]];
        final before = lines[(k - 1) % count], after = lines[k];
        if (before == null || after == null) return corner;
        final cross = _cross(before.$2, after.$2);
        if (cross.abs() < 0.2) return corner;
        final t = _cross(after.$1 - before.$1, after.$2) / cross;
        final point = before.$1 + before.$2 * t;
        return (point - corner).distance < diagonal * 0.12 ? point : corner;
      }(),
  ];
}

// Geometrie ------------------------------------------------------------------

double _cross(Offset a, Offset b) => a.dx * b.dy - a.dy * b.dx;

double _turn(Offset a, Offset b) =>
    math.atan2(_cross(a, b), a.dx * b.dx + a.dy * b.dy);

/// Richtungsänderung an jeder Ecke.
List<double> _turns(List<Offset> v) => [
  for (var i = 0; i < v.length; i++)
    _turn(v[i] - v[(i - 1) % v.length], v[(i + 1) % v.length] - v[i]),
];

double _turnSign(List<Offset> v) =>
    _turns(v).fold(0.0, (sum, turn) => sum + turn) < 0 ? -1 : 1;

List<double> _sides(List<Offset> v) => [
  for (var i = 0; i < v.length; i++) (v[(i + 1) % v.length] - v[i]).distance,
];

/// Alle Werte weichen höchstens um den Anteil [tolerance] vom Mittel ab.
bool _isEven(List<double> values, double tolerance) {
  final mean = values.reduce((a, b) => a + b) / values.length;
  return values.every((v) => (v - mean).abs() <= mean * tolerance);
}

Offset _mean(List<Offset> points) =>
    points.reduce((a, b) => a + b) / points.length.toDouble();

/// Drehung bis zum nächsten Vielfachen von [period], 0 außerhalb der Toleranz.
double _snapBy(
  double angle, {
  double period = math.pi / 2,
  double tolerance = 6 * _degree,
}) {
  final by = (angle / period).round() * period - angle;
  return by.abs() < tolerance ? by : 0;
}

List<Offset> _rotateAll(List<Offset> points, double angle) {
  final center = _mean(points);
  return [for (final p in points) center + rotate(p - center, angle)];
}

double _length(List<Offset> points) {
  var length = 0.0;
  for (var i = 1; i < points.length; i++) {
    length += (points[i] - points[i - 1]).distance;
  }
  return length;
}

Rect _bounds(List<Offset> points) {
  var rect = Rect.fromPoints(points.first, points.first);
  for (final p in points) {
    rect = rect.expandToInclude(Rect.fromPoints(p, p));
  }
  return rect;
}

double _segmentDistance(Offset p, Offset a, Offset b) {
  final ab = b - a, ap = p - a;
  if (ab.distanceSquared == 0) return ap.distance;
  final t = ((ap.dx * ab.dx + ap.dy * ab.dy) / ab.distanceSquared).clamp(0, 1);
  return (ap - ab * t.toDouble()).distance;
}

/// Mittlerer Abstand der Punkte vom Umriss.
double _outlineError(List<Offset> points, List<Offset> outline) {
  var sum = 0.0;
  for (final p in points) {
    var nearest = double.infinity;
    for (var i = 0; i < outline.length; i++) {
      nearest = math.min(
        nearest,
        _segmentDistance(p, outline[i], outline[(i + 1) % outline.length]),
      );
    }
    sum += nearest;
  }
  return sum / points.length;
}

/// [count] Punkte in gleichen Abständen entlang des Zugs.
List<Offset> _resample(List<Offset> points, int count) {
  final step = _length(points) / (count - 1);
  final result = [points.first];
  var walked = 0.0;
  for (var i = 1; i < points.length; i++) {
    final a = points[i - 1], b = points[i];
    final d = (b - a).distance;
    while (d > 0 &&
        result.length < count - 1 &&
        walked + d >= step * result.length) {
      result.add(a + (b - a) * ((step * result.length - walked) / d));
    }
    walked += d;
  }
  while (result.length < count) {
    result.add(points.last);
  }
  return result;
}

List<Offset> _hull(List<Offset> points) {
  final sorted = [
    ...points,
  ]..sort((a, b) => a.dx != b.dx ? a.dx.compareTo(b.dx) : a.dy.compareTo(b.dy));
  List<Offset> half(Iterable<Offset> points) {
    final chain = <Offset>[];
    for (final p in points) {
      while (chain.length > 1 &&
          _cross(chain.last - chain[chain.length - 2], p - chain.last) <= 0) {
        chain.removeLast();
      }
      chain.add(p);
    }
    return chain..removeLast();
  }

  return [...half(sorted), ...half(sorted.reversed)];
}
