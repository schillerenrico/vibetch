import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:vibetch/drawing/shape_recognizer.dart';
import 'package:vibetch/drawing/stroke.dart' show rotate;

/// Zeichnet einen Linienzug wie von Hand: langsames Wackeln, Zittern und ein
/// Ende, das nicht genau auf den Anfang trifft.
List<Offset> byHand(
  List<Offset> corners, {
  bool closed = true,
  int seed = 1,
  double wobble = 5,
  double missed = 8,
}) {
  final random = math.Random(seed);
  final phase = random.nextDouble() * 6;
  final path = [...corners, if (closed) corners.first];
  final points = <Offset>[];
  for (var i = 1; i < path.length; i++) {
    final steps = math.max(1, (path[i] - path[i - 1]).distance ~/ 6);
    for (var s = 0; s < steps; s++) {
      points.add(Offset.lerp(path[i - 1], path[i], s / steps)!);
    }
  }
  points.add(path.last);
  return [
    for (final (i, p) in points.indexed)
      p +
          Offset(math.sin(i / 9 + phase), math.cos(i / 11 + phase)) * wobble +
          Offset(random.nextDouble() - 0.5, random.nextDouble() - 0.5) * 2 +
          Offset(missed, missed / 2) * (i / points.length),
  ];
}

List<Offset> ring(int count, double a, double b, {double start = 0}) => [
  for (var i = 0; i < count; i++)
    const Offset(400, 300) +
        Offset(
          a * math.cos(start + i * 2 * math.pi / count),
          b * math.sin(start + i * 2 * math.pi / count),
        ),
];

List<Offset> star(int tips, {double inner = 0.4}) => [
  for (var i = 0; i < tips * 2; i++)
    const Offset(400, 300) +
        Offset.fromDirection(
          -math.pi / 2 + i * math.pi / tips,
          i.isEven ? 150 : 150 * inner,
        ),
];

const square = [
  Offset(200, 200),
  Offset(400, 200),
  Offset(400, 400),
  Offset(200, 400),
];

void main() {
  final cases = <String, (List<Offset>, ShapeKind, int?)>{
    'Kreis': (ring(60, 150, 150), ShapeKind.circle, null),
    'Ellipse': (ring(60, 200, 110), ShapeKind.ellipse, null),
    'schräge Ellipse': (
      [
        for (final p in ring(60, 200, 100))
          rotate(p - const Offset(400, 300), 0.6) + const Offset(400, 300),
      ],
      ShapeKind.ellipse,
      null,
    ),
    'Quadrat': (square, ShapeKind.square, 4),
    'Rechteck': (
      const [
        Offset(100, 200),
        Offset(500, 200),
        Offset(500, 380),
        Offset(100, 380),
      ],
      ShapeKind.rectangle,
      4,
    ),
    'gleichseitiges Dreieck': (
      ring(3, 150, 150, start: -math.pi / 2),
      ShapeKind.triangle,
      3,
    ),
    'schiefes Dreieck': (
      const [Offset(100, 400), Offset(500, 400), Offset(180, 150)],
      ShapeKind.triangle,
      3,
    ),
    'Raute': (
      const [
        Offset(300, 100),
        Offset(400, 280),
        Offset(300, 460),
        Offset(200, 280),
      ],
      ShapeKind.rhombus,
      4,
    ),
    'Fünfeck': (ring(5, 150, 150, start: -math.pi / 2), ShapeKind.polygon, 5),
    'Sechseck': (ring(6, 150, 150), ShapeKind.polygon, 6),
    'Stern': (star(5), ShapeKind.star, 10),
    'Stern mit sechs Spitzen': (star(6, inner: 0.5), ShapeKind.star, 12),
    'Stern in einem Zug': (
      [
        for (var i = 0; i < 5; i++)
          const Offset(400, 300) +
              Offset.fromDirection(-math.pi / 2 + i * 4 * math.pi / 5, 150),
      ],
      ShapeKind.star,
      5,
    ),
  };

  for (final MapEntry(key: name, value: (corners, kind, count))
      in cases.entries) {
    test('$name, freihändig in beide Richtungen', () {
      final wrong = <String>[];
      for (var seed = 0; seed < 40; seed++) {
        final drawn = byHand(
          seed.isEven ? corners : corners.reversed.toList(),
          seed: seed,
        );
        final shape = recognizeShape(drawn);
        if (shape.kind != kind ||
            !shape.closed ||
            (count != null && shape.points.length != count)) {
          wrong.add('$seed: ${shape.kind.name} ${shape.points.length}');
        }
      }
      expect(wrong, isEmpty);
    });
  }

  test('Quadrat wird gerade und bleibt an seinem Platz', () {
    final shape = recognizeShape(byHand(square));
    final p = shape.points;
    for (var i = 0; i < 4; i++) {
      final side = p[(i + 1) % 4] - p[i];
      expect(math.min(side.dx.abs(), side.dy.abs()), closeTo(0, 0.01));
      expect(side.distance, closeTo(200, 20));
    }
    final center = p.reduce((a, b) => a + b) / 4;
    expect((center - const Offset(300, 300)).distance, lessThan(15));
  });

  test('Gerade gilt aus Sicht des Betrachters', () {
    const view = 0.5;
    final drawn = [
      for (final p in byHand(const [
        Offset(100, 100),
        Offset(400, 112),
      ], closed: false))
        rotate(p, -view),
    ];
    final line = recognizeShape(drawn, viewRotation: view);
    expect(line.kind, ShapeKind.line);
    final seen = rotate(line.points.last - line.points.first, view);
    expect(seen.dy, closeTo(0, 0.01));
  });

  test('offene Bögen werden nur geglättet, die Enden bleiben', () {
    final drawn = byHand(ring(60, 150, 150).sublist(0, 35), closed: false);
    final shape = recognizeShape(drawn);
    expect(shape.kind, ShapeKind.freehand);
    expect(shape.closed, isFalse);
    expect((shape.points.first - drawn.first).distance, lessThan(0.01));
    expect((shape.points.last - drawn.last).distance, lessThan(0.01));
  });

  test('Tupfer und winzige Züge stürzen nicht ab', () {
    const p = Offset(5, 5);
    for (final points in [
      [p],
      [p, p],
      [p, p, p, p],
      [p, const Offset(6, 5), p],
      [p, const Offset(6, 5), const Offset(6, 6), p],
    ]) {
      final shape = recognizeShape(points);
      expect(shape.points, isNotEmpty);
      expect(shape.points.every((p) => p.isFinite), isTrue);
    }
  });
}
