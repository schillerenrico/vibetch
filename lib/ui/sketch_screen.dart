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
import '../services/settings.dart';
import 'color_picker.dart';
import 'floating_panel.dart';
import 'header.dart';
import 'menu_drawer.dart';
import 'save_dialog.dart';
import 'settings_dialog.dart';
import 'sketch_canvas.dart';
import 'theme.dart';
import 'toast.dart';
import 'tour.dart';
import 'tour_arrow.dart';

/// Verschiebbare Fenster neben den Knöpfen.
enum _Panel { tools, size, hardness, color }

/// Der einzige Bildschirm: Kopf, Zeichenfläche und Bedienung am Rand.
class SketchScreen extends StatefulWidget {
  final String version;
  final ImageFiles files;
  final String? initialPath;

  /// Beginnt mit der Einführung.
  final bool showIntro;

  /// Rand der Werkzeugleiste beim Start.
  final ToolbarSide toolbarSide;
  final bool toolbarVisible;
  const SketchScreen({
    super.key,
    required this.version,
    required this.files,
    this.initialPath,
    this.showIntro = false,
    this.toolbarSide = ToolbarSide.right,
    this.toolbarVisible = true,
  });

  @override
  State<SketchScreen> createState() => _SketchScreenState();
}

class _SketchScreenState extends State<SketchScreen> {
  /// Durchmesser beim Regeln der Härte; in echter Größe wäre die Kante oft
  /// nicht zu erkennen.
  static const _hardnessPreview = 160.0;

  static const _toolKeys = {
    Tool.marker: (LogicalKeyboardKey.keyM, 'M'),
    Tool.brush: (LogicalKeyboardKey.keyB, 'B'),
    Tool.shape: (LogicalKeyboardKey.keyF, 'F'),
  };

  /// Worauf Vibi in der Einführung zeigt.
  final _tourKeys = {
    for (final target in TourTarget.values) target: GlobalKey(),
  };

  final _scaffold = GlobalKey<ScaffoldState>();
  final _sketch = Sketch.blank();
  final _view = ViewTransform();
  late final AppLifecycleListener _lifecycle;

  late ToolbarSide _side = widget.toolbarSide;
  late bool _isToolbarVisible = widget.toolbarVisible;

  /// Die Einführung zeigt auf die Leiste, auch wenn sie sonst ausgeblendet ist.
  late bool _isTouring = widget.showIntro;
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

  bool get _hasHardness => _tool != Tool.marker;

  /// Ist die Pipette an? Sie ist kein Werkzeug, [_tool] bleibt gewählt.
  bool _picking = false;

  /// Offene Fenster, das oberste zuletzt.
  final _panels = <_Panel>[];

  /// Verschobene Fenster bleiben als Palette offen, bis man sie schließt.
  final _moved = <_Panel>{};

  /// Offene Fenster, die mit der Werkzeugleiste unsichtbar geworden sind.
  final _hidden = <_Panel>{};

  final _zoomLevels = MenuController();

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
    if (widget.showIntro) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        await showTour(context, _tourKeys, _side);
        if (mounted) setState(() => _isTouring = false);
      });
    }
    _lifecycle = AppLifecycleListener(onExitRequested: _exitRequested);
    final path = widget.initialPath;
    if (path != null) {
      _run(() async => _show(await widget.files.load(XFile(path))));
    } else {
      _takeHandedOver();
    }
    widget.files.onHandedOver(() => _guard(_takeHandedOver));
  }

  /// Holt ein Bild ab, das eine andere App übergeben hat. Erst das Laden sperrt
  /// die Knöpfe, nicht schon die Nachfrage.
  Future<void> _takeHandedOver() async {
    try {
      final file = await widget.files.handedOver();
      if (file == null || !mounted) return;
      await _run(() async => _show(await widget.files.load(file)));
    } on UserMessageException catch (e) {
      _toast(e.message, isError: true);
    }
  }

  @override
  void dispose() {
    widget.files.onHandedOver(null);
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
    if (didPop) return;
    if (_scaffold.currentState!.isDrawerOpen) return _closeMenu();
    _guard(SystemNavigator.pop);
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
      _toast(e.message, isError: true);
    } catch (_) {
      _toast('Das hat nicht geklappt', isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _toast(String message, {bool isError = false}) {
    if (!mounted) return;
    // Auf schmalen Displays bleibt eine Leiste unten in der Ecke daneben frei.
    final isBeside =
        _isToolbarVisible &&
        _side.isBottomCorner &&
        MediaQuery.sizeOf(context).width < 600;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        Toast(
          message,
          isError: isError,
          inset: EdgeInsets.fromLTRB(
            isBeside && _side.isLeft ? 78 : 16,
            8,
            isBeside && _side.isRight ? 78 : 16,
            _isToolbarVisible && _side == ToolbarSide.bottom
                ? _marginBelow
                : 60,
          ),
        ),
      );
  }

  void _show(OpenedImage? opened) {
    if (opened == null) return;
    if (!mounted) return opened.image.dispose();
    setState(() {
      _sketch.load(opened.image, opened.path);
      _view.show(_sketch.size);
    });
  }

  void _openMenu() {
    setState(_closeUnmoved);
    _scaffold.currentState!.openDrawer();
  }

  void _closeMenu() => _scaffold.currentState?.closeDrawer();

  void _open() {
    _closeMenu();
    _guard(() => _run(() async => _show(await widget.files.open())));
  }

  void _drop(DropDoneDetails details) {
    final file = details.files.where(ImageFiles.isImage).firstOrNull;
    if (file == null) {
      _toast('Das ist kein Bild', isError: true);
      return;
    }
    _guard(() => _run(() async => _show(await widget.files.load(file))));
  }

  /// Liefert, ob gespeichert wurde.
  Future<bool> _save() async {
    _closeMenu();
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
    _adjusting = false;
    if (_closesByItself(_Panel.tools)) _panels.remove(_Panel.tools);
  });

  void _startAdjusting({required bool enlarged}) => setState(() {
    _adjusting = true;
    _enlarged = enlarged;
  });

  void _openSettings() {
    setState(_closeUnmoved);
    showSettingsDialog(
      context,
      toolbarSide: _side,
      onToolbarSide: _placeAt,
      toolbarVisible: _isToolbarVisible,
      onToolbarVisible: _showToolbar,
    );
  }

  Future<void> _placeAt(ToolbarSide side) async {
    setState(() => _side = side);
    if (!await saveToolbarSide(side)) {
      _toast('Einstellung nicht gespeichert', isError: true);
    }
  }

  /// Mit der Leiste verschwinden auch alle Fenster und kommen mit ihr an
  /// derselben Stelle wieder.
  Future<void> _showToolbar(bool isVisible) async {
    setState(() {
      _isToolbarVisible = isVisible;
      if (isVisible) {
        // Ein inzwischen per Taste geöffnetes Fenster hat Vorrang.
        if (_panels.any(_closesByItself)) {
          _panels.removeWhere(
            (panel) => _hidden.contains(panel) && !_moved.contains(panel),
          );
        }
        _hidden.clear();
      } else {
        _hidden.addAll(_panels);
      }
    });
    if (!await saveToolbarVisible(isVisible)) {
      _toast('Einstellung nicht gespeichert', isError: true);
    }
  }

  void _toggle(_Panel panel) => setState(() {
    // Jeder andere Menüpunkt löst die Pipette ab.
    _picking = false;
    // Unsichtbar holt die Taste es nur wieder hervor, wo es war.
    final wasHidden = _hidden.contains(panel);
    if (!_panels.remove(panel) || wasHidden) {
      _closeUnmoved();
      _panels.add(panel);
    }
    if (!_hidden.remove(panel)) _moved.remove(panel);
  });

  /// Nicht verschobene Fenster schließen sich, sobald es woanders weitergeht.
  bool _closesByItself(_Panel panel) =>
      !_moved.contains(panel) && !_hidden.contains(panel);

  void _closeUnmoved() => _panels.removeWhere(_closesByItself);

  void _togglePipette() => setState(() {
    _picking = !_picking;
    if (_picking) _closeUnmoved();
  });

  /// Ein Klick ins Bild schließt die Zoomstufen oder alle Fenster, die nicht
  /// verschoben wurden.
  /// Liefert, ob es welche gab.
  bool _dismissPanels() {
    if (_zoomLevels.isOpen) {
      _zoomLevels.close();
      return true;
    }
    if (!_panels.any(_closesByItself)) return false;
    setState(_closeUnmoved);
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
      const SingleActivator(LogicalKeyboardKey.digit0, control: true):
          _view.reset,
      const SingleActivator(LogicalKeyboardKey.numpad0, control: true):
          _view.reset,
      for (final MapEntry(key: tool, value: (key, _)) in _toolKeys.entries)
        SingleActivator(key, includeRepeats: false): () => _selectTool(tool),
      const SingleActivator(
        LogicalKeyboardKey.keyI,
        includeRepeats: false,
      ): () {
        if (!_picking) _togglePipette();
      },
      const SingleActivator(
        LogicalKeyboardKey.keyC,
        includeRepeats: false,
      ): () =>
          _toggle(_Panel.color),
      const SingleActivator(
        LogicalKeyboardKey.keyS,
        includeRepeats: false,
      ): () =>
          _toggle(_Panel.size),
      const SingleActivator(
        LogicalKeyboardKey.keyH,
        includeRepeats: false,
      ): () =>
          _toggle(_Panel.hardness),
    },
    child: Focus(
      autofocus: true,
      child: Scaffold(
        key: _scaffold,
        drawer: MenuDrawer(
          onOpen: _busy ? null : _open,
          onSave: _busy ? null : _save,
        ),
        // Ein Strich vom linken Rand aus soll zeichnen, nicht das Menü öffnen.
        drawerEnableOpenDragGesture: false,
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
                  menuKey: _tourKeys[TourTarget.menu],
                  onMenu: _openMenu,
                  onSettings: _openSettings,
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
    final area = box.biggest;
    _view.layout(
      area,
      MediaQuery.devicePixelRatioOf(context),
      margin: _imageMargin(area),
    );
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
                    shift: _previewShift(area),
                  ),
                ),
              ),
            ),
          ),
        ),
        if (_isToolbarVisible || _isTouring) _placeToolbar(area),
        Positioned(left: 10, bottom: 8, child: _history()),
        _placeZoom(area.width),
        Positioned(
          right: 10,
          bottom: 8,
          child: _dimBar(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              children: [
                _quiet(
                  visibilityIcon(_isToolbarVisible),
                  _isToolbarVisible
                      ? 'Werkzeugleiste ausblenden'
                      : 'Werkzeugleiste einblenden',
                  () => _showToolbar(!_isToolbarVisible),
                ),
                _quiet(
                  toolbarIcon,
                  'Werkzeugleiste im Uhrzeigersinn versetzen',
                  _isToolbarVisible ? () => _placeAt(_side.next) : null,
                ),
              ],
            ),
          ),
        ),
        for (final panel in _panels) _buildPanel(panel, area),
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

  Widget _buildPanel(_Panel panel, Size area) => FloatingPanel(
    key: ValueKey(panel),
    anchor: (area, size) => _besideButton(area, size, switch (panel) {
      _Panel.tools => 0,
      _Panel.size => 1,
      _Panel.hardness => 2,
      _Panel.color => 4,
    }),
    onMoved: () => _moved.add(panel),
    onTouched: () => _raise(panel),
    isVisible: !_hidden.contains(panel),
    child: switch (panel) {
      _Panel.tools => _toolChoice(),
      _Panel.size => _sizeSlider(_sliderHeight(area)),
      _Panel.hardness => _hardnessSlider(_sliderHeight(area)),
      _Panel.color => ColorPicker(
        color: _color,
        // Auf Handys schmal genug für den Platz neben einer seitlichen Leiste.
        width: math.min(350, area.width - 84),
        shadeHeight: (_panelSpace(area) - 68).clamp(80, 180),
        onChanged: (color) => setState(() => _color = color),
      ),
    },
  );

  static const _buttonCount = 5;
  static const _buttonSize = 48.0;
  static const _buttonGap = 6.0;
  static const _barPadding = 5.0;
  static const _barLength =
      _buttonCount * (_buttonSize + _buttonGap) - _buttonGap + 2 * _barPadding;
  static const _barThickness = _buttonSize + 2 * _barPadding;

  /// Höhe der Reihe ganz unten mit Rückgängig, Zoom und dem Platz der Leiste.
  static const _bottomRow = 66.0;

  /// Platz, den die Werkzeugleiste oben oder unten samt Rand braucht.
  static const _marginAbove = 10 + _barThickness + 10;
  static const _marginBelow = _bottomRow + _barThickness + 10;

  /// Auf niedrigen Displays rückt die Leiste am Seitenrand hoch, sonst läge sie
  /// auf der Reihe unten.
  static double _lift(double height) => height < 390 ? _bottomRow : 0;

  /// Mittig zwischen den Knöpfen links und rechts, der Regler nimmt den Platz,
  /// der bleibt.
  Widget _placeZoom(double width) {
    // Platz der Knöpfe samt Abstand und Breite der Leiste ohne den Regler.
    const side = 102.0, rest = 118.0;
    return Positioned(
      left: 0,
      right: 0,
      bottom: 8,
      child: Align(
        heightFactor: 1,
        child: KeyedSubtree(
          key: _tourKeys[TourTarget.zoom],
          child: _zoomBar((width - 2 * side - rest).clamp(0, 116)),
        ),
      ),
    );
  }

  Widget _placeToolbar(Size area) {
    final bar = Align(
      alignment: switch (_side) {
        ToolbarSide.topLeft || ToolbarSide.topRight => Alignment.topCenter,
        ToolbarSide.bottomLeft ||
        ToolbarSide.bottomRight => Alignment.bottomCenter,
        _ => Alignment.center,
      },
      heightFactor: _side.isHorizontal ? 1 : null,
      child: KeyedSubtree(
        key: _tourKeys[TourTarget.tools],
        child: FittedBox(fit: BoxFit.scaleDown, child: _toolButtons()),
      ),
    );
    if (_side.isHorizontal) {
      final isTop = _side == ToolbarSide.top;
      return Positioned(
        left: 10,
        right: 10,
        top: isTop ? 10 : null,
        bottom: isTop ? null : _bottomRow,
        child: bar,
      );
    }
    final (top, bottom) = _barMargin(area);
    return Positioned(
      left: _side.isLeft ? 10 : null,
      right: _side.isRight ? 10 : null,
      top: top,
      bottom: bottom,
      child: bar,
    );
  }

  /// Was über und unter einer senkrechten Leiste mindestens frei bleibt.
  (double, double) _barMargin(Size area) =>
      _side.isTopCorner || _side.isBottomCorner
      ? (10, _bottomRow)
      : (0, _lift(area.height));

  /// Rand um das eingepasste Bild, dort ist Platz für die Bedienung.
  EdgeInsets _imageMargin(Size area) {
    final isNarrow = area.width < 600;
    return switch (_side) {
      ToolbarSide.top => EdgeInsets.fromLTRB(
        isNarrow ? 12 : 24,
        _marginAbove,
        isNarrow ? 12 : 24,
        _bottomRow,
      ),
      ToolbarSide.bottom => EdgeInsets.fromLTRB(
        isNarrow ? 12 : 24,
        12,
        isNarrow ? 12 : 24,
        _marginBelow,
      ),
      _ => EdgeInsets.symmetric(horizontal: isNarrow ? 12 : 72, vertical: 52),
    };
  }

  /// Höhe, die für Fenster bleibt, wenn die Leiste oben sitzt. Dort ist es am
  /// engsten; so sind die Fenster bei jeder Ausrichtung gleich groß.
  static double _panelSpace(Size area) =>
      area.height - _marginAbove - _bottomRow;

  static double _sliderHeight(Size area) =>
      (_panelSpace(area) - 90).clamp(80, 150);

  /// Rückt die Vorschau aus der Mitte, wo dort das Fenster mit dem Regler läge.
  Offset _previewShift(Size area) {
    final isNarrow = area.width < 600;
    if (!_side.isHorizontal) {
      if (!isNarrow) return Offset.zero;
      return Offset(_side.isRight ? -86 : 86, 0);
    }
    if (!isNarrow) return const Offset(225, 0);
    final panel = _sliderHeight(area) + 76;
    final middle = _side == ToolbarSide.top
        ? (_marginAbove + panel + area.height - _bottomRow) / 2
        : (area.height - _marginBelow - panel) / 2;
    return Offset(0, middle - area.height / 2);
  }

  /// Neben dem Knopf mit der Nummer [index], zur Bildmitte hin. Reicht der
  /// Platz nicht für alle Knöpfe, sind sie verkleinert.
  Offset _besideButton(Size area, Size panel, int index) {
    final (top, bottom) = _barMargin(area);
    final length = math.min(
      _barLength,
      _side.isHorizontal ? area.width - 20 : area.height - top - bottom,
    );
    final along =
        (index - (_buttonCount - 1) / 2) *
        (_buttonSize + _buttonGap) *
        (length / _barLength);
    if (_side.isHorizontal) {
      final x = (area.width - panel.width) / 2 + along;
      return Offset(
        x.clamp(10, math.max(10, area.width - 10 - panel.width)),
        _side == ToolbarSide.top
            ? _marginAbove
            : area.height - _marginBelow - panel.height,
      );
    }
    final middle = _side.isTopCorner
        ? top + length / 2
        : _side.isBottomCorner
        ? area.height - bottom - length / 2
        : (area.height - bottom) / 2;
    // Die Reihe unten bleibt frei.
    final y = (middle + along - panel.height / 2).clamp(
      10.0,
      math.max(10.0, area.height - _bottomRow - panel.height),
    );
    return Offset(
      _side.isLeft ? 78 : area.width - 78 - panel.width,
      y.toDouble(),
    );
  }

  Widget _bar({required Widget child, EdgeInsets? padding}) => Material(
    color: Palette.panel,
    shape: const StadiumBorder(side: BorderSide(color: Palette.line)),
    child: Padding(padding: padding ?? EdgeInsets.zero, child: child),
  );

  Widget _sizeSlider(double height) => _panelSlider(
    height,
    key: const ValueKey('size'),
    value: _levels[_tool]!,
    label: '${_size.round()} px',
    enlarged: false,
    onChanged: (value) => setState(() => _levels[_tool] = value),
  );

  /// Beim Marker ohne Wirkung und deshalb ausgegraut.
  Widget _hardnessSlider(double height) => _panelSlider(
    height,
    key: const ValueKey('hardness'),
    value: _hardness,
    label: '${(_hardness * 100).round()} %',
    enlarged: true,
    onChanged: _hasHardness
        ? (value) => setState(() => _hardness = value)
        : null,
  );

  /// Inhalt der Fenster für Größe und Härte. Ohne [onChanged] ist der Regler
  /// ausgegraut, am Anfasser lässt sich das Fenster trotzdem verschieben.
  Widget _panelSlider(
    double height, {
    required Key key,
    required double value,
    required String label,
    required bool enlarged,
    required ValueChanged<double>? onChanged,
  }) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const PanelGrip(),
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 24, 16, 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 18,
          children: [
            SizedBox(
              width: 32,
              height: height,
              child: RotatedBox(
                quarterTurns: 3,
                child: SliderTheme(
                  data: sliderTheme,
                  child: Slider(
                    key: key,
                    padding: EdgeInsets.zero,
                    value: value,
                    semanticFormatterCallback: (_) => label,
                    onChangeStart: (_) => _startAdjusting(enlarged: enlarged),
                    onChanged: onChanged,
                    onChangeEnd: (_) => setState(() => _adjusting = false),
                  ),
                ),
              ),
            ),
            SizedBox(
              // Fest, damit das Fenster beim Regeln nicht zuckt.
              width: 54,
              child: Text(
                label,
                textAlign: TextAlign.center,
                softWrap: false,
                style: textStyle(
                  13,
                  weight: 700,
                  color: onChanged == null ? Colors.white30 : Palette.muted,
                ),
              ),
            ),
          ],
        ),
      ),
    ],
  );

  Widget _toolButtons() => _bar(
    padding: const EdgeInsets.all(_barPadding),
    child: Flex(
      direction: _side.isHorizontal ? Axis.horizontal : Axis.vertical,
      mainAxisSize: MainAxisSize.min,
      spacing: _buttonGap,
      children: [
        _menuButton(
          key: const ValueKey('tool-button'),
          tooltip: 'Werkzeug',
          isActive: _panels.contains(_Panel.tools),
          onPressed: () => _toggle(_Panel.tools),
          icon: Icon(toolIcons[_tool], size: 26),
        ),
        _menuButton(
          key: const ValueKey('size-button'),
          tooltip: withKey('Größe', 'S'),
          isActive: _panels.contains(_Panel.size),
          onPressed: () => _toggle(_Panel.size),
          icon: const Icon(sizeIcon, size: 26),
        ),
        _menuButton(
          key: const ValueKey('hardness-button'),
          tooltip: withKey('Härte', 'H'),
          isActive: _panels.contains(_Panel.hardness),
          onPressed: () => _toggle(_Panel.hardness),
          icon: Icon(
            hardnessIcon,
            size: 26,
            color: _hasHardness ? null : Colors.white30,
          ),
        ),
        _menuButton(
          key: const ValueKey('pipette-button'),
          tooltip: withKey('Pipette', 'I'),
          isActive: _picking,
          onPressed: _togglePipette,
          icon: const Icon(Icons.colorize_rounded, size: 26),
        ),
        _menuButton(
          key: const ValueKey('color-button'),
          tooltip: withKey('Farbe', 'C'),
          isActive: _panels.contains(_Panel.color),
          onPressed: () => _toggle(_Panel.color),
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
      ],
    ),
  );

  Widget _menuButton({
    required Key key,
    required String tooltip,
    required bool isActive,
    required VoidCallback onPressed,
    required Widget icon,
  }) => IconButton(
    key: key,
    onPressed: onPressed,
    tooltip: tooltip,
    style: IconButton.styleFrom(
      fixedSize: const Size.square(_buttonSize),
      foregroundColor: Palette.text,
      backgroundColor: isActive ? Palette.surface : null,
    ),
    icon: icon,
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
            tooltip: withKey(tool.label, _toolKeys[tool]!.$2),
            isSelected: tool == _tool,
            style: IconButton.styleFrom(
              fixedSize: const Size.square(48),
              foregroundColor: tool == _tool ? Palette.accent : Colors.white70,
            ),
            icon: Icon(toolIcons[tool], size: 26),
          ),
      ],
    ),
  );

  Widget _history() => ListenableBuilder(
    listenable: _sketch,
    builder: (context, _) => _dimBar(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Row(
        children: [
          _quiet(
            Icons.undo_rounded,
            withKey('Rückgängig', 'Strg+Z'),
            _sketch.canUndo ? _sketch.undo : null,
          ),
          _quiet(
            Icons.redo_rounded,
            withKey('Wiederholen', 'Strg+Y'),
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
        constraints: const BoxConstraints.tightFor(width: 36, height: 40),
        padding: EdgeInsets.zero,
        style: IconButton.styleFrom(
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        icon: Icon(icon, size: 20),
      );

  Widget _zoomBar(double sliderWidth) => ListenableBuilder(
    listenable: _view,
    builder: (context, _) => _dimBar(
      padding: const EdgeInsets.only(left: 14, right: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _zoomMenu(),
          const SizedBox(width: 4),
          _quietSlider(
            key: const ValueKey('zoom'),
            width: sliderWidth,
            value: _view.level,
            onChanged: (value) => _view.level = value,
          ),
          const SizedBox(width: 10),
          _quiet(
            Icons.filter_center_focus_rounded,
            withKey('Arbeitsfläche zurücksetzen', 'Strg+0'),
            _view.reset,
          ),
        ],
      ),
    ),
  );

  /// Die Prozentzahl, ein Klick darauf bietet feste Stufen an.
  Widget _zoomMenu() => MenuAnchor(
    controller: _zoomLevels,
    consumeOutsideTap: true,
    alignmentOffset: const Offset(0, 6),
    style: MenuStyle(
      backgroundColor: const WidgetStatePropertyAll(Palette.panel),
      padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(vertical: 6)),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: Palette.line),
        ),
      ),
    ),
    menuChildren: [
      for (final percent in const [400, 300, 200, 100, 75, 50, 25, 10])
        MenuItemButton(
          onPressed: () => _view.zoomTo(percent / 100),
          style: MenuItemButton.styleFrom(
            minimumSize: const Size(84, 36),
            padding: const EdgeInsets.symmetric(horizontal: 18),
          ),
          child: Text(
            '$percent %',
            style: textStyle(
              14,
              weight: 700,
              color: (_view.zoom * 100).round() == percent
                  ? Palette.accent
                  : Palette.text,
            ),
          ),
        ),
    ],
    builder: (context, menu, _) => Tooltip(
      message: 'Zoom wählen',
      child: TextButton(
        key: const ValueKey('zoom-menu'),
        onPressed: () => menu.isOpen ? menu.close() : menu.open(),
        style: TextButton.styleFrom(
          fixedSize: const Size(48, 32),
          minimumSize: Size.zero,
          padding: EdgeInsets.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        child: Text(
          '${(_view.zoom * 100).round()} %',
          softWrap: false,
          style: textStyle(13, weight: 700, color: Palette.muted),
        ),
      ),
    ),
  );

  Widget _quietSlider({
    required Key key,
    required double width,
    required double value,
    required ValueChanged<double> onChanged,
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

  /// Abstand von der Mitte.
  final Offset shift;
  const _SizePreview(
    this.diameter, {
    required this.isMarker,
    required this.softness,
    required this.shift,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(shift);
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
      old.shift != shift ||
      old.softness != softness;
}
