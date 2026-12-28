import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';

import 'stroke.dart' show rotate;

/// Ausschnitt, Zoom und Drehung der Ansicht. Das Bild selbst bleibt, wie es
/// ist.
class ViewTransform extends ChangeNotifier {
  static const minZoom = 0.05;
  static const maxZoom = 4.0;

  Size _image = Size.zero;
  Size _viewport = Size.zero;
  double _pixelRatio = 1;
  double _scale = 1;
  double _rotation = 0;

  /// Mitte des Bilds in der Ansicht.
  Offset _center = Offset.zero;

  /// Solange nichts verstellt wurde, passt sich die Ansicht dem Fenster an.
  bool _fitted = true;

  double get scale => _scale;
  double get rotation => _rotation;
  Offset get center => _center;

  /// 1 heißt: ein Bildpixel ist ein Bildschirmpixel.
  double get zoom => _scale * _pixelRatio;

  /// Zoom als Stellung des Reglers von 0 bis 1.
  double get level =>
      (math.log(zoom / minZoom) / math.log(maxZoom / minZoom)).clamp(0, 1);
  set level(double value) =>
      zoomTo(minZoom * math.pow(maxZoom / minZoom, value));

  /// Wird beim Aufbau der Oberfläche aufgerufen und meldet deshalb nichts.
  void layout(Size viewport, double pixelRatio) {
    if (viewport == _viewport && pixelRatio == _pixelRatio) return;
    final shift = viewport.center(Offset.zero) - _viewport.center(Offset.zero);
    _viewport = viewport;
    _pixelRatio = pixelRatio;
    _fitted ? _fit() : _center += shift;
  }

  /// Zeigt ein neues Bild ganz und gerade.
  void show(Size image) {
    _image = image;
    _rotation = 0;
    _fitted = true;
    _fit();
    notifyListeners();
  }

  void _fit() {
    if (_viewport.isEmpty || _image.isEmpty) return;
    // Auf breiten Fenstern bleibt Platz für die Bedienung am Rand.
    final side = _viewport.width < 600 ? 12.0 : 72.0;
    final turned = _turnedImage;
    final fit = math.min(
      (_viewport.width - side * 2) / turned.width,
      (_viewport.height - 104) / turned.height,
    );
    _scale = (fit * _pixelRatio).clamp(minZoom, 1.0) / _pixelRatio;
    _center = _viewport.center(Offset.zero);
  }

  Offset toImage(Offset view) =>
      rotate(view - _center, -_rotation) / _scale + _image.center(Offset.zero);

  void zoomTo(double zoom, {Offset? focal}) =>
      transform(focal: focal, scale: zoom / this.zoom);

  void straighten() => _turn(-_rotation);

  /// Eine Vierteldrehung im Uhrzeigersinn.
  void turnRight() => _turn(math.pi / 2);

  /// Dreht um die Mitte. Ein eingepasstes Bild bleibt eingepasst.
  void _turn(double angle) {
    if (!_fitted) return transform(rotation: angle);
    _rotation = _normalize(_rotation + angle);
    _fit();
    notifyListeners();
  }

  /// Platz, den das gedrehte Bild braucht, in Bildpixeln.
  Size get _turnedImage {
    final c = math.cos(_rotation).abs(), s = math.sin(_rotation).abs();
    return Size(
      _image.width * c + _image.height * s,
      _image.width * s + _image.height * c,
    );
  }

  /// Verändert die Ansicht um den Punkt [focal], sonst um ihre Mitte.
  void transform({
    Offset? focal,
    Offset pan = Offset.zero,
    double scale = 1,
    double rotation = 0,
  }) {
    final origin = focal ?? _viewport.center(Offset.zero);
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
    final half = _turnedImage * (_scale / 2);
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
}
