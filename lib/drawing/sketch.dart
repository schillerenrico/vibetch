import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import 'soft_mix.dart';
import 'stroke.dart';

/// Bild samt Strichen, Rückgängig und Wiederholen. Das Original bleibt
/// unverändert, gerechnet wird in Bildpixeln.
class Sketch extends ChangeNotifier {
  /// So viele der letzten Striche werden einzeln gezeichnet, ältere stecken in
  /// [_flat]. Hält das Zeichnen auch nach Hunderten Strichen flüssig.
  static const _loose = 20;

  /// Weiche Kanten kosten beim Zeichnen deutlich mehr.
  static const _looseSoft = 4;

  ui.Image _base;
  String? _path;
  ui.Image? _flat;
  int _flatCount = 0;
  final _strokes = <Stroke>[];
  final _undone = <Stroke>[];

  /// Helligkeit, die weichen Strichen beim Mischen fehlt, siehe [SoftMix]. Gilt,
  /// solange darunter dasselbe liegt, also auch über Rückgängig und Wiederholen hinweg.
  final _lights = <Stroke, ui.Image>{};
  Stroke? _live;

  /// Bild unter dem laufenden Strich, wenn er damit gemischt wird.
  ui.Image? _under;

  /// Große Bilder werden dafür verkleinert, sonst ruckelt das Zeichnen. Genau
  /// gerechnet wird beim Loslassen.
  double get _liveScale =>
      math.min(1, math.sqrt(_livePixels / (_base.width * _base.height)));

  static final _livePixels = defaultTargetPlatform == TargetPlatform.android
      ? 960 * 540
      : 1920 * 1080;
  final _liveChanges = _Signal();
  Stroke? _savedTop;

  Sketch.blank() : _base = _blankImage();

  static ui.Image _blankImage() {
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawColor(const ui.Color(0xFFFFFFFF), ui.BlendMode.src);
    final picture = recorder.endRecording();
    final image = picture.toImageSync(1920, 1080);
    picture.dispose();
    return image;
  }

  /// Pfad des geöffneten Bilds, null beim leeren Blatt.
  String? get path => _path;
  ui.Size get size => ui.Size(_base.width.toDouble(), _base.height.toDouble());
  bool get canUndo => _strokes.isNotEmpty;
  bool get canRedo => _undone.isNotEmpty;

  /// Der oberste Strich kennzeichnet den Stand eindeutig, auch nach
  /// Rückgängig und Wiederholen.
  bool get isDirty => !identical(top, _savedTop);
  Stroke? get top => _strokes.lastOrNull;
  int get strokeCount => _strokes.length;

  /// Strich, der gerade gezogen wird.
  Stroke? get live => _live;

  /// Meldet jeden neuen Punkt; [Sketch] selbst nur fertige Änderungen, damit
  /// das Bild darunter beim Zeichnen nicht jedes Mal neu aufgebaut wird.
  Listenable get liveChanges => _liveChanges;

  void load(ui.Image image, String path) {
    _dropFlat();
    _dropLights();
    _base.dispose();
    _base = image;
    _path = path;
    _strokes.clear();
    _undone.clear();
    _endLive();
    _savedTop = null;
    notifyListeners();
  }

  void begin(Stroke stroke) {
    _endLive();
    _live = stroke;
    if (SoftMix.applies(stroke)) {
      _under = SoftMix.picture(
        ui.Offset.zero & size,
        (canvas) =>
            _paint(canvas, _strokes.length, quality: ui.FilterQuality.medium),
        scale: _liveScale,
      );
    }
    _liveChanges.send();
  }

  void extend(ui.Offset point) {
    _live?.add(point);
    _liveChanges.send();
  }

  void cancel() {
    if (_live == null) return;
    _endLive();
    _liveChanges.send();
  }

  /// Übernimmt [stroke] anstelle des laufenden Strichs. Neben dem Bild
  /// Gezeichnetes zählt nicht.
  void commit(Stroke stroke) {
    _endLive();
    _liveChanges.send();
    if (stroke.bounds.overlaps(ui.Offset.zero & size)) {
      _undone.forEach(_forget);
      _undone.clear();
      _strokes.add(stroke);
      _mix();
      final keep = _keep;
      if (_strokes.length - _flatCount > keep * 2) {
        _flatten(_strokes.length - keep);
      }
    }
    notifyListeners();
  }

  void undo() {
    if (!canUndo || _live != null) return;
    _undone.add(_strokes.removeLast());
    if (_strokes.length < _flatCount) {
      _dropFlat();
      // In Schritten, damit nie viele dieser Bilder zugleich im Speicher
      // liegen.
      while (_strokes.length - _flatCount > _keep * 2) {
        _flatten(_flatCount + _keep);
      }
      _mix();
    }
    notifyListeners();
  }

  void redo() {
    if (!canRedo || _live != null) return;
    _strokes.add(_undone.removeLast());
    _mix();
    notifyListeners();
  }

  void markSaved(Stroke? top) {
    _savedTop = top;
    notifyListeners();
  }

  int get _keep => _strokes.skip(_flatCount).any((stroke) => stroke.isSoft)
      ? _looseSoft
      : _loose;

  void _dropFlat() {
    _flat?.dispose();
    _flat = null;
    _flatCount = 0;
  }

  void _dropLights() {
    for (final image in _lights.values) {
      image.dispose();
    }
    _lights.clear();
  }

  void _forget(Stroke stroke) => _lights.remove(stroke)?.dispose();

  void _endLive() {
    _live = null;
    _under?.dispose();
    _under = null;
  }

  /// Mischt die weichen unter den einzeln gezeichneten Strichen, von unten
  /// nach oben.
  void _mix([int? count]) {
    for (var i = _flatCount; i < (count ?? _strokes.length); i++) {
      final stroke = _strokes[i];
      if (!SoftMix.applies(stroke) || _lights.containsKey(stroke)) continue;
      final area = SoftMix.area(stroke, size);
      if (area.isEmpty) continue;
      final under = _snapshot(area, i);
      _lights[stroke] = SoftMix.render(stroke, area, under, area.topLeft);
      under.dispose();
    }
  }

  ui.Image _snapshot(ui.Rect area, [int? count]) => SoftMix.picture(
    area,
    (canvas) => _paint(canvas, count ?? _strokes.length),
  );

  void _flatten(int count) {
    _mix(count);
    final flat = _snapshot(ui.Offset.zero & size, count);
    _strokes.getRange(_flatCount, count).forEach(_forget);
    _flat?.dispose();
    _flat = flat;
    _flatCount = count;
  }

  static ui.Picture _record(void Function(ui.Canvas canvas) draw) {
    final recorder = ui.PictureRecorder();
    draw(ui.Canvas(recorder));
    return recorder.endRecording();
  }

  /// Zeichnet Bild und fertige Striche ab der Ecke oben links.
  void paint(
    ui.Canvas canvas, {
    ui.FilterQuality quality = ui.FilterQuality.none,
  }) {
    canvas.save();
    canvas.clipRect(ui.Offset.zero & size);
    _paint(canvas, _strokes.length, quality: quality);
    canvas.restore();
  }

  /// Zeichnet den laufenden Strich, gehört über [paint].
  void paintLive(ui.Canvas canvas) {
    final live = _live;
    if (live == null) return;
    canvas.save();
    canvas.clipRect(ui.Offset.zero & size);
    final under = _under;
    if (under == null) {
      live.paint(canvas);
    } else {
      final area = SoftMix.area(live, size);
      if (!area.isEmpty) {
        final light = SoftMix.render(
          live,
          area,
          under,
          ui.Offset.zero,
          scale: _liveScale,
        );
        SoftMix.paint(
          canvas,
          live,
          light,
          area.topLeft,
          ui.FilterQuality.medium,
          scale: _liveScale,
        );
        light.dispose();
      }
    }
    canvas.restore();
  }

  void _paint(
    ui.Canvas canvas,
    int count, {
    ui.FilterQuality quality = ui.FilterQuality.none,
  }) {
    final paint = ui.Paint()..filterQuality = quality;
    canvas.drawImage(_flat ?? _base, ui.Offset.zero, paint);
    for (final stroke in _strokes.getRange(_flatCount, count)) {
      final light = _lights[stroke];
      if (light == null) {
        stroke.paint(canvas);
      } else {
        SoftMix.paint(
          canvas,
          stroke,
          light,
          SoftMix.area(stroke, size).topLeft,
          quality,
        );
      }
    }
  }

  /// Bild mit allen Strichen in voller Auflösung.
  Future<ui.Image> render() async {
    final picture = _record((canvas) => _paint(canvas, _strokes.length));
    try {
      return await picture.toImage(_base.width, _base.height);
    } finally {
      picture.dispose();
    }
  }

  /// Farbe eines Bildpunkts samt Strichen; null neben dem Bild und an
  /// durchsichtigen Stellen.
  Future<ui.Color?> colorAt(ui.Offset point) async {
    if (!(ui.Offset.zero & size).contains(point)) return null;
    final picture = _record((canvas) {
      canvas.translate(-point.dx.floorToDouble(), -point.dy.floorToDouble());
      _paint(canvas, _strokes.length);
    });
    final pixel = await picture.toImage(1, 1);
    picture.dispose();
    final data = await pixel.toByteData(
      format: ui.ImageByteFormat.rawStraightRgba,
    );
    pixel.dispose();
    if (data == null || data.getUint8(3) == 0) return null;
    return ui.Color.fromARGB(
      255,
      data.getUint8(0),
      data.getUint8(1),
      data.getUint8(2),
    );
  }

  @override
  void dispose() {
    _dropFlat();
    _dropLights();
    _endLive();
    _base.dispose();
    _liveChanges.dispose();
    super.dispose();
  }
}

class _Signal extends ChangeNotifier {
  void send() => notifyListeners();
}
