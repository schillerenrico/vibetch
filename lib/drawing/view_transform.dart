import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show EdgeInsets;

import 'stroke.dart' show rotate;

/// Ausschnitt, Zoom und Drehung der Ansicht. Das Bild selbst bleibt, wie es
/// ist. Beim Zuschneiden kommt der Rahmen [crop] dazu: Er steht fest, darunter
/// bewegt sich das Bild und füllt ihn immer ganz aus.
class ViewTransform extends ChangeNotifier {
  static const minZoom = 0.05;
  static const maxZoom = 4.0;

  Size _image = Size.zero;
  Size _viewport = Size.zero;

  /// Platz am Rand für die Bedienung, wenn das Bild eingepasst wird.
  EdgeInsets _margin = EdgeInsets.zero;
  double _pixelRatio = 1;
  double _scale = 1;
  double _rotation = 0;

  /// Mitte des Bilds in der Ansicht.
  Offset _center = Offset.zero;

  /// Solange nichts verstellt wurde, passt sich die Ansicht dem Fenster an.
  bool _fitted = true;

  /// Seitenlänge, unter die sich der Rahmen nicht zusammenschieben lässt.
  static const _minCrop = 56.0;

  /// So nah an einer geraden Lage rastet das Bild beim Zuschneiden ein. Sonst
  /// stünde es nach jedem Zoom mit zwei Fingern leicht schief.
  static const _snap = 3 * math.pi / 180;

  /// So weit an den Rand der Ansicht lässt sich der Rahmen ziehen.
  static const _cropReach = EdgeInsets.all(10);

  Rect? _crop;

  /// Rand, den der Rahmen für die Bedienung frei lässt.
  EdgeInsets _cropMargin = EdgeInsets.zero;

  /// Gewünschte Drehung und Zoom beim Zuschneiden, noch ohne Einrasten und
  /// ohne die Vergrößerung, die ein gedrehtes Bild für den Rahmen braucht.
  double _wantedRotation = 0;
  double _wantedScale = 1;

  /// Ansicht vor dem Zuschneiden.
  ({double scale, double rotation, Offset center, bool fitted})? _before;

  double get scale => _scale;
  double get rotation => _rotation;
  Offset get center => _center;

  /// Rahmen beim Zuschneiden in der Ansicht, sonst null.
  Rect? get crop => _crop;

  /// Darum dreht und zoomt sich das Bild ohne eigenen Bezugspunkt.
  Offset get middle => _crop?.center ?? _viewport.center(Offset.zero);

  /// 1 heißt: ein Bildpixel ist ein Bildschirmpixel.
  double get zoom => _scale * _pixelRatio;

  /// Zoom als Stellung des Reglers von 0 bis 1.
  double get level =>
      (math.log(zoom / minZoom) / math.log(maxZoom / minZoom)).clamp(0, 1);
  set level(double value) =>
      zoomTo(minZoom * math.pow(maxZoom / minZoom, value));

  /// Wird beim Aufbau der Oberfläche aufgerufen und meldet deshalb nichts.
  void layout(
    Size viewport,
    double pixelRatio, {
    EdgeInsets margin = const EdgeInsets.symmetric(
      horizontal: 72,
      vertical: 52,
    ),
    EdgeInsets cropMargin = const EdgeInsets.all(24),
  }) {
    if (viewport == _viewport &&
        pixelRatio == _pixelRatio &&
        margin == _margin &&
        cropMargin == _cropMargin) {
      return;
    }
    final shift = viewport.center(Offset.zero) - _viewport.center(Offset.zero);
    _viewport = viewport;
    _pixelRatio = pixelRatio;
    _margin = margin;
    _cropMargin = cropMargin;
    if (_before case final before? when _crop != null) {
      _before = (
        scale: before.scale,
        rotation: before.rotation,
        center: before.center + shift,
        fitted: before.fitted,
      );
      return _refitCrop();
    }
    _fitted ? _fit() : _center += shift;
  }

  /// Zeigt ein neues Bild ganz und gerade.
  void show(Size image) {
    _image = image;
    _crop = null;
    _before = null;
    _rotation = 0;
    _fitted = true;
    _fit();
    notifyListeners();
  }

  void _fit() {
    if (_viewport.isEmpty || _image.isEmpty) return;
    final free = _margin.deflateRect(Offset.zero & _viewport);
    final fit = math.min(
      free.width / _image.width,
      free.height / _image.height,
    );
    _scale = (fit * _pixelRatio).clamp(minZoom, 1.0) / _pixelRatio;
    _center = free.center;
  }

  Offset toImage(Offset view) =>
      rotate(view - _center, -_rotation) / _scale + _image.center(Offset.zero);

  void zoomTo(double zoom, {Offset? focal}) =>
      transform(focal: focal, scale: zoom / this.zoom);

  /// Zurück auf 100 %, gerade und in die Mitte.
  /// Beim Zuschneiden beginnt es von vorn.
  void reset() {
    if (_crop != null) return startCrop();
    _rotation = 0;
    _scale = 1 / _pixelRatio;
    _center = _margin.deflateRect(Offset.zero & _viewport).center;
    _fitted = false;
    notifyListeners();
  }

  /// Platz, den ein gedrehtes Rechteck braucht.
  static Size _turned(Size size, double rotation) {
    final c = math.cos(rotation).abs(), s = math.sin(rotation).abs();
    return Size(
      size.width * c + size.height * s,
      size.width * s + size.height * c,
    );
  }

  /// Verändert die Ansicht um den Punkt [focal], sonst um ihre Mitte.
  void transform({
    Offset? focal,
    Offset pan = Offset.zero,
    double scale = 1,
    double rotation = 0,
  }) {
    final origin = focal ?? middle;
    if (_crop case final crop?) {
      _transformUnder(crop, origin, pan, scale, rotation);
      return notifyListeners();
    }
    final next = (zoom * scale).clamp(minZoom, maxZoom) / _pixelRatio;
    _center =
        origin + rotate((_center - origin) * (next / _scale), rotation) + pan;
    _scale = next;
    _rotation = _normalize(_rotation + rotation);
    _fitted = false;
    _keepVisible();
    notifyListeners();
  }

  static double _normalize(double angle) {
    final a = math.atan2(math.sin(angle), math.cos(angle));
    return a.abs() < 1e-6 ? 0 : a;
  }

  /// Das Bild lässt sich nicht ganz aus dem Fenster schieben.
  void _keepVisible() {
    const rest = 60.0;
    final half = _turned(_image, _rotation) * (_scale / 2);
    double keep(double value, double half, double extent) {
      final margin = math.min(half * 2, rest) - half;
      final low = math.min(margin, extent / 2);
      return value.clamp(low, extent - low);
    }

    _center = Offset(
      keep(_center.dx, half.width, _viewport.width),
      keep(_center.dy, half.height, _viewport.height),
    );
  }

  Rect get _cropArea {
    final free = _cropMargin.deflateRect(Offset.zero & _viewport);
    return Rect.fromCenter(
      center: free.center,
      width: math.max(_minCrop, free.width),
      height: math.max(_minCrop, free.height),
    );
  }

  /// Legt einen Rahmen um das ganze, gerade Bild.
  void startCrop() {
    _before ??= (
      scale: _scale,
      rotation: _rotation,
      center: _center,
      fitted: _fitted,
    );
    final area = _cropArea;
    _rotation = _wantedRotation = 0;
    _scale = _wantedScale = math.min(
      math.min(area.width / _image.width, area.height / _image.height),
      maxZoom / _pixelRatio,
    );
    _center = area.center;
    _crop = Rect.fromCenter(
      center: _center,
      width: _image.width * _scale,
      height: _image.height * _scale,
    );
    notifyListeners();
  }

  /// Beendet das Zuschneiden, die Ansicht ist wieder wie davor.
  void cancelCrop() {
    final before = _before;
    if (_crop == null || before == null) return;
    _crop = null;
    _before = null;
    _scale = before.scale;
    _rotation = before.rotation;
    _center = before.center;
    _fitted = before.fitted;
    if (_fitted) _fit();
    notifyListeners();
  }

  /// Was im Rahmen liegt: Mitte und Größe in Bildpixeln und die Drehung des
  /// Bilds darin.
  ({Offset center, Size size, double rotation}) get cropped => (
    center: toImage(_crop!.center),
    size: _crop!.size / _scale,
    rotation: _rotation,
  );

  /// Zieht eine Ecke des Rahmens nach [to]. Er bleibt über dem Bild und reicht
  /// sonst bis fast an den Rand der Ansicht.
  void moveCrop({required bool left, required bool top, required Offset to}) {
    final old = _crop!;
    // Was beim Start schon weiter außen liegt, darf dort bleiben.
    final area = _cropReach
        .deflateRect(Offset.zero & _viewport)
        .expandToInclude(old);
    final width = math.min(_minCrop, old.width);
    final height = math.min(_minCrop, old.height);
    final x = left
        ? math.min(math.max(to.dx, area.left), old.right - width)
        : math.max(math.min(to.dx, area.right), old.left + width);
    final y = top
        ? math.min(math.max(to.dy, area.top), old.bottom - height)
        : math.max(math.min(to.dy, area.bottom), old.top + height);
    Rect at(Rect rect, {double? x, double? y}) => Rect.fromLTRB(
      left ? x ?? rect.left : rect.left,
      top ? y ?? rect.top : rect.top,
      left ? rect.right : x ?? rect.right,
      top ? rect.bottom : y ?? rect.bottom,
    );
    // Erst waagerecht, dann senkrecht: So gleitet die Ecke am Bildrand entlang.
    final wide = _grow(old, at(old, x: x));
    _crop = _grow(wide, at(wide, y: y));
    notifyListeners();
  }

  /// So weit von [from] nach [to], wie der Rahmen noch über dem Bild liegt.
  Rect _grow(Rect from, Rect to) {
    if (_isOverImage(to)) return to;
    var low = 0.0, high = 1.0;
    for (var i = 0; i < 24; i++) {
      final middle = (low + high) / 2;
      _isOverImage(Rect.lerp(from, to, middle)!) ? low = middle : high = middle;
    }
    return Rect.lerp(from, to, low)!;
  }

  bool _isOverImage(Rect frame) {
    final image = (Offset.zero & _image).inflate(0.01 / _scale);
    return [
      frame.topLeft,
      frame.topRight,
      frame.bottomLeft,
      frame.bottomRight,
    ].every((corner) => image.contains(toImage(corner)));
  }

  void _transformUnder(
    Rect crop,
    Offset origin,
    Offset pan,
    double scale,
    double rotation,
  ) {
    _wantedRotation += rotation;
    const quarter = math.pi / 2;
    final straight = (_wantedRotation / quarter).roundToDouble() * quarter;
    final angle = (_wantedRotation - straight).abs() < _snap
        ? straight
        : _wantedRotation;
    final need = _turned(crop.size, angle);
    final least = math.max(
      need.width / _image.width,
      need.height / _image.height,
    );
    final most = math.max(least, maxZoom / _pixelRatio);
    if (scale != 1) _wantedScale = (_scale * scale).clamp(least, most);
    final next = _wantedScale.clamp(least, most);
    _center =
        origin +
        rotate((_center - origin) * (next / _scale), angle - _rotation) +
        pan;
    _scale = next;
    _rotation = _normalize(angle);
    // Zurückschieben, bis der Rahmen wieder ganz über dem Bild liegt.
    final off = rotate(crop.center - _center, -_rotation);
    final roomX = math.max(0.0, (_image.width * _scale - need.width) / 2);
    final roomY = math.max(0.0, (_image.height * _scale - need.height) / 2);
    _center =
        crop.center -
        rotate(
          Offset(off.dx.clamp(-roomX, roomX), off.dy.clamp(-roomY, roomY)),
          _rotation,
        );
  }

  /// Nach einer neuen Fenstergröße steht der Rahmen wieder mittig und wird
  /// samt Bild kleiner, falls er nicht mehr passt.
  void _refitCrop() {
    final old = _crop!, area = _cropArea;
    final shrink = math.min(
      1.0,
      math.min(area.width / old.width, area.height / old.height),
    );
    _center = area.center + (_center - old.center) * shrink;
    _scale *= shrink;
    _wantedScale *= shrink;
    _crop = Rect.fromCenter(
      center: area.center,
      width: old.width * shrink,
      height: old.height * shrink,
    );
  }
}
