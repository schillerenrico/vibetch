import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'dart:ui' show PictureRecorder;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:vibetch/drawing/sketch.dart';
import 'package:vibetch/drawing/soft_mix.dart';
import 'package:vibetch/drawing/stroke.dart';
import 'package:vibetch/drawing/view_transform.dart';
import 'package:vibetch/services/image_files.dart';

const green = Color(0xFF00C800);

Stroke line(Tool tool, Offset a, Offset b, {double size = 40, Color? color}) =>
    Stroke(
      tool: tool,
      size: size,
      color: color ?? green,
      points: [a, (a + b) / 2, b],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(SoftMix.load);

  test('Pinsel deckt voll, neben dem Strich bleibt das Bild', () async {
    final sketch = Sketch.blank();
    sketch.commit(
      line(Tool.brush, const Offset(100, 100), const Offset(300, 100)),
    );
    expect(await sketch.colorAt(const Offset(200, 100)), green);
    expect(await sketch.colorAt(const Offset(200, 130)), Colors.white);
    expect(await sketch.colorAt(const Offset(-1, 5)), isNull);
  });

  test('von nahem sieht das zusammengefasste Bild genauso aus', () async {
    final sketch = Sketch.blank();
    Future<Uint8List> pixels(double zoom) async {
      final recorder = PictureRecorder();
      sketch.paint(Canvas(recorder), zoom: zoom);
      final image = await recorder.endRecording().toImage(1920, 1080);
      final data = await image.toByteData();
      image.dispose();
      return data!.buffer.asUint8List();
    }

    Future<void> check(String step) async {
      final near = await pixels(1), far = await pixels(0.3);
      var largest = 0;
      for (var i = 0; i < near.length; i++) {
        largest = math.max(largest, (near[i] - far[i]).abs());
      }
      // Rundung beim Übereinanderlegen.
      expect(largest, lessThanOrEqualTo(2), reason: step);
    }

    void add(int i) => sketch.commit(
      Stroke(
        tool: i.isEven ? Tool.marker : Tool.brush,
        size: 60,
        softness: 0.6,
        color: i % 3 == 0 ? green : const Color(0xFF2040FF),
        points: [
          Offset(100, 100 + i * 60),
          Offset(500, 160 + i * 50),
          Offset(900, 90 + i * 70),
        ],
      ),
    );

    await check('leer');
    // Reicht über das Zusammenlegen alter Striche hinweg.
    for (var i = 0; i < 11; i++) {
      add(i);
      await pixels(1);
      if (i == 0 || i > 7) await check('Strich $i');
    }
    // Mehrere auf einmal, ohne dass dazwischen gezeichnet wurde.
    for (var i = 2; i < 12; i++) {
      add(i);
    }
    await check('mehrere');
    sketch.undo();
    await check('rückgängig');
    // Gleich viele Striche, aber ein anderer.
    sketch.undo();
    add(1);
    await check('ersetzt');
    sketch.undo();
    sketch.redo();
    await check('wiederholt');
    while (sketch.canUndo) {
      sketch.undo();
    }
    await check('alles zurück');
  });

  test('weiche Kante läuft innerhalb der Größe aus', () async {
    Future<List<double>> profile(double softness) async {
      final sketch = Sketch.blank()
        ..commit(
          Stroke(
            tool: Tool.brush,
            size: 80,
            color: Colors.black,
            softness: softness,
            points: const [
              Offset(100, 200),
              Offset(300, 200),
              Offset(500, 200),
            ],
          ),
        );
      return [
        for (final d in [0.0, 10.0, 20.0, 30.0, 45.0])
          1 - (await sketch.colorAt(Offset(300, 200 + d)))!.r,
      ];
    }

    expect(await profile(0), [1, 1, 1, 1, 0]);
    final soft = await profile(1);
    expect(soft[0], greaterThan(0.9));
    expect(soft[2], closeTo(0.5, 0.08));
    for (var i = 1; i < soft.length; i++) {
      expect(soft[i], lessThan(soft[i - 1]));
    }
    expect(soft.last, lessThan(0.03));
    // Halb weich: in der Mitte voll, der Übergang sitzt weiter außen.
    final half = await profile(0.5);
    expect(half[1], greaterThan(0.97));
    expect(half[2], greaterThan(0.8));
  });

  test(
    'Marker deckt je Strich gleichmäßig, erst weitere decken stärker',
    () async {
      final sketch = Sketch.blank();
      // Hin und zurück in einem Strich.
      final stroke = Stroke(
        tool: Tool.marker,
        size: 40,
        color: green,
        points: [
          for (var x = 100.0; x <= 300; x += 10) Offset(x, 100),
          for (var x = 300.0; x >= 200; x -= 10) Offset(x, 104),
        ],
      );
      sketch.commit(stroke);
      final once = (await sketch.colorAt(const Offset(150, 100)))!;
      final crossed = (await sketch.colorAt(const Offset(250, 100)))!;
      expect(once.r, closeTo(0.5, 0.02));
      expect(crossed.r, closeTo(once.r, 0.01));

      sketch.commit(
        line(Tool.marker, const Offset(100, 100), const Offset(300, 100)),
      );
      final twice = (await sketch.colorAt(const Offset(150, 100)))!;
      expect(twice.r, closeTo(0.25, 0.02));
    },
  );

  test('Markerspitze ist ein senkrechter Strich, in jede Richtung', () {
    for (var i = 0; i < 16; i++) {
      final to = Offset.fromDirection(i * math.pi / 8, 100);
      final bounds = line(Tool.marker, Offset.zero, to).bounds;
      expect(bounds.width, closeTo(to.dx.abs() + 8, 0.01));
      expect(bounds.height, closeTo(to.dy.abs() + 40, 0.01));
    }
  });

  test('Rückgängig und Wiederholen über viele Striche', () async {
    final sketch = Sketch.blank();
    for (var i = 0; i < 70; i++) {
      sketch.commit(
        line(
          Tool.brush,
          Offset(20.0 + i * 20, 50),
          Offset(20.0 + i * 20, 90),
          size: 10,
        ),
      );
    }
    Future<bool> drawn(int i) async =>
        await sketch.colorAt(Offset(20.0 + i * 20, 70)) == green;
    expect(await drawn(0) && await drawn(35) && await drawn(69), isTrue);
    for (var i = 0; i < 40; i++) {
      sketch.undo();
    }
    expect(await drawn(0) && await drawn(29), isTrue);
    expect(await drawn(30), isFalse);
    for (var i = 0; i < 40; i++) {
      sketch.redo();
    }
    expect(await drawn(30) && await drawn(69), isTrue);
    expect(sketch.canRedo, isFalse);
  });

  test('ungespeichert richtet sich nach dem Stand, nicht nach der Anzahl', () {
    final sketch = Sketch.blank();
    Stroke stroke() =>
        line(Tool.brush, const Offset(10, 10), const Offset(90, 90));
    expect(sketch.isDirty, isFalse);
    sketch.commit(stroke());
    sketch.markSaved(sketch.top);
    expect(sketch.isDirty, isFalse);
    sketch.undo();
    expect(sketch.isDirty, isTrue);
    sketch.redo();
    expect(sketch.isDirty, isFalse);
    sketch.undo();
    sketch.commit(stroke());
    expect(sketch.isDirty, isTrue);
  });

  test(
    'nichts wird außerhalb der Größe gezeichnet, nichts wird grau',
    () async {
      const purple = Color(0xFF3C1941);
      for (final (tool, softness) in [
        (Tool.brush, 0.1),
        (Tool.brush, 1.0),
        (Tool.marker, 0.0),
      ]) {
        final sketch = Sketch.blank();
        for (var i = 0; i < 60; i++) {
          sketch.commit(
            Stroke(
              tool: tool,
              size: 80,
              color: purple,
              softness: softness,
              points: const [
                Offset(100, 200),
                Offset(300, 200),
                Offset(500, 200),
              ],
            ),
          );
        }
        expect(await sketch.colorAt(const Offset(300, 200)), purple);
        for (var d = 41.0; d < 60; d++) {
          expect(await sketch.colorAt(Offset(300, 200 + d)), Colors.white);
        }
        // Der übermalte Rand geht in Lila über, Grün bleibt unter Rot und Blau.
        for (var d = 20.0; d < 39; d++) {
          final c = (await sketch.colorAt(Offset(300, 200 + d)))!;
          expect(
            c == Colors.white || c.r - c.g > 0.05,
            isTrue,
            reason: '$tool $softness bei $d: $c',
          );
        }
      }
    },
  );

  group('weich auf weich', () {
    Stroke soft(Color color, Offset a, Offset b) => Stroke(
      tool: Tool.brush,
      size: 80,
      color: color,
      softness: 1,
      points: [a, (a + b) / 2, b],
    );
    const blue = Color(0xFF0000FF), lime = Color(0xFF00FF00);
    Stroke across() =>
        soft(blue, const Offset(100, 200), const Offset(700, 200));
    Stroke down() => soft(lime, const Offset(400, 50), const Offset(400, 350));

    test('Grün auf Blau hat keinen dunklen Saum', () async {
      final sketch = Sketch.blank()
        ..commit(across())
        ..commit(down());
      var last = 0.0;
      for (var x = 362.0; x <= 400; x++) {
        final light = (await sketch.colorAt(Offset(x, 200)))!
            .computeLuminance();
        expect(light, greaterThan(last - 0.01), reason: 'bei $x');
        last = light;
      }
      final middle = (await sketch.colorAt(const Offset(380, 200)))!;
      expect(middle.g + middle.b, inInclusiveRange(1.2, 1.4));
      // Oben und unten, links und rechts gleich: nichts steht auf dem Kopf.
      for (final d in [const Offset(20, 24), const Offset(12, 30)]) {
        final a = (await sketch.colorAt(const Offset(400, 200) - d))!;
        final b = (await sketch.colorAt(const Offset(399, 199) + d))!;
        expect(a.g, closeTo(b.g, 0.03));
        expect(a.b, closeTo(b.b, 0.03));
      }
    });

    test('Rückgängig, Wiederholen und Zusammenfassen ändern nichts', () async {
      final sketch = Sketch.blank();
      Future<List<int>> pixels() async =>
          (await (await sketch.render()).toByteData())!.buffer.asUint8List();
      final states = <List<int>>[await pixels()];
      for (var i = 0; i < 12; i++) {
        sketch.commit(i.isEven ? across() : down());
        states.add(await pixels());
      }
      for (var i = 11; i >= 0; i--) {
        sketch.undo();
        expect(listEquals(await pixels(), states[i]), isTrue, reason: '$i');
      }
      for (var i = 1; i <= 12; i++) {
        sketch.redo();
        expect(listEquals(await pixels(), states[i]), isTrue, reason: '$i');
      }
    });

    test('auf durchsichtigem Grund bleibt die Farbe rein', () async {
      final clear = SoftMix.picture(
        const Rect.fromLTWH(0, 0, 800, 400),
        (_) {},
      );
      final sketch = Sketch.blank()
        ..load(clear, 'leer.png')
        ..commit(down());
      final image = await sketch.render();
      final data = (await image.toByteData())!;
      final at = (200 * 800 + 380) * 4;
      expect(data.getUint8(at), 0);
      expect(data.getUint8(at + 1), closeTo(data.getUint8(at + 3), 2));
      expect(data.getUint8(at + 3), closeTo(128, 22));
    });
  });

  test('genau gerade Striche haben eine Fläche, sonst fehlen sie weich', () {
    // Die Grafikkarte lässt sie weg, die Tests zeichnen ohne sie.
    for (final to in const [Offset(300, 100), Offset(100, 300)]) {
      final bounds = line(Tool.brush, const Offset(100, 100), to).bounds;
      expect(bounds.shortestSide, greaterThan(40));
      expect(bounds.shortestSide, lessThan(40.1));
    }
  });

  test('ein wachsender Strich sieht aus wie ein fertiger', () async {
    final points = [
      for (var i = 0; i < 60; i++)
        Offset(100 + i * 9, 300 + math.sin(i / 5) * 120),
    ];
    for (final tool in [Tool.brush, Tool.marker]) {
      Stroke stroke(List<Offset> points) =>
          Stroke(tool: tool, size: 40, color: green, points: points);
      final grown = stroke([points.first]);
      for (final p in points.skip(1)) {
        grown.bounds;
        grown.add(p);
      }
      final whole = stroke(points);
      expect(grown.bounds, whole.bounds);
      final a = Sketch.blank()..commit(grown);
      final b = Sketch.blank()..commit(whole);
      final first = await (await a.render()).toByteData();
      final second = await (await b.render()).toByteData();
      expect(
        listEquals(first!.buffer.asUint8List(), second!.buffer.asUint8List()),
        isTrue,
      );
    }
  });

  test('Android speichert in die Galerie, im Format des Originals', () async {
    const channel = MethodChannel('vibetch/gallery');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final calls = <Map<Object?, Object?>>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      final arguments = call.arguments as Map<Object?, Object?>;
      calls.add(arguments);
      return arguments['name'];
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final image = await Sketch.blank().render();
    const files = ImageFiles();
    expect(
      (await files.save(image, source: '/cache/foto.JPG'))!.message,
      'foto-vibetch.jpg in der Galerie gespeichert',
    );
    expect(calls.last['mimeType'], 'image/jpeg');
    expect(img.decodeJpg(calls.last['bytes']! as Uint8List)!.width, 1920);
    final saved = await files.save(image);
    expect(saved!.message, 'Skizze.png in der Galerie gespeichert');
    expect(saved.path, isNull);
    expect(calls.last['mimeType'], 'image/png');
    expect(img.decodePng(calls.last['bytes']! as Uint8List)!.width, 1920);

    messenger.setMockMethodCallHandler(
      channel,
      (_) => throw PlatformException(code: 'save'),
    );
    await expectLater(files.save(image), throwsA(isA<UserMessageException>()));
  });

  test('Speichern in eine bekannte Datei fragt nicht nach', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final folder = Directory.systemTemp.createTempSync('vibetch');
    addTearDown(() => folder.deleteSync(recursive: true));
    final file = File('${folder.path}/bild.jpg')..writeAsStringSync('alt');
    final image = await Sketch.blank().render();
    final saved = await const ImageFiles().save(image, target: file.path);
    expect(saved!.message, 'bild.jpg gespeichert');
    expect(saved.path, file.path);
    expect(img.decodeJpg(file.readAsBytesSync())!.width, 1920);
  });

  test('Dateiname zum Speichern', () {
    expect(
      ImageFiles.suggestedName(r'C:\Bilder\mein.foto.jpg'),
      'mein.foto-vibetch',
    );
    expect(ImageFiles.suggestedName(null), 'Skizze');
  });

  test('gespeichert wird in voller Auflösung, PNG und JPEG', () async {
    final sketch = Sketch.blank();
    sketch.commit(
      line(Tool.brush, const Offset(100, 100), const Offset(300, 100)),
    );
    final image = await sketch.render();
    for (final jpeg in [false, true]) {
      final file = img.decodeImage(await ImageFiles.encode(image, jpeg: jpeg))!;
      expect((file.width, file.height), (1920, 1080));
      final pixel = file.getPixel(200, 100);
      expect(pixel.g, closeTo(200, 6));
      expect(pixel.r, closeTo(0, 6));
      expect(file.getPixel(1000, 800).r, closeTo(255, 2));
    }
  });

  group('Ansicht', () {
    ViewTransform view() => ViewTransform()
      ..layout(const Size(1000, 700), 1)
      ..show(const Size(1600, 900));

    test('Zoomen und Drehen halten den Punkt unter den Fingern', () {
      final v = view();
      const focal = Offset(420, 310);
      final before = v.toImage(focal);
      v.transform(focal: focal, scale: 1.7, rotation: 0.6);
      expect((v.toImage(focal) - before).distance, lessThan(1e-6));
      expect(v.rotation, closeTo(0.6, 1e-9));
    });

    test('Regler und Zoom passen zusammen und bleiben im Rahmen', () {
      final v = view();
      v.level = 1;
      expect(v.zoom, closeTo(ViewTransform.maxZoom, 1e-6));
      v.zoomTo(1000);
      expect(v.zoom, closeTo(ViewTransform.maxZoom, 1e-6));
      v.level = 0;
      expect(v.zoom, closeTo(ViewTransform.minZoom, 1e-6));
      expect(v.level, closeTo(0, 1e-6));
    });

    test('das Bild lässt sich nicht aus dem Fenster schieben', () {
      final v = view()..transform(pan: const Offset(99999, -99999));
      final corner = v.toImage(const Offset(1000, 0));
      expect((Offset.zero & const Size(1600, 900)).contains(corner), isTrue);
    });

    test('bei halber Pixelgröße heißt 100 % ein Bildschirmpixel', () {
      final v = ViewTransform()
        ..layout(const Size(1000, 700), 2)
        ..show(const Size(200, 100));
      expect(v.zoom, 1);
      expect(v.scale, 0.5);
    });
  });

  group('Zuschneiden', () {
    /// Jeder Bildpunkt hat seine eigene Farbe.
    Future<ui.Image> pattern(int width, int height) async {
      final pixels = Uint8List(width * height * 4);
      for (var y = 0; y < height; y++) {
        for (var x = 0; x < width; x++) {
          pixels.setAll((y * width + x) * 4, [x, y, 128, 255]);
        }
      }
      final done = Completer<ui.Image>();
      ui.decodeImageFromPixels(
        pixels,
        width,
        height,
        ui.PixelFormat.rgba8888,
        done.complete,
      );
      return done.future;
    }

    Future<List<int>> pixels(Sketch sketch) async {
      final image = await sketch.render();
      final data = await image.toByteData();
      image.dispose();
      return data!.buffer.asUint8List();
    }

    test('gerade bleibt jeder Bildpunkt, wie er war', () async {
      final sketch = Sketch.blank()..load(await pattern(200, 100), 'a.png');
      // Leicht daneben, wie es aus der Ansicht kommt.
      expect(
        sketch.crop(
          center: const Offset(70.2, 45.1),
          extent: const Size(80.3, 49.8),
          rotation: 0,
        ),
        isTrue,
      );
      expect(sketch.size, const Size(80, 50));
      var data = await pixels(sketch);
      expect(data.sublist(0, 4), [30, 20, 128, 255]);
      expect(data.sublist(data.length - 4), [109, 69, 128, 255]);

      // Eine Vierteldrehung nach rechts: Unten links kommt nach oben links.
      sketch.crop(
        center: const Offset(40, 25),
        extent: const Size(50, 80),
        rotation: math.pi / 2,
      );
      expect(sketch.size, const Size(50, 80));
      data = await pixels(sketch);
      expect(data.sublist(0, 4), [30, 69, 128, 255]);
      expect(data.sublist(data.length - 4), [109, 20, 128, 255]);
      sketch.dispose();
    });

    test('schief gedreht bleiben keine leeren Ecken', () async {
      final view = ViewTransform()..layout(const Size(900, 700), 1);
      final sketch = Sketch.blank()..load(await pattern(200, 100), 'a.png');
      view
        ..show(sketch.size)
        ..startCrop();
      final random = math.Random(5);
      for (var i = 0; i < 300; i++) {
        view.transform(
          focal: Offset(random.nextDouble() * 900, random.nextDouble() * 700),
          pan:
              Offset(random.nextDouble() - 0.5, random.nextDouble() - 0.5) *
              300,
          scale: 0.7 + random.nextDouble() * 0.6,
          rotation: (random.nextDouble() - 0.5) * 0.6,
        );
        view.moveCrop(
          left: random.nextBool(),
          top: random.nextBool(),
          to: Offset(random.nextDouble() * 900, random.nextDouble() * 700),
        );
        final crop = view.crop!;
        expect(crop.shortestSide, greaterThanOrEqualTo(55.9));
        for (final corner in [
          crop.topLeft,
          crop.topRight,
          crop.bottomLeft,
          crop.bottomRight,
        ]) {
          expect(
            (Offset.zero & sketch.size)
                .inflate(0.1)
                .contains(view.toImage(corner)),
            isTrue,
          );
        }
        if (i % 20 != 0) continue;
        final part = view.cropped;
        if (sketch.crop(
          center: part.center,
          extent: part.size,
          rotation: part.rotation,
        )) {
          final data = await pixels(sketch);
          for (var at = 3; at < data.length; at += 4) {
            expect(data[at], greaterThan(200));
          }
          sketch.undo();
        }
        expect(sketch.size, const Size(200, 100));
      }
      sketch.dispose();
      view.dispose();
    });

    test('Rückgängig und Wiederholen über Zuschnitte hinweg', () async {
      final sketch = Sketch.blank();
      Stroke stroke(double y) => Stroke(
        tool: Tool.brush,
        size: 30,
        color: const Color(0xFFFF0000),
        softness: 0.5,
        points: [Offset(100, y), Offset(300, y)],
      );
      final states = <(Size, List<int>, bool)>[];
      Future<void> note() async =>
          states.add((sketch.size, await pixels(sketch), sketch.isDirty));
      await note();
      sketch.commit(stroke(100));
      await note();
      expect(
        sketch.crop(
          center: const Offset(300, 200),
          extent: const Size(500, 300),
          rotation: 0,
        ),
        isTrue,
      );
      await note();
      sketch.commit(stroke(200));
      await note();
      sketch.crop(
        center: const Offset(250, 150),
        extent: const Size(300, 200),
        rotation: 0.2,
      );
      await note();
      expect([for (final s in states) s.$3], [false, true, true, true, true]);
      for (var round = 0; round < 2; round++) {
        for (final state in states.reversed.skip(1)) {
          sketch.undo();
          expect(sketch.size, state.$1);
          expect(listEquals(await pixels(sketch), state.$2), isTrue);
          expect(sketch.isDirty, state.$3);
        }
        expect(sketch.canUndo, isFalse);
        for (final state in states.skip(1)) {
          sketch.redo();
          expect(sketch.size, state.$1);
          expect(listEquals(await pixels(sketch), state.$2), isTrue);
        }
        expect(sketch.canRedo, isFalse);
      }
      // Gespeichert zählt genau dieser Stand.
      sketch.markSaved(sketch.state);
      expect(sketch.isDirty, isFalse);
      sketch.undo();
      expect(sketch.isDirty, isTrue);
      sketch.redo();
      expect(sketch.isDirty, isFalse);
      // Ein neuer Strich verwirft, was zurückgenommen war.
      sketch
        ..undo()
        ..commit(stroke(50));
      expect(sketch.canRedo, isFalse);
      sketch.dispose();
    });
  });
}
