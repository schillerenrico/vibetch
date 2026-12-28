import 'dart:math' as math;
import 'dart:ui' as ui show AppExitResponse, AppExitType;

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_selector/file_selector.dart' show XFile;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../drawing/sketch.dart';
import '../drawing/stroke.dart';
import '../drawing/view_transform.dart';
import '../services/image_files.dart';
import 'color_picker.dart';
import 'floating_panel.dart';
import 'header.dart';
import 'save_dialog.dart';
import 'sketch_canvas.dart';
import 'theme.dart';

/// Verschiebbare Fenster neben den Knöpfen.
enum _Panel { tools, color }

/// Der einzige Bildschirm: Kopf, Zeichenfläche und Bedienung am Rand.
class SketchScreen extends StatefulWidget {
  final String version;
  final ImageFiles files;
  final String? initialPath;
  const SketchScreen({
    super.key,
    required this.version,
    required this.files,
    this.initialPath,
  });

  @override
  State<SketchScreen> createState() => _SketchScreenState();
}

class _SketchScreenState extends State<SketchScreen> {
  /// Durchmesser beim Regeln der Härte; in echter Größe wäre die Kante oft
  /// nicht zu erkennen.
  static const _hardnessPreview = 160.0;

  static const _toolIcons = {
    Tool.marker: Icons.border_color_rounded,
    Tool.brush: Icons.brush_rounded,
    Tool.shape: Icons.interests_rounded,
  };

  final _sketch = Sketch.blank();
  final _view = ViewTransform();
  late final AppLifecycleListener _lifecycle;

  Tool _tool = Tool.brush;
  HSVColor _color = HSVColor.fromColor(const Color(0xFF52A932));

  /// Stellung des Größenreglers je Werkzeug.
  final _levels = {Tool.marker: 0.45, Tool.brush: 0.2, Tool.shape: 0.2};

  /// Wird gerade Größe oder Härte geregelt? Dann steht die Vorschau mittig.
  bool _adjusting = false;

  /// Sie zeigt die Härte vergrößert statt der echten Größe.
  bool _enlarged = false;

  /// Härte der Kante beider Pinsel: 1 ist hart, 0 ganz weich. Der Marker hat
  /// eine feste.
  double _hardness = 1;

  /// Ist die Pipette an? Sie ist kein Werkzeug, [_tool] bleibt gewählt.
  bool _picking = false;

  /// Offene Fenster, das oberste zuletzt.
  final _panels = <_Panel>[];

  /// Verschobene Fenster bleiben als Palette offen, bis man sie schließt.
  final _moved = <_Panel>{};

  /// Läuft gerade ein Dateidialog?
  bool _busy = false;

  /// Wird gerade eine Datei über das Fenster gezogen?
  bool _dropping = false;

  /// Steht die Frage nach ungespeicherten Strichen schon da?
  bool _asking = false;

  /// Der Regler reicht bis zu 15 % der längeren Bildseite, unten feiner.
  double get _size {
    final level = _levels[_tool]!;
    final largest = math.max(20, _sketch.size.longestSide * 0.15);
    return 1 + (largest - 1) * level * level;
  }

  @override
  void initState() {
    super.initState();
    _view.show(_sketch.size);
    _lifecycle = AppLifecycleListener(onExitRequested: _exitRequested);
    final path = widget.initialPath;
    if (path != null) {
      _run(() async => _show(await widget.files.load(XFile(path))));
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _sketch.dispose();
    _view.dispose();
    super.dispose();
  }

  Future<ui.AppExitResponse> _exitRequested() async {
    if (!_sketch.isDirty) return ui.AppExitResponse.exit;
    _guard(
      () => ServicesBinding.instance.exitApplication(ui.AppExitType.required),
    );
    return ui.AppExitResponse.cancel;
  }

  /// Zurück-Taste von Android bei ungespeicherten Strichen.
  void _backPressed(bool didPop, Object? _) {
    if (!didPop) _guard(SystemNavigator.pop);
  }

  /// Führt [next] aus, bei ungespeicherten Strichen erst nach Rückfrage.
  Future<void> _guard(Future<void> Function() next) async {
    if (_asking) return;
    if (_sketch.isDirty) {
      _asking = true;
      final save = await askToSave(context);
      _asking = false;
      if (save == null || !mounted) return;
      if (save && !await _save()) return;
    }
    await next();
  }

  /// Ein Dateivorgang zur Zeit, Fehler als Meldung.
  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } on UserMessageException catch (e) {
      _toast(e.message);
    } catch (_) {
      _toast('Das hat nicht geklappt');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _show(OpenedImage? opened) {
    if (opened == null) return;
    if (!mounted) return opened.image.dispose();
    setState(() {
      _sketch.load(opened.image, opened.path);
      _view.show(_sketch.size);
    });
  }

  void _open() =>
      _guard(() => _run(() async => _show(await widget.files.open())));

  void _drop(DropDoneDetails details) {
    final file = details.files.where(ImageFiles.isImage).firstOrNull;
    if (file == null) {
      _toast('Das ist kein Bild');
      return;
    }
    _guard(() => _run(() async => _show(await widget.files.load(file))));
  }

  /// Liefert, ob gespeichert wurde.
  Future<bool> _save() async {
    var saved = false;
    await _run(() async {
      final top = _sketch.top;
      final image = await _sketch.render();
      try {
        final message = await widget.files.save(image, source: _sketch.path);
        if (message == null || !mounted) return;
        _sketch.markSaved(top);
        saved = true;
        _toast(message);
      } finally {
        image.dispose();
      }
    });
    return saved;
  }

  void _selectTool(Tool tool) => setState(() {
    _tool = tool;
    _picking = false;
    if (!_moved.contains(_Panel.tools)) _panels.remove(_Panel.tools);
  });

  void _startAdjusting({required bool enlarged}) => setState(() {
    _adjusting = true;
    _enlarged = enlarged;
  });

  void _toggle(_Panel panel) => setState(() {
    if (!_panels.remove(panel)) {
      _panels.add(panel);
      // Wer die Farbe im Fenster wählt, braucht die Pipette nicht mehr.
      if (panel == _Panel.color) _picking = false;
    }
    _moved.remove(panel);
  });

  void _togglePipette() => setState(() {
    _picking = !_picking;
    if (_picking) _panels.removeWhere((panel) => !_moved.contains(panel));
  });

  /// Ein Klick ins Bild schließt alle Fenster, die nicht verschoben wurden.
  /// Liefert, ob es welche gab.
  bool _dismissPanels() {
    if (_panels.every(_moved.contains)) return false;
    setState(() => _panels.removeWhere((panel) => !_moved.contains(panel)));
    return true;
  }

  void _raise(_Panel panel) {
    if (_panels.last == panel) return;
    setState(() {
      _panels
        ..remove(panel)
        ..add(panel);
    });
  }

  /// Farbe aus dem Bild: übernehmen und zurück zum Werkzeug.
  void _picked(Color color) {
    final hsv = HSVColor.fromColor(color);
    // Grau hat keinen Farbton, der Regler bleibt dann stehen.
    setState(() {
      _color = hsv.saturation == 0 ? hsv.withHue(_color.hue) : hsv;
      _picking = false;
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _sketch,
    builder: (context, child) => PopScope(
      canPop: !_sketch.isDirty,
      onPopInvokedWithResult: _backPressed,
      child: child!,
    ),
    child: _buildScreen(),
  );

  Widget _buildScreen() => CallbackShortcuts(
    bindings: {
      const SingleActivator(LogicalKeyboardKey.keyO, control: true): _open,
      const SingleActivator(LogicalKeyboardKey.keyS, control: true): _save,
      const SingleActivator(LogicalKeyboardKey.keyZ, control: true):
          _sketch.undo,
      const SingleActivator(LogicalKeyboardKey.keyY, control: true):
          _sketch.redo,
      const SingleActivator(
        LogicalKeyboardKey.keyZ,
        control: true,
        shift: true,
      ): _sketch.redo,
    },
    child: Focus(
      autofocus: true,
      child: Scaffold(
        body: DropTarget(
          onDragEntered: (_) => setState(() => _dropping = true),
          onDragExited: (_) => setState(() => _dropping = false),
          onDragDone: (details) {
            setState(() => _dropping = false);
            _drop(details);
          },
          child: SafeArea(
            child: Column(
              children: [
                Header(
                  version: widget.version,
                  onOpen: _busy ? null : _open,
                  onSave: _busy ? null : _save,
                ),
                Expanded(child: LayoutBuilder(builder: _buildArea)),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _buildArea(BuildContext context, BoxConstraints box) {
    _view.layout(box.biggest, MediaQuery.devicePixelRatioOf(context));
    return Stack(
      children: [
        Positioned.fill(
          child: SketchCanvas(
            sketch: _sketch,
            view: _view,
            tool: _tool,
            size: _size,
            color: _color.toColor(),
            softness: 1 - _hardness,
            onPick: _picking ? _picked : null,
            onPress: _dismissPanels,
          ),
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedOpacity(
              key: const ValueKey('size-preview'),
              opacity: _adjusting ? 1 : 0,
              duration: const Duration(milliseconds: 120),
              child: ListenableBuilder(
                listenable: _view,
                builder: (context, _) => CustomPaint(
                  painter: _SizePreview(
                    _enlarged ? _hardnessPreview : _size * _view.scale,
                    isMarker: _tool == Tool.marker,
                    softness: 1 - _hardness,
                  ),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          left: 10,
          top: 0,
          bottom: 0,
          child: Center(child: _sizeSlider(box.maxHeight)),
        ),
        Positioned(
          right: 10,
          top: 0,
          bottom: 0,
          child: Center(child: _toolButtons()),
        ),
        Positioned(left: 10, bottom: 8, child: _history()),
        Positioned(
          left: 100,
          right: 10,
          bottom: 8,
          child: Wrap(
            alignment: WrapAlignment.end,
            spacing: 18,
            runSpacing: 6,
            children: [if (_tool != Tool.marker) _hardnessBar(), _zoomBar()],
          ),
        ),
        for (final panel in _panels) _buildPanel(panel),
        if (_dropping)
          Positioned.fill(
            child: IgnorePointer(
              child: Container(
                key: const ValueKey('drop-hint'),
                margin: const EdgeInsets.all(8),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Palette.background.withValues(alpha: 0.75),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Palette.accent, width: 2),
                ),
                child: Text(
                  'Bild hier ablegen',
                  style: textStyle(22, weight: 800),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildPanel(_Panel panel) => switch (panel) {
    _Panel.tools => FloatingPanel(
      key: ValueKey(panel),
      anchor: (area, size) => _besideButtons(area, size, -54),
      onMoved: () => _moved.add(panel),
      onTouched: () => _raise(panel),
      child: _toolChoice(),
    ),
    _Panel.color => FloatingPanel(
      key: ValueKey(panel),
      anchor: (area, size) => _besideButtons(area, size, 0),
      onMoved: () => _moved.add(panel),
      onTouched: () => _raise(panel),
      child: ColorPicker(
        color: _color,
        onChanged: (color) => setState(() => _color = color),
      ),
    ),
  };

  /// Links neben den Knöpfen, [dy] über oder unter ihrer Mitte.
  static Offset _besideButtons(Size area, Size panel, double dy) => Offset(
    area.width - 78 - panel.width,
    (area.height - panel.height) / 2 + dy,
  );

  Widget _bar({required Widget child, EdgeInsets? padding}) => Material(
    color: Palette.panel,
    shape: const StadiumBorder(side: BorderSide(color: Palette.line)),
    child: Padding(padding: padding ?? EdgeInsets.zero, child: child),
  );

  Widget _sizeSlider(double height) => _bar(
    padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 10),
    child: SizedBox(
      width: 20,
      height: (height * 0.45).clamp(80, 300),
      child: RotatedBox(
        quarterTurns: 3,
        child: SliderTheme(
          data: sliderTheme,
          child: Slider(
            key: const ValueKey('size'),
            padding: EdgeInsets.zero,
            value: _levels[_tool]!,
            semanticFormatterCallback: (_) => '${_size.round()} Pixel',
            onChangeStart: (_) => _startAdjusting(enlarged: false),
            onChanged: (value) => setState(() => _levels[_tool] = value),
            onChangeEnd: (_) => setState(() => _adjusting = false),
          ),
        ),
      ),
    ),
  );

  Widget _toolButtons() => _bar(
    padding: const EdgeInsets.all(5),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [
        IconButton(
          key: const ValueKey('tool-button'),
          onPressed: () => _toggle(_Panel.tools),
          tooltip: 'Werkzeug',
          style: IconButton.styleFrom(
            fixedSize: const Size.square(48),
            foregroundColor: Palette.text,
            backgroundColor: _panels.contains(_Panel.tools)
                ? Palette.surface
                : null,
          ),
          icon: Icon(_toolIcons[_tool], size: 26),
        ),
        IconButton(
          key: const ValueKey('color-button'),
          onPressed: () => _toggle(_Panel.color),
          tooltip: 'Farbe',
          style: IconButton.styleFrom(
            fixedSize: const Size.square(48),
            backgroundColor: _panels.contains(_Panel.color)
                ? Palette.surface
                : null,
          ),
          icon: Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _color.toColor(),
              border: Border.all(color: Colors.white, width: 2),
            ),
          ),
        ),
        IconButton(
          key: const ValueKey('pipette-button'),
          onPressed: _togglePipette,
          tooltip: 'Pipette',
          style: IconButton.styleFrom(
            fixedSize: const Size.square(48),
            foregroundColor: Palette.text,
            backgroundColor: _picking ? Palette.surface : null,
          ),
          icon: const Icon(Icons.colorize_rounded, size: 26),
        ),
      ],
    ),
  );

  Widget _toolChoice() => Padding(
    padding: const EdgeInsets.fromLTRB(2, 6, 8, 6),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const PanelGrip(),
        for (final tool in Tool.values)
          IconButton(
            onPressed: () => _selectTool(tool),
            tooltip: tool.label,
            isSelected: tool == _tool,
            style: IconButton.styleFrom(
              fixedSize: const Size.square(48),
              foregroundColor: tool == _tool ? Palette.accent : Colors.white70,
            ),
            icon: Icon(_toolIcons[tool], size: 26),
          ),
      ],
    ),
  );

  Widget _history() => ListenableBuilder(
    listenable: _sketch,
    builder: (context, _) => _dimBar(
      child: Row(
        children: [
          _quiet(
            Icons.undo_rounded,
            'Rückgängig',
            _sketch.canUndo ? _sketch.undo : null,
          ),
          _quiet(
            Icons.redo_rounded,
            'Wiederholen',
            _sketch.canRedo ? _sketch.redo : null,
          ),
        ],
      ),
    ),
  );

  /// Block im Ton des Hintergrunds, auf dem die Bedienung über jedem Bild lesbar bleibt.
  Widget _dimBar({required Widget child, EdgeInsets? padding}) => Material(
    color: Palette.background.withValues(alpha: 0.9),
    shape: const StadiumBorder(),
    child: Padding(padding: padding ?? EdgeInsets.zero, child: child),
  );

  Widget _quiet(IconData icon, String label, VoidCallback? onPressed) =>
      IconButton(
        onPressed: onPressed,
        tooltip: label,
        color: Palette.muted,
        disabledColor: Colors.white24,
        constraints: const BoxConstraints.tightFor(width: 40, height: 40),
        padding: EdgeInsets.zero,
        style: IconButton.styleFrom(
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        icon: Icon(icon, size: 20),
      );

  Widget _hardnessBar() => _dimBar(
    padding: const EdgeInsets.only(left: 16, right: 20),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Tooltip(
          message: 'Härte',
          child: Icon(
            Icons.blur_circular_rounded,
            size: 20,
            color: Palette.muted,
          ),
        ),
        _percent(_hardness),
        _quietSlider(
          key: const ValueKey('hardness'),
          width: 100,
          value: _hardness,
          onChanged: (value) => setState(() => _hardness = value),
          onChangeStart: (_) => _startAdjusting(enlarged: true),
          onChangeEnd: (_) => setState(() => _adjusting = false),
        ),
      ],
    ),
  );

  Widget _zoomBar() => ListenableBuilder(
    listenable: _view,
    builder: (context, _) => _dimBar(
      padding: const EdgeInsets.only(left: 16, right: 20),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_view.rotation != 0) ...[
            SizedBox(
              width: 36,
              child: Text(
                '${(_view.rotation * 180 / math.pi).round() % 360}°',
                key: const ValueKey('angle'),
                textAlign: TextAlign.right,
                style: textStyle(13, weight: 700, color: Palette.muted),
              ),
            ),
            _quiet(
              Icons.screen_rotation_alt_rounded,
              'Ansicht gerade stellen',
              _view.straighten,
            ),
          ],
          _percent(_view.zoom),
          _quietSlider(
            key: const ValueKey('zoom'),
            width: MediaQuery.sizeOf(context).width < 600 ? 72 : 116,
            value: _view.level,
            onChanged: (value) => _view.level = value,
          ),
        ],
      ),
    ),
  );

  Widget _percent(double value) => Container(
    width: 48,
    margin: const EdgeInsets.only(right: 14),
    child: Text(
      '${(value * 100).round()} %',
      textAlign: TextAlign.right,
      style: textStyle(13, weight: 700, color: Palette.muted),
    ),
  );

  Widget _quietSlider({
    required Key key,
    required double width,
    required double value,
    required ValueChanged<double> onChanged,
    ValueChanged<double>? onChangeStart,
    ValueChanged<double>? onChangeEnd,
  }) => SizedBox(
    width: width,
    height: 40,
    child: SliderTheme(
      data: sliderTheme.copyWith(
        trackHeight: 3,
        activeTrackColor: Palette.muted,
        inactiveTrackColor: Colors.white24,
        thumbColor: Colors.white,
        thumbShape: const RoundSliderThumbShape(
          enabledThumbRadius: 6,
          elevation: 0,
          pressedElevation: 0,
        ),
      ),
      child: Slider(
        key: key,
        padding: EdgeInsets.zero,
        value: value,
        onChanged: onChanged,
        onChangeStart: onChangeStart,
        onChangeEnd: onChangeEnd,
      ),
    ),
  );
}

/// Vorschau in der Mitte: ein Tupfer mit Größe und Härte, beim Marker in
/// der Form seiner Spitze.
class _SizePreview extends CustomPainter {
  final double diameter;
  final bool isMarker;
  final double softness;
  const _SizePreview(
    this.diameter, {
    required this.isMarker,
    required this.softness,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    Stroke(
      tool: isMarker ? Tool.marker : Tool.brush,
      size: diameter,
      // Immer rot, damit er auf jedem Bild auffällt.
      color: Palette.red,
      softness: softness,
      points: [center],
    ).paint(canvas, opacity: 1);
    paintToolOutline(
      canvas,
      center,
      diameter,
      circle: !isMarker,
      nib: isMarker,
    );
  }

  @override
  bool shouldRepaint(_SizePreview old) =>
      old.diameter != diameter ||
      old.isMarker != isMarker ||
      old.softness != softness;
}
