import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_selector/file_selector.dart' show XFile;
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vibetch/drawing/sketch.dart';
import 'package:vibetch/drawing/stroke.dart';
import 'package:vibetch/drawing/view_transform.dart';
import 'package:vibetch/main.dart';
import 'package:vibetch/services/image_files.dart';
import 'package:vibetch/ui/sketch_canvas.dart';
import 'package:vibetch/ui/theme.dart';

/// Öffnet ein rotes Bild und merkt sich, was gespeichert wurde.
class FakeFiles extends ImageFiles {
  final saved = <Size>[];
  int opened = 0;

  @override
  Future<OpenedImage?> open() => load(XFile('C:/Bilder/rot.png'));

  @override
  Future<OpenedImage> load(XFile file) async {
    opened++;
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawColor(const Color(0xFFFF0000), BlendMode.src);
    return OpenedImage(
      recorder.endRecording().toImageSync(400, 300),
      file.path,
    );
  }

  @override
  Future<String?> save(ui.Image image, {String? source}) async {
    saved.add(Size(image.width.toDouble(), image.height.toDouble()));
    return 'Skizze.png gespeichert';
  }
}

void main() {
  late FakeFiles files;

  Future<void> start(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    files = FakeFiles();
    await tester.pumpWidget(VibetchApp(version: '0.1.0', files: files));
    await tester.pumpAndSettle();
  }

  SketchCanvas canvas(WidgetTester tester) =>
      tester.widget(find.byType(SketchCanvas));
  Sketch sketch(WidgetTester tester) => canvas(tester).sketch;
  ViewTransform view(WidgetTester tester) => canvas(tester).view;

  const middle = Offset(640, 450);

  Future<void> draw(WidgetTester tester) async {
    await tester.dragFrom(
      middle,
      const Offset(120, 40),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
  }

  Future<void> settleImages(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('Name steht mittig, Öffnen links, Speichern rechts', (
    tester,
  ) async {
    await start(tester);
    // Logo und Name stehen zusammen mittig.
    final logo = tester.getRect(find.byType(Image));
    final name = tester.getRect(find.text('Vibetch'));
    expect((logo.left + name.right) / 2, closeTo(640, 1));
    expect(find.bySemanticsLabel(RegExp(r'v0\.1\.0')), findsOneWidget);
    expect(tester.getCenter(find.byTooltip('Bild öffnen')).dx, lessThan(60));
    expect(tester.getCenter(find.byTooltip('Speichern')).dx, greaterThan(1220));
  });

  testWidgets('Zeichnen, Rückgängig und Wiederholen', (tester) async {
    await start(tester);
    await draw(tester);
    expect(sketch(tester).strokeCount, 1);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.pump();
    expect(sketch(tester).strokeCount, 0);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyY);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
    await tester.pump();
    expect(sketch(tester).strokeCount, 1);
  });

  testWidgets('zwei Finger drehen und zoomen nur die Ansicht', (tester) async {
    await start(tester);
    final zoom = view(tester).zoom;
    final a = await tester.startGesture(middle, pointer: 1);
    await a.moveBy(const Offset(30, 0));
    expect(sketch(tester).live, isNotNull);
    final b = await tester.startGesture(
      middle + const Offset(130, 0),
      pointer: 2,
    );
    expect(sketch(tester).live, isNull);
    for (var i = 0; i < 10; i++) {
      await b.moveBy(const Offset(5, 15));
    }
    await tester.pump();
    expect(view(tester).rotation, greaterThan(0.5));
    expect(view(tester).zoom, greaterThan(zoom * 1.3));
    await a.moveBy(const Offset(5, 5));
    await a.up();
    // Der übrige Finger zeichnet nicht weiter.
    await b.moveBy(const Offset(50, 0));
    await b.up();
    await tester.pump();
    expect(sketch(tester).strokeCount, 0);
    expect(sketch(tester).size, const Size(1920, 1080));

    await tester.tap(find.byTooltip('Ansicht gerade stellen'));
    await tester.pumpAndSettle();
    expect(view(tester).rotation, 0);
    expect(find.byTooltip('Ansicht gerade stellen'), findsNothing);
  });

  testWidgets('auch kleine Drehungen bleiben, nichts rastet ein', (
    tester,
  ) async {
    await start(tester);
    final a = await tester.startGesture(middle, pointer: 1);
    final b = await tester.startGesture(
      middle + const Offset(200, 0),
      pointer: 2,
    );
    await b.moveBy(const Offset(40, 8));
    expect(view(tester).rotation, closeTo(math.atan2(8, 240), 1e-6));
    await a.up();
    await b.up();
  });

  testWidgets('Mausrad zoomt, mit Umschalt dreht es', (tester) async {
    await start(tester);
    final zoom = view(tester).zoom;
    final mouse = TestPointer(9, PointerDeviceKind.mouse)..hover(middle);
    await tester.sendEventToBinding(mouse.scroll(const Offset(0, -100)));
    expect(view(tester).zoom, closeTo(zoom * 1.15, 1e-6));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
    await tester.sendEventToBinding(mouse.scroll(const Offset(0, 100)));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
    expect(view(tester).rotation, greaterThan(0));
    await tester.pumpAndSettle();
  });

  testWidgets('Größenkreis nur, solange der Regler gehalten wird', (
    tester,
  ) async {
    await start(tester);
    double opacity() => tester
        .widget<AnimatedOpacity>(find.byKey(const ValueKey('size-preview')))
        .opacity;
    final size = canvas(tester).size;
    expect(opacity(), 0);
    final slider = find.byKey(const ValueKey('size'));
    expect(tester.getCenter(slider).dx, lessThan(60));
    final gesture = await tester.startGesture(tester.getCenter(slider));
    await gesture.moveBy(const Offset(0, -60));
    await tester.pump();
    expect(opacity(), 1);
    expect(canvas(tester).size, greaterThan(size));
    // Roter Tupfer in echter Größe.
    final preview = find.descendant(
      of: find.byKey(const ValueKey('size-preview')),
      matching: find.byType(CustomPaint),
    );
    expect(
      preview,
      paints
        ..circle(color: Palette.red)
        ..circle(radius: canvas(tester).size * view(tester).scale / 2 + 0.75),
    );
    await gesture.up();
    await tester.pumpAndSettle();
    expect(opacity(), 0);

    // Beim Marker nur die Spitze, kein Kreis.
    await tester.tap(find.byKey(const ValueKey('tool-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Marker'));
    await tester.pumpAndSettle();
    final marker = await tester.startGesture(tester.getCenter(slider));
    await marker.moveBy(const Offset(0, -60));
    await tester.pump();
    expect(
      preview,
      paints
        ..path()
        ..rect(),
    );
    expect(preview, isNot(paints..circle()));
    await marker.up();
    await tester.pumpAndSettle();
  });

  testWidgets('Umriss folgt dem Zeiger, rechte Taste zeigt Verschieben', (
    tester,
  ) async {
    await start(tester);
    final outline = find.byKey(const ValueKey('cursor'));
    final mouse = await tester.createGesture(
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryButton,
    );
    MouseCursor? cursor() =>
        RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1);
    await mouse.addPointer(location: Offset.zero);
    await tester.pump();
    expect(outline, isNot(paints..circle()));
    await mouse.moveTo(middle);
    await tester.pump();
    // Die Linie liegt außerhalb der Fläche.
    final radius = canvas(tester).size * view(tester).scale / 2 + 0.75;
    expect(
      outline,
      paints..circle(x: middle.dx, y: middle.dy - 56, radius: radius),
    );
    expect(cursor(), SystemMouseCursors.precise);

    final before = view(tester).center;
    await mouse.down(middle);
    await tester.pump();
    expect(cursor(), SystemMouseCursors.move);
    await mouse.moveBy(const Offset(30, 20));
    await tester.pump();
    expect(view(tester).center, before + const Offset(30, 20));
    await mouse.up();
    await tester.pump();
    expect(cursor(), SystemMouseCursors.precise);
    expect(outline, findsOneWidget);
    expect(sketch(tester).strokeCount, 0);
  });

  for (final key in [LogicalKeyboardKey.control, LogicalKeyboardKey.shift]) {
    testWidgets('${key.keyLabel} und rechte Maustaste drehen die Ansicht', (
      tester,
    ) async {
      await start(tester);
      final center = tester.getCenter(find.byType(SketchCanvas));
      final icon = find.byKey(const ValueKey('rotate-cursor'));
      final middleOfImage = view(tester).center;
      await tester.sendKeyDownEvent(key);
      final mouse = await tester.startGesture(
        center + const Offset(200, 0),
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryButton,
      );
      await tester.pump();
      expect(icon, findsOneWidget);
      // Eine Vierteldrehung im Kreis um die Mitte.
      for (var i = 1; i <= 9; i++) {
        await mouse.moveTo(
          center + Offset.fromDirection(i * math.pi / 18, 200),
        );
      }
      await tester.pump();
      expect(view(tester).rotation, closeTo(math.pi / 2, 1e-6));
      expect(find.text('90°'), findsOneWidget);
      expect(
        tester.getCenter(find.text('90°')).dx,
        lessThan(tester.getCenter(find.byTooltip('Ansicht gerade stellen')).dx),
      );
      view(tester).transform(rotation: -math.pi / 2 - 0.5);
      await tester.pump();
      expect(find.text('331°'), findsOneWidget);
      view(tester).transform(rotation: math.pi / 2 + 0.5);
      expect((view(tester).center - middleOfImage).distance, lessThan(1e-6));
      expect(tester.getCenter(icon), center + const Offset(0, 200));
      await mouse.up();
      await tester.sendKeyUpEvent(key);
      await tester.pumpAndSettle();
      expect(icon, findsNothing);
      expect(sketch(tester).strokeCount, 0);
    });
  }

  testWidgets('neu geöffnete und angefasste Fenster liegen oben', (
    tester,
  ) async {
    await start(tester);
    await tester.tap(find.byKey(const ValueKey('color-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tool-button')));
    await tester.pumpAndSettle();
    // Der Marker liegt über dem Farbfeld und ist erreichbar.
    final marker = find.byTooltip('Marker');
    final shade = find.byKey(const ValueKey('shade'));
    expect(tester.getRect(shade).contains(tester.getCenter(marker)), isTrue);
    expect(marker.hitTestable(), findsOneWidget);
    // Anfassen holt den Farbwähler nach vorn, ohne ihn zu verschieben.
    final before = tester.getRect(shade);
    await tester.tapAt(before.topLeft + const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(tester.getRect(shade), before);
    expect(marker.hitTestable(), findsNothing);
    // Neu geöffnet liegt das Werkzeug wieder oben.
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byKey(const ValueKey('tool-button')));
      await tester.pumpAndSettle();
    }
    expect(marker.hitTestable(), findsOneWidget);
  });

  testWidgets('Pipette zeigt über dem Zeiger die Farbe darunter', (
    tester,
  ) async {
    await start(tester);
    await tester.tap(find.byTooltip('Bild öffnen'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('pipette-button')));
    await tester.pumpAndSettle();
    final color = canvas(tester).color;
    final preview = find.byKey(const ValueKey('pick-preview'));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(middle);
    await settleImages(tester);
    expect(
      preview,
      paints
        ..circle()
        ..circle()
        ..circle(
          x: middle.dx + 12,
          y: middle.dy - 56 - 50,
          color: const Color(0xFFFF0000),
        ),
    );
    expect(
      RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1),
      SystemMouseCursors.none,
    );
    // Nur eine Vorschau, gewählt ist noch nichts.
    expect(canvas(tester).color, color);
    // Neben dem Bild gibt es keine Farbe.
    await mouse.moveTo(const Offset(150, 150));
    await settleImages(tester);
    expect(preview, isNot(paints..circle()));
  });

  testWidgets('hereingezogene Bilder öffnen, vorher Rückfrage', (tester) async {
    await start(tester);
    DropTarget target() => tester.widget(find.byType(DropTarget));
    Future<void> drop(String path) async {
      target().onDragEntered!(
        DropEventDetails(localPosition: middle, globalPosition: middle),
      );
      await tester.pump();
      expect(find.text('Bild hier ablegen'), findsOneWidget);
      target().onDragDone!(
        DropDoneDetails(
          files: [DropItemFile(path)],
          localPosition: middle,
          globalPosition: middle,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Bild hier ablegen'), findsNothing);
    }

    await drop('C:/Bilder/Notiz.txt');
    expect(files.opened, 0);
    expect(find.text('Das ist kein Bild'), findsOneWidget);

    await drop('C:/Bilder/Foto.JPG');
    expect(files.opened, 1);
    expect(sketch(tester).path, 'C:/Bilder/Foto.JPG');

    await draw(tester);
    await drop('C:/Bilder/zwei.png');
    expect(files.opened, 1);
    expect(find.text('Zeichnung nicht gespeichert'), findsOneWidget);
    await tester.tap(find.text('Verwerfen'));
    await tester.pumpAndSettle();
    expect(sketch(tester).path, 'C:/Bilder/zwei.png');
    expect(sketch(tester).strokeCount, 0);
  });

  testWidgets('Härte: Vorschau beim Regeln, nicht beim Marker', (tester) async {
    await start(tester);
    double opacity() => tester
        .widget<AnimatedOpacity>(find.byKey(const ValueKey('size-preview')))
        .opacity;
    final slider = find.byKey(const ValueKey('hardness'));
    final zoom = find.byKey(const ValueKey('zoom'));
    expect(tester.getCenter(slider).dx, lessThan(tester.getRect(zoom).left));
    expect(tester.getCenter(slider).dy, tester.getCenter(zoom).dy);
    expect(find.text('100 %'), findsOneWidget);
    await draw(tester);
    expect(sketch(tester).top!.softness, 0);
    final gesture = await tester.startGesture(
      tester.getRect(slider).centerRight - const Offset(1, 0),
    );
    for (var i = 0; i < 12; i++) {
      await gesture.moveBy(const Offset(-10, 0));
      await tester.pump();
    }
    expect(opacity(), 1);
    expect(find.text('0 %'), findsOneWidget);
    // Groß und rot, unabhängig von Werkzeuggröße und Farbe.
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('size-preview')),
        matching: find.byType(CustomPaint),
      ),
      paints
        ..circle(radius: 40)
        ..circle(radius: 80)
        ..circle(radius: 80.75),
    );
    await gesture.up();
    await tester.pumpAndSettle();
    expect(opacity(), 0);
    await draw(tester);
    expect(sketch(tester).top!.softness, 1);

    await tester.tap(find.byKey(const ValueKey('tool-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Marker'));
    await tester.pumpAndSettle();
    expect(slider, findsNothing);
  });

  testWidgets('Werkzeugwahl schließt, verschoben bleibt sie offen', (
    tester,
  ) async {
    await start(tester);
    final button = find.byKey(const ValueKey('tool-button'));
    await tester.tap(button);
    await tester.pumpAndSettle();
    final marker = find.byTooltip('Marker');
    expect(marker, findsOneWidget);
    expect(find.byTooltip('Pinsel'), findsOneWidget);
    expect(find.byTooltip('Formpinsel'), findsOneWidget);
    // Direkt neben den Knöpfen.
    expect(
      tester.getCenter(button).dx - tester.getCenter(marker).dx,
      inInclusiveRange(60, 260),
    );
    await tester.tap(marker);
    await tester.pumpAndSettle();
    expect(canvas(tester).tool, Tool.marker);
    expect(marker, findsNothing);

    await tester.tap(button);
    await tester.pumpAndSettle();
    final before = tester.getCenter(marker);
    await tester.dragFrom(
      before + const Offset(-32, 0),
      const Offset(-300, 100),
    );
    await tester.pumpAndSettle();
    expect(tester.getCenter(marker), before + const Offset(-300, 100));
    await tester.tap(find.byTooltip('Pinsel'));
    await tester.pumpAndSettle();
    expect(canvas(tester).tool, Tool.brush);
    expect(marker, findsOneWidget);
    expect(sketch(tester).strokeCount, 0);
  });

  testWidgets('Farbwähler ändert die Farbe', (tester) async {
    await start(tester);
    await tester.tap(find.byKey(const ValueKey('color-button')));
    await tester.pumpAndSettle();
    final shade = tester.getRect(find.byKey(const ValueKey('shade')));
    final hue = tester.getRect(find.byKey(const ValueKey('hue')));
    await tester.tapAt(hue.centerLeft + Offset(hue.width * 2 / 3, 0));
    await tester.pump();
    // In die Ecke ziehen; das Fenster ist dort abgerundet.
    await tester.dragFrom(shade.center, shade.topRight - shade.center);
    await tester.pumpAndSettle();
    final color = canvas(tester).color;
    expect(color.b, closeTo(1, 0.02));
    expect(color.r + color.g, lessThan(0.05));
    // Ziehen im Farbfeld verschiebt das Fenster nicht.
    await tester.dragFrom(shade.center, const Offset(-50, 30));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byKey(const ValueKey('shade'))), shade);
    final chosen = canvas(tester).color;
    await tester.tap(find.byKey(const ValueKey('color-button')));
    await tester.pumpAndSettle();
    await draw(tester);
    expect(sketch(tester).top!.color, chosen);
  });

  testWidgets(
    'Klick ins Bild schließt den Farbwähler, wenn er nicht verschoben '
    'wurde',
    (tester) async {
      await start(tester);
      final button = find.byKey(const ValueKey('color-button'));
      final shade = find.byKey(const ValueKey('shade'));
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(canvas(tester).onPick, isNull);

      // Ein Klick schließt nur, ein Strich zeichnet dabei schon.
      await tester.tapAt(middle);
      await tester.pumpAndSettle();
      expect(shade, findsNothing);
      expect(sketch(tester).strokeCount, 0);
      await tester.tapAt(middle);
      await tester.pumpAndSettle();
      expect(sketch(tester).strokeCount, 1);
      await tester.tap(button);
      await tester.pumpAndSettle();
      await draw(tester);
      expect(shade, findsNothing);
      expect(sketch(tester).strokeCount, 2);

      // Herausgezogen bleibt er offen.
      await tester.tap(button);
      await tester.pumpAndSettle();
      final grip = tester.getRect(shade).centerLeft - const Offset(9, 0);
      await tester.dragFrom(grip, const Offset(-60, -150));
      await tester.pumpAndSettle();
      await draw(tester);
      expect(shade, findsOneWidget);
      expect(sketch(tester).strokeCount, 3);

      // Neu geöffnet gilt er wieder als nicht verschoben.
      await tester.tap(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
      await tester.tapAt(middle);
      await tester.pumpAndSettle();
      expect(shade, findsNothing);
    },
  );

  testWidgets('Pipette nimmt eine Farbe und kehrt zum Werkzeug zurück', (
    tester,
  ) async {
    await start(tester);
    await tester.tap(find.byTooltip('Bild öffnen'));
    await tester.pumpAndSettle();
    expect(sketch(tester).size, const Size(400, 300));
    final tools = find.byKey(const ValueKey('tool-button'));
    await tester.tap(tools);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Formpinsel'));
    await tester.pumpAndSettle();

    final pipette = find.byTooltip('Pipette');
    await tester.tap(pipette);
    await tester.pumpAndSettle();
    expect(canvas(tester).onPick, isNotNull);
    // Der Knopf zeigt weiter das Werkzeug, zu dem es zurückgeht.
    expect(
      find.descendant(
        of: tools,
        matching: find.byIcon(Icons.interests_rounded),
      ),
      findsOneWidget,
    );

    // Neben dem Bild gibt es nichts aufzunehmen, die Pipette bleibt an.
    await tester.tapAt(const Offset(150, 150));
    await settleImages(tester);
    expect(canvas(tester).onPick, isNotNull);

    // Übernommen wird erst beim Loslassen.
    final before = canvas(tester).color;
    final gesture = await tester.startGesture(middle);
    await gesture.moveBy(const Offset(30, 10));
    await settleImages(tester);
    expect(canvas(tester).color, before);
    await gesture.up();
    await settleImages(tester);
    expect(canvas(tester).color, const Color(0xFFFF0000));
    expect(canvas(tester).onPick, isNull);
    expect(canvas(tester).tool, Tool.shape);
    expect(sketch(tester).strokeCount, 0);

    // Der Farbwähler beendet die Pipette, das Werkzeug bleibt.
    await tester.tap(pipette);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('color-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('shade')), findsOneWidget);
    expect(canvas(tester).onPick, isNull);
    expect(canvas(tester).tool, Tool.shape);

    // Die Pipette schließt ihn, ein zweiter Druck schaltet sie aus.
    await tester.tap(pipette);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('shade')), findsNothing);
    await tester.tap(pipette);
    await tester.pumpAndSettle();
    expect(canvas(tester).onPick, isNull);
  });

  testWidgets('Zurück-Taste fragt bei ungespeicherten Strichen', (
    tester,
  ) async {
    final calls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        calls.add(call.method);
        return null;
      },
    );
    await start(tester);
    await draw(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Zeichnung nicht gespeichert'), findsOneWidget);
    expect(calls, isNot(contains('SystemNavigator.pop')));
    await tester.tap(find.text('Verwerfen'));
    await tester.pumpAndSettle();
    expect(calls, contains('SystemNavigator.pop'));
  });

  testWidgets('Speichern und Rückfrage bei ungespeicherten Strichen', (
    tester,
  ) async {
    await start(tester);
    await draw(tester);
    await tester.tap(find.byTooltip('Bild öffnen'));
    await tester.pumpAndSettle();
    expect(files.opened, 0);
    expect(find.text('Zeichnung nicht gespeichert'), findsOneWidget);
    // Mitten im Fenster.
    final panel = tester.getCenter(
      find
          .descendant(of: find.byType(Dialog), matching: find.byType(Material))
          .first,
    );
    expect(panel, const Offset(640, 430));
    await tester.tap(find.text('Speichern'));
    await settleImages(tester);
    expect(files.saved, [const Size(1920, 1080)]);
    expect(files.opened, 1);
    expect(sketch(tester).isDirty, isFalse);
    expect(find.text('Zeichnung nicht gespeichert'), findsNothing);

    await draw(tester);
    final exit = await tester.binding.handleRequestAppExit();
    await tester.pumpAndSettle();
    expect(exit, ui.AppExitResponse.cancel);
    // Ein zweites Schließen fragt nicht doppelt.
    await tester.binding.handleRequestAppExit();
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    expect(sketch(tester).strokeCount, 1);
  });

  testWidgets('auf schmalen Displays läuft nichts über', (tester) async {
    await start(tester);
    tester.view.physicalSize = const Size(360, 640);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('color-button')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    view(tester).transform(rotation: 0.3, scale: 20);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Ansicht gerade stellen'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
