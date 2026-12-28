import 'dart:ui';

import 'stroke.dart';

/// Mischt weiche Pinselstriche so mit dem Bild darunter, dass zwischen grellen
/// Farben kein dunkler Saum entsteht. Siehe `shaders/soft_mix.frag`.
abstract final class SoftMix {
  static FragmentShader? _shader;

  /// Einmal vor dem ersten Strich. Ohne das wird einfach gemischt.
  static Future<void> load() async =>
      _shader ??= (await FragmentProgram.fromAsset('shaders/soft_mix.frag'))
          .fragmentShader();

  static bool applies(Stroke stroke) =>
      _shader != null && stroke.tool != Tool.marker && stroke.isSoft;

  /// Ganze Bildpunkte, die [stroke] in einem Bild der Größe [image] berührt.
  static Rect area(Stroke stroke, Size image) {
    final b = stroke.bounds.inflate(1).intersect(Offset.zero & image);
    return Rect.fromLTRB(
      b.left.floorToDouble(),
      b.top.floorToDouble(),
      b.right.ceilToDouble(),
      b.bottom.ceilToDouble(),
    );
  }

  /// Was dem Strich im Ausschnitt [area] über [under] an Helligkeit fehlt.
  /// Die Ecke oben links von [under] liegt im Bild bei [origin]. Mit [scale]
  /// ist [under] verkleinert und das Ergebnis ebenso.
  static Image render(
    Stroke stroke,
    Rect area,
    Image under,
    Offset origin, {
    double scale = 1,
  }) {
    final mask = picture(
      area,
      (canvas) => stroke.paint(canvas, mask: true),
      scale: scale,
    );
    final size = Size(mask.width.toDouble(), mask.height.toDouble());
    final shader = _shader!
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, (area.left - origin.dx) * scale)
      ..setFloat(3, (area.top - origin.dy) * scale)
      ..setFloat(4, under.width.toDouble())
      ..setFloat(5, under.height.toDouble())
      ..setFloat(6, stroke.color.r)
      ..setFloat(7, stroke.color.g)
      ..setFloat(8, stroke.color.b)
      ..setImageSampler(0, mask)
      ..setImageSampler(1, under);
    final recorder = PictureRecorder();
    Canvas(recorder).drawRect(
      Offset.zero & size,
      Paint()
        ..shader = shader
        ..blendMode = BlendMode.src,
    );
    final image = _finish(recorder, size);
    mask.dispose();
    return image;
  }

  /// Zeichnet [stroke] und darüber die mit [render] berechnete Helligkeit.
  static void paint(
    Canvas canvas,
    Stroke stroke,
    Image light,
    Offset at,
    FilterQuality quality, {
    double scale = 1,
  }) {
    stroke.paint(canvas);
    final size = Size(light.width.toDouble(), light.height.toDouble());
    canvas.drawImageRect(
      light,
      Offset.zero & size,
      at & size / scale,
      Paint()
        ..blendMode = BlendMode.plus
        ..filterQuality = quality,
    );
  }

  /// Bild des Ausschnitts [area] von dem, was [draw] zeichnet.
  static Image picture(
    Rect area,
    void Function(Canvas canvas) draw, {
    double scale = 1,
  }) {
    final recorder = PictureRecorder();
    draw(
      Canvas(recorder)
        ..scale(scale)
        ..translate(-area.left, -area.top),
    );
    return _finish(recorder, area.size * scale);
  }

  static Image _finish(PictureRecorder recorder, Size size) {
    final picture = recorder.endRecording();
    final image = picture.toImageSync(size.width.ceil(), size.height.ceil());
    picture.dispose();
    return image;
  }
}
