// Rendert Ansichten als PNG nach build/render/:
//   flutter test tool/render_test.dart
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vibetch/drawing/sketch.dart';
import 'package:vibetch/drawing/stroke.dart';
import 'package:vibetch/drawing/soft_mix.dart';
import 'package:vibetch/main.dart';
import 'package:vibetch/services/image_files.dart';
import 'package:vibetch/services/recent_images.dart';
import 'package:vibetch/services/settings.dart';
import 'package:vibetch/ui/sketch_canvas.dart';
import 'package:vibetch/ui/toast.dart';

void main() {
  final key = GlobalKey();

  Future<void> save(WidgetTester tester, String name) =>
      tester.runAsync(() async {
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await boundary.toImage();
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        File('build/render/$name.png')
          ..createSync(recursive: true)
          ..writeAsBytesSync(data!.buffer.asUint8List());
      });

  setUpAll(() async {
    await SoftMix.load();
    Future<void> font(String family, String path) async =>
        (FontLoader(family)..addFont(
              File(path).readAsBytes().then((b) => ByteData.sublistView(b)),
            ))
            .load();
    await font('Nunito', 'assets/fonts/Nunito.ttf');
    await font('CaveatBrush', 'assets/fonts/CaveatBrush.ttf');
    // …/bin/cache/artifacts/engine/windows-x64/flutter_tester.exe
    final artifacts = File(Platform.resolvedExecutable).parent.parent.parent;
    final icons = Directory('${artifacts.path}/material_fonts')
        .listSync()
        .whereType<File>()
        .firstWhere(
          (f) => f.path.toLowerCase().endsWith('materialicons-regular.otf'),
        );
    await font('MaterialIcons', icons.path);
  });

  testWidgets('Ansichten', (tester) async {
    // Tests zeichnen Schatten sonst als schwarze Balken.
    debugDisableShadows = false;
    tester.view.physicalSize = const Size(1280, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: const VibetchApp(version: '1.5.0'),
      ),
    );
    await tester.runAsync(
      () => precacheImage(
        tester.widget<Image>(find.byType(Image)).image,
        tester.element(find.byType(Image)),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> stroke(List<Offset> points) async {
      final gesture = await tester.startGesture(points.first);
      for (final p in points.skip(1)) {
        await gesture.moveTo(p);
      }
      await gesture.up();
      await tester.pump();
    }

    Future<void> choose(String tool) async {
      await tester.tap(find.byKey(const ValueKey('tool-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip(tool));
      await tester.pumpAndSettle();
    }

    List<Offset> wave(double y) => [
      for (var x = 180.0; x < 520; x += 8) Offset(x, y + math.sin(x / 40) * 25),
    ];
    await stroke(wave(220));
    await choose('Marker');
    await stroke([for (var x = 180.0; x < 560; x += 8) Offset(x, 330)]);
    await stroke([for (var x = 300.0; x < 480; x += 8) Offset(x, 345)]);
    await stroke(wave(450));
    await choose('Formpinsel');
    final random = math.Random(3);
    Offset jitter() =>
        Offset(random.nextDouble() - 0.5, random.nextDouble() - 0.5) * 9;
    List<Offset> outline(List<Offset> corners) => [
      for (var i = 0; i < corners.length; i++)
        for (var s = 0; s < 8; s++)
          Offset.lerp(corners[i], corners[(i + 1) % corners.length], s / 8)! +
              jitter(),
    ];
    await stroke(
      outline([
        for (var i = 0; i < 12; i++)
          const Offset(720, 250) + Offset.fromDirection(i * math.pi / 6, 70),
      ]),
    );
    await stroke(
      outline(const [
        Offset(850, 190),
        Offset(1040, 190),
        Offset(1040, 310),
        Offset(850, 310),
      ]),
    );
    await stroke(
      outline([
        for (var i = 0; i < 10; i++)
          const Offset(720, 480) +
              Offset.fromDirection(
                -math.pi / 2 + i * math.pi / 5,
                i.isEven ? 85 : 36,
              ),
      ]),
    );
    await stroke(
      outline(const [Offset(940, 390), Offset(1040, 550), Offset(840, 550)]),
    );
    await save(tester, 'zeichnen');

    await tester.tap(find.byKey(const ValueKey('color-button')));
    await tester.pumpAndSettle();
    await save(tester, 'farbe');
    await tester.tap(find.byKey(const ValueKey('pipette-button')));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    final pipette = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await pipette.addPointer(location: Offset.zero);
    await pipette.moveTo(const Offset(400, 337));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pump(const Duration(seconds: 1));
    await save(tester, 'pipette');
    await pipette.removePointer();
    await tester.tap(find.byKey(const ValueKey('pipette-button')));
    await tester.pumpAndSettle();
    await choose('Marker');
    await tester.tap(find.byKey(const ValueKey('stroke-button')));
    await tester.pumpAndSettle();
    final size = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('size'))),
    );
    await size.moveBy(const Offset(0, -40));
    await tester.pumpAndSettle();
    await save(tester, 'groesse');
    await size.up();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('stroke-button')));
    await tester.pumpAndSettle();

    await choose('Pinsel');
    await tester.tap(find.byKey(const ValueKey('stroke-button')));
    await tester.pumpAndSettle();
    final big = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('size'))),
    );
    await big.up();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('stroke-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('zoom-menu')));
    await tester.pumpAndSettle();
    await save(tester, 'zoomstufen');
    await tester.tap(find.byKey(const ValueKey('zoom-menu')));
    await tester.pumpAndSettle();
    for (final (i, at) in [0.0, 0.5, 1.0].indexed) {
      await tester.tap(find.byKey(const ValueKey('stroke-button')));
      await tester.pumpAndSettle();
      final hardness = tester.getRect(find.byKey(const ValueKey('hardness')));
      final drag = await tester.startGesture(hardness.center);
      await drag.moveTo(
        Offset(hardness.center.dx, hardness.bottom - hardness.height * at),
      );
      await tester.pumpAndSettle();
      if (at == 0) await save(tester, 'weich');
      await drag.up();
      await tester.pumpAndSettle();
      await stroke([
        for (var x = 180.0; x < 560; x += 8) Offset(x, 570 + i * 75),
      ]);
    }
    // Beim Marker ist die Härte ausgegraut.
    await choose('Marker');
    await tester.tap(find.byKey(const ValueKey('stroke-button')));
    await tester.pumpAndSettle();
    await save(tester, 'haerte_marker');
    await choose('Pinsel');
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(900, 680));
    await mouse.moveTo(const Offset(901, 680));
    await tester.pumpAndSettle();
    await save(tester, 'zeiger');
    // Vergrößert und gedreht: Die Leisten unten liegen über dem Bild.
    final canvas = tester.widget<SketchCanvas>(find.byType(SketchCanvas));
    canvas.view.transform(rotation: 0.2, scale: 1.8);
    await tester.pumpAndSettle();
    await save(tester, 'leisten');
    await tester.tap(find.byTooltip('Menü'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bild öffnen'));
    await tester.pumpAndSettle();
    await save(tester, 'rueckfrage');
    debugDisableShadows = true;
  });

  testWidgets('Vibi', (tester) async {
    debugDisableShadows = false;
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    addTearDown(tester.view.reset);
    for (final (name, platform, size, ratio) in const [
      ('pc', TargetPlatform.windows, Size(1280, 860), 1.0),
      ('schmal', TargetPlatform.windows, Size(480, 700), 1.0),
      ('handy', TargetPlatform.android, Size(1080, 2220), 3.0),
      ('quer', TargetPlatform.android, Size(2220, 1080), 3.0),
    ]) {
      debugDefaultTargetPlatformOverride = platform;
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = ratio;
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: VibetchApp(
            key: UniqueKey(),
            version: '1.5.0',
            showIntro: true,
            toolbarSide: ToolbarSide.standard,
          ),
        ),
      );
      await tester.runAsync(
        () => precacheImage(
          tester.widget<Image>(find.byType(Image)).image,
          tester.element(find.byType(Image)),
        ),
      );
      await tester.pumpAndSettle();
      for (var i = 1; i <= 3; i++) {
        await save(tester, 'vibi_${name}_$i');
        await tester.tapAt(const Offset(5, 5));
        await tester.pumpAndSettle();
      }
      expect(find.byKey(const ValueKey('bubble')), findsNothing);
    }
    // Größenregler auf kleinen Displays, hochkant und quer.
    for (final (name, size) in const [
      ('hoch', Size(1080, 2220)),
      ('quer', Size(2220, 1080)),
    ]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: VibetchApp(key: UniqueKey(), version: '1.5.0'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('stroke-button')));
      await tester.pumpAndSettle();
      final drag = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('size'))),
      );
      await drag.moveBy(const Offset(0, -20));
      await tester.pumpAndSettle();
      await save(tester, 'groesse_$name');
      await drag.up();
      await tester.pumpAndSettle();
      final soft = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('hardness'))),
      );
      await soft.moveBy(const Offset(0, 20));
      await tester.pumpAndSettle();
      await save(tester, 'haerte_$name');
      await soft.up();
      await tester.pumpAndSettle();
    }
    // Leisten unten mit den breitesten Zahlen, am PC und auf schmalen Handys.
    for (final (name, size, ratio) in const [
      ('pc', Size(1280, 860), 1.0),
      ('411', Size(1233, 2670), 3.0),
      ('360', Size(1080, 1920), 3.0),
    ]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = ratio;
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: VibetchApp(key: UniqueKey(), version: '1.5.0'),
        ),
      );
      await tester.pumpAndSettle();
      final view = tester.widget<SketchCanvas>(find.byType(SketchCanvas)).view;
      view.zoomTo(4);
      await tester.pumpAndSettle();
      await save(tester, 'abstand_$name');
      if (name == '411') {
        // Unten sitzt die Gestenleiste von Android.
        tester.view.padding = const FakeViewPadding(bottom: 72);
        tester.view.viewPadding = const FakeViewPadding(bottom: 72);
      }
      view.zoomTo(0.5);
      ScaffoldMessenger.of(tester.element(find.byType(SketchCanvas)))
          .showSnackBar(
            name == '360'
                ? Toast(
                    'Bild ist zu groß (höchstens 16384 Pixel je Seite)',
                    isError: true,
                  )
                : Toast('foto-vibetch.jpg in der Galerie gespeichert'),
          );
      await tester.pumpAndSettle();
      await save(tester, 'meldung_$name');
      tester.view.resetPadding();
      tester.view.resetViewPadding();
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    }
    // Zweiter Schritt der Einführung mit der Leiste an allen Rändern.
    for (final (name, size, ratio) in const [
      ('pc', Size(1280, 860), 1.0),
      ('hoch', Size(1080, 2220), 3.0),
      ('quer', Size(2220, 1080), 3.0),
    ]) {
      for (final side in ToolbarSide.values) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = ratio;
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: VibetchApp(
              key: UniqueKey(),
              version: '1.5.0',
              showIntro: true,
              toolbarSide: side,
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tapAt(const Offset(5, 5));
        await tester.pumpAndSettle();
        await save(tester, 'tour_${name}_${side.name}');
        for (var i = 0; i < 2; i++) {
          await tester.tapAt(const Offset(5, 5));
          await tester.pumpAndSettle();
        }
      }
    }
    // Werkzeugleiste an allen Rändern, mit offenem Härteregler.
    for (final (name, size, ratio) in const [
      ('pc', Size(1280, 860), 1.0),
      ('hoch', Size(1080, 2220), 3.0),
      ('quer', Size(2220, 1080), 3.0),
    ]) {
      for (final side in ToolbarSide.values) {
        debugDefaultTargetPlatformOverride = name == 'pc'
            ? TargetPlatform.windows
            : TargetPlatform.android;
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = ratio;
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: VibetchApp(
              key: UniqueKey(),
              version: '1.5.0',
              toolbarSide: side,
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('stroke-button')));
        await tester.pumpAndSettle();
        final drag = await tester.startGesture(
          tester.getCenter(find.byKey(const ValueKey('hardness'))),
        );
        await drag.moveBy(const Offset(0, 20));
        await tester.pumpAndSettle();
        await save(tester, 'leiste_${name}_${side.name}');
        await drag.up();
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('crop-button')));
        await tester.pumpAndSettle();
        await tester.drag(
          find.byKey(const ValueKey('crop-top-left')),
          const Offset(60, 20),
        );
        final view = tester
            .widget<SketchCanvas>(find.byType(SketchCanvas))
            .view;
        view.transform(rotation: 0.2, scale: 1.3);
        await tester.pumpAndSettle();
        await save(tester, 'zuschnitt_${name}_${side.name}');
        view.transform(scale: 2);
        for (final (corner, by) in const [
          ('top-left', Offset(-900, -900)),
          ('bottom-right', Offset(900, 900)),
        ]) {
          await tester.pumpAndSettle();
          await tester.drag(find.byKey(ValueKey('crop-$corner')), by);
        }
        await tester.pumpAndSettle();
        await save(tester, 'zuschnitt_gross_${name}_${side.name}');
        await tester.tap(find.byKey(const ValueKey('crop-cancel')));
        await tester.pumpAndSettle();
        if (side == ToolbarSide.bottom) {
          await tester.tap(find.byTooltip('Menü'));
          await tester.pumpAndSettle();
          await save(tester, 'menue_$name');
          await tester.tapAt(
            tester.view.physicalSize.bottomRight(Offset.zero) /
                    tester.view.devicePixelRatio -
                const Offset(3, 3),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byTooltip('Menü'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Einstellungen'));
          await tester.pumpAndSettle();
          await save(tester, 'einstellungen_$name');
          await tester.tap(find.byKey(const ValueKey('toolbar-side')));
          await tester.pumpAndSettle();
          await save(tester, 'einstellungen_${name}_menue');
        }
      }
    }
    // Zuletzt geöffnete Bilder als Kacheln.
    final folder = Directory.systemTemp.createTempSync('vibetch');
    addTearDown(() => folder.deleteSync(recursive: true));
    late final RecentImages recent;
    await tester.runAsync(() async {
      recent = RecentImages(folder);
      for (final (i, name) in const [
        'berge.png',
        'katze.jpg',
        'ein sehr langer Dateiname vom Urlaub.jpg',
        'plan.png',
        'hoch.png',
        'skizze-vibetch.png',
        'IMG_20261231_120000.jpg',
      ].indexed) {
        final recorder = ui.PictureRecorder();
        final size = i == 4 ? const Size(300, 700) : const Size(800, 500);
        Canvas(recorder)
          ..drawColor(
            HSVColor.fromAHSV(1, i * 50, 0.6, 0.8).toColor(),
            BlendMode.src,
          )
          ..drawCircle(size.center(Offset.zero), 140, Paint());
        final image = await recorder.endRecording().toImage(
          size.width.toInt(),
          size.height.toInt(),
        );
        await recent.add(OpenedImage(image, 'C:/Bilder/$name'));
      }
    });
    for (final (name, platform, size, ratio) in const [
      ('pc', TargetPlatform.windows, Size(1280, 860), 1.0),
      ('hoch', TargetPlatform.android, Size(1080, 2220), 3.0),
      ('quer', TargetPlatform.android, Size(2220, 1080), 3.0),
    ]) {
      debugDefaultTargetPlatformOverride = platform;
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = ratio;
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: VibetchApp(key: UniqueKey(), version: '1.5.0', recent: recent),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Menü'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Zuletzt geöffnet'));
      await tester.pumpAndSettle();
      // Jeder Dateizugriff braucht eine eigene Runde.
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();
      await save(tester, 'zuletzt_$name');
    }
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    // Fenster mit den Reglern an beiden Anschlägen.
    tester.view.physicalSize = const Size(1280, 860);
    tester.view.devicePixelRatio = 1;
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: VibetchApp(key: UniqueKey(), version: '1.5.0'),
      ),
    );
    await tester.pumpAndSettle();
    for (final name in ['size', 'hardness', 'hue']) {
      await tester.tap(
        find.byKey(ValueKey(name == 'hue' ? 'color-button' : 'stroke-button')),
      );
      await tester.pumpAndSettle();
      if (name == 'hardness') {
        await tester.tap(find.byKey(const ValueKey('stroke-button')));
        await tester.pumpAndSettle();
      }
      final slider = tester.getRect(find.byKey(ValueKey(name)));
      for (final (end, at) in [
        ('min', name == 'hue' ? slider.centerLeft : slider.bottomCenter),
        ('max', name == 'hue' ? slider.centerRight : slider.topCenter),
      ]) {
        final drag = await tester.startGesture(slider.center);
        await drag.moveTo(at);
        await drag.up();
        await tester.pumpAndSettle();
        await save(tester, 'rand_${name}_$end');
      }
    }
    debugDefaultTargetPlatformOverride = null;
    debugDisableShadows = true;
  });

  test('grelle weiche Farben übereinander', () async {
    const colors = [
      Color(0xFF0000FF),
      Color(0xFF00FF00),
      Color(0xFF00F5E4),
      Color(0xFFFF0000),
      Color(0xFFFF00C8),
      Color(0xFFFFE600),
      Color(0xFF000000),
    ];
    final sketch = Sketch.blank();
    Stroke soft(Color color, Offset a, Offset b) => Stroke(
      tool: Tool.brush,
      size: 110,
      color: color,
      softness: 1,
      points: [a, (a + b) / 2, b],
    );
    for (final (i, color) in colors.indexed) {
      final y = 90.0 + i * 150;
      sketch.commit(soft(color, Offset(80, y), Offset(1840, y)));
    }
    for (final (i, color) in colors.indexed) {
      final x = 200.0 + i * 250;
      sketch.commit(soft(color, Offset(x, 40), Offset(x, 1040)));
    }
    final data = await (await sketch.render()).toByteData(
      format: ui.ImageByteFormat.png,
    );
    File('build/render/mischen.png')
        .writeAsBytesSync(data!.buffer.asUint8List());
  });
}
