import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import 'soft_mix.dart';
import 'stroke.dart';

/// Stand eines Bilds zwischen zwei Zuschnitten.
class _Page {
  final ui.Image base;
  final List<Stroke> strokes;
  final List<Stroke> undone;

  /// Kennzeichnet einen Zuschnitt, null beim geöffneten Bild.
  final Object? cut;
  const _Page(this.base, this.cut, this.strokes, this.undone);
}

/// Bild samt Strichen und Zuschnitten, Rückgängig und Wiederholen. Das Original
/// bleibt unverändert, gerechnet wird in Bildpixeln.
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

  /// Bild mit den ersten [_mergedCount] Strichen für die Anzeige von nahem,
  /// siehe [_merge].
  ui.Image? _merged;
  int _mergedCount = 0;

  /// Darunter sind auch weiche Kanten schnell gezeichnet.
  static const _mergeZoom = 0.6;

  /// Noch größere Bilder bräuchten dafür zu viel Speicher.
  static const _mergePixels = 32 * 1000 * 1000;
  final _strokes = <Stroke>[];
  final _undone = <Stroke>[];

  /// So viele Zuschnitte lassen sich zurücknehmen, jeder behält sein Bild im
  /// Speicher.
  static const _maxCuts = 5;

  /// Bilder vor den Zuschnitten und die zurückgenommenen, das nächste zuletzt.
  final _earlier = <_Page>[];
  final _later = <_Page>[];
  Object? _cut;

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
  Object? _saved;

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
  bool get canUndo => _strokes.isNotEmpty || _earlier.isNotEmpty;
  bool get canRedo => _undone.isNotEmpty || _later.isNotEmpty;

  /// Der oberste Strich oder der Zuschnitt darunter kennzeichnet den Stand
  /// eindeutig, auch nach Rückgängig und Wiederholen.
  Object? get state => top ?? _cut;
  bool get isDirty => !identical(state, _saved);
  Stroke? get top => _strokes.lastOrNull;
  int get strokeCount => _strokes.length;

  /// Strich, der gerade gezogen wird.
  Stroke? get live => _live;

  /// Meldet jeden neuen Punkt; [Sketch] selbst nur fertige Änderungen, damit
  /// das Bild darunter beim Zeichnen nicht jedes Mal neu aufgebaut wird.
  Listenable get liveChanges => _liveChanges;

  void load(ui.Image image, String path) {
    _dropFlat();
    _dropMerged();
    _dropLights();
    _base.dispose();
    _base = image;
    _path = path;
    _strokes.clear();
    _undone.clear();
    _dropPages(_earlier);
    _dropPages(_later);
    _cut = null;
    _endLive();
    _saved = null;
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
      _dropUndone();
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
    if (_strokes.isEmpty) {
      _later.add(_Page(_base, _cut, const [], [..._undone]));
      return _turnTo(_earlier.removeLast());
    }
    _undone.add(_strokes.removeLast());
    _dropMerged();
    if (_strokes.length < _flatCount) {
      _dropFlat();
      _rebuild();
    }
    notifyListeners();
  }

  /// In Schritten, damit nie viele der Bilder für [_mix] zugleich im Speicher
  /// liegen.
  void _rebuild() {
    while (_strokes.length - _flatCount > _keep * 2) {
      _flatten(_flatCount + _keep);
    }
    _mix();
  }

  void redo() {
    if (!canRedo || _live != null) return;
    if (_undone.isEmpty) {
      _earlier.add(_Page(_base, _cut, [..._strokes], const []));
      return _turnTo(_later.removeLast());
    }
    _strokes.add(_undone.removeLast());
    _mix();
    notifyListeners();
  }

  /// Macht den Ausschnitt um [center] zum neuen Bild. [extent] ist seine Größe
  /// in Bildpixeln, [rotation] die Drehung des Bilds darin.
  /// Liefert false, wenn dabei nichts wegfiele.
  bool crop({
    required ui.Offset center,
    required ui.Size extent,
    required double rotation,
  }) {
    final image = _cutOut(center, extent, rotation);
    if (image == null) return false;
    _endLive();
    _dropUndone();
    _earlier.add(_Page(_base, _cut, [..._strokes], const []));
    if (_earlier.length > _maxCuts) _earlier.removeAt(0).base.dispose();
    _turnTo(_Page(image, Object(), const [], const []));
    return true;
  }

  ui.Image? _cutOut(ui.Offset center, ui.Size extent, double rotation) {
    const quarter = math.pi / 2;
    final quarters = (rotation / quarter).round();
    final isStraight = (rotation - quarters * quarter).abs() < 1e-6;
    final angle = isStraight ? quarters * quarter : rotation;
    // Schräg wird abgerundet, damit keine Ecke über das Bild hinausragt.
    double whole(double length) => math.max(
      1,
      isStraight ? length.roundToDouble() : (length + 1e-6).floorToDouble(),
    );
    var frame =
        ui.Offset.zero & ui.Size(whole(extent.width), whole(extent.height));
    // Ecke des Bilds im Ausschnitt.
    var origin = frame.center - rotate(center, angle);
    if (isStraight) {
      // Auf ganzen Bildpunkten bleibt das Bild so scharf, wie es war.
      final end = origin + rotate(size.bottomRight(ui.Offset.zero), angle);
      final loose = ui.Rect.fromPoints(origin, end);
      final bounds = ui.Rect.fromLTWH(
        loose.left.roundToDouble(),
        loose.top.roundToDouble(),
        loose.width.roundToDouble(),
        loose.height.roundToDouble(),
      );
      origin += bounds.topLeft - loose.topLeft;
      frame = frame.intersect(bounds);
      if (frame.isEmpty || (frame == bounds && quarters % 4 == 0)) return null;
    }
    final flat = _strokes.isEmpty ? null : _snapshot(ui.Offset.zero & size);
    final picture = _record((canvas) {
      canvas
        ..translate(origin.dx - frame.left, origin.dy - frame.top)
        ..rotate(angle)
        ..drawImage(
          flat ?? _base,
          ui.Offset.zero,
          ui.Paint()
            ..filterQuality = isStraight
                ? ui.FilterQuality.none
                : ui.FilterQuality.medium,
        );
    });
    final image = picture.toImageSync(
      frame.width.toInt(),
      frame.height.toInt(),
    );
    picture.dispose();
    flat?.dispose();
    return image;
  }

  /// Zeigt [page] an. Das bisherige Bild gehört schon einer anderen Liste.
  void _turnTo(_Page page) {
    _dropFlat();
    _dropMerged();
    _dropLights();
    _base = page.base;
    _cut = page.cut;
    _strokes
      ..clear()
      ..addAll(page.strokes);
    _undone
      ..clear()
      ..addAll(page.undone);
    _rebuild();
    notifyListeners();
  }

  void _dropUndone() {
    _undone.forEach(_forget);
    _undone.clear();
    _dropPages(_later);
  }

  static void _dropPages(List<_Page> pages) {
    for (final page in pages) {
      page.base.dispose();
    }
    pages.clear();
  }

  void markSaved(Object? state) {
    _saved = state;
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

  void _dropMerged() {
    _merged?.dispose();
    _merged = null;
    _mergedCount = 0;
  }

  /// Weiche Kanten bei jedem Bild neu zu rechnen, ruckelt beim Verschieben, je
  /// näher man heranzoomt. Hier geschieht es nur einmal nach jeder Änderung.
  /// Liefert null, wo es sich nicht lohnt.
  ui.Image? _merge(double zoom) {
    if (zoom < _mergeZoom ||
        _base.width * _base.height > _mergePixels ||
        !_strokes.skip(_flatCount).any((stroke) => stroke.isSoft)) {
      _dropMerged();
      return null;
    }
    if (_mergedCount == _strokes.length) return _merged;
    // Nur die neuen Striche kommen dazu. Stecken sie schon in [_flat], beginnt
    // es dort von vorn.
    if (_mergedCount < _flatCount) _dropMerged();
    final old = _merged;
    final next = SoftMix.picture(ui.Offset.zero & size, (canvas) {
      if (old == null) return _paint(canvas, _strokes.length);
      canvas.drawImage(old, ui.Offset.zero, ui.Paint());
      _paintStrokes(canvas, _mergedCount, _strokes.length);
    });
    old?.dispose();
    _mergedCount = _strokes.length;
    return _merged = next;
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

  /// Zeichnet Bild und fertige Striche ab der Ecke oben links. [zoom] sagt, wie
  /// viele Bildschirmpixel ein Bildpixel belegt.
  void paint(
    ui.Canvas canvas, {
    required double zoom,
    ui.FilterQuality quality = ui.FilterQuality.none,
  }) {
    canvas.save();
    canvas.clipRect(ui.Offset.zero & size);
    if (_merge(zoom) case final merged?) {
      canvas.drawImage(
        merged,
        ui.Offset.zero,
        ui.Paint()..filterQuality = quality,
      );
    } else {
      _paint(canvas, _strokes.length, quality: quality);
    }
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
    _paintStrokes(canvas, _flatCount, count, quality: quality);
  }

  void _paintStrokes(
    ui.Canvas canvas,
    int from,
    int to, {
    ui.FilterQuality quality = ui.FilterQuality.none,
  }) {
    for (final stroke in _strokes.getRange(from, to)) {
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
    _dropMerged();
    _dropLights();
    _endLive();
    _dropPages(_earlier);
    _dropPages(_later);
    _base.dispose();
    _liveChanges.dispose();
    super.dispose();
  }
}

class _Signal extends ChangeNotifier {
  void send() => notifyListeners();
}
