import 'dart:async';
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
import '../services/recent_images.dart';
import '../services/settings.dart';
import '../services/workspace.dart';
import 'color_picker.dart';
import 'crop_overlay.dart';
import 'floating_panel.dart';
import 'header.dart';
import 'menu_drawer.dart';
import 'recent_dialog.dart';
import 'save_dialog.dart';
import 'settings_dialog.dart';
import 'sketch_canvas.dart';
import 'theme.dart';
import 'toast.dart';
import 'tour.dart';
import 'tour_arrow.dart';

/// Der einzige Bildschirm: Kopf, Zeichenfläche und Bedienung am Rand.
class SketchScreen extends StatefulWidget {
  final String version;
  final ImageFiles files;

  /// Ohne merkt sich die App keine geöffneten Bilder.
  final RecentImages? recent;
  final String? initialPath;

  /// Beginnt mit der Einführung.
  final bool showIntro;

  /// Rand der Werkzeugleiste beim Start.
  final ToolbarSide toolbarSide;
  final bool toolbarVisible;

  /// Stand vom letzten Mal.
  final Workspace workspace;
  const SketchScreen({
    super.key,
    required this.version,
    required this.files,
    this.recent,
    this.initialPath,
    this.showIntro = false,
    this.toolbarSide = ToolbarSide.right,
    this.toolbarVisible = true,
    this.workspace = const Workspace(),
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
  late final _recent = widget.recent ?? RecentImages(null);
  final _sketch = Sketch.blank();
  final _view = ViewTransform();
  late final AppLifecycleListener _lifecycle;

  late ToolbarSide _side = widget.toolbarSide;
  late bool _isToolbarVisible = widget.toolbarVisible;

  /// Die Einführung zeigt auf die Leiste, auch wenn sie sonst ausgeblendet ist.
  late bool _isTouring = widget.showIntro;

  /// Knöpfe, die in der Leiste fehlen.
  late final _hiddenItems = {...widget.workspace.hiddenItems};
  late Tool _tool = widget.workspace.tool;
  late HSVColor _color = widget.workspace.color;

  /// Stellung des Größenreglers je Werkzeug.
  late final _levels = {...widget.workspace.levels};

  /// Wird gerade Größe oder Härte geregelt? Dann ist die Vorschau zu sehen.
  bool _adjusting = false;

  /// Sie zeigt die Härte vergrößert statt der echten Größe.
  bool _enlarged = false;

  /// Mitte der Vorschau und Platz, den sie dort hat.
  (Offset, double) _previewSpot = (Offset.zero, _hardnessPreview);

  /// Härte der Kante beider Pinsel: 1 ist hart, 0 ganz weich. Der Marker hat
  /// eine feste.
  late double _hardness = widget.workspace.hardness;

  /// Ist die Pipette an? Sie ist kein Werkzeug, [_tool] bleibt gewählt.
  bool _picking = false;

  bool get _isCropping => _view.crop != null;

  /// Offene Fenster, das oberste zuletzt.
  late final _panels = [for (final p in widget.workspace.panels) p.kind];

  /// Verschobene Fenster bleiben als Palette offen, bis man sie schließt. Dazu
  /// die Ecke oben links.
  late final _moved = {
    for (final p in widget.workspace.panels) p.kind: ?p.position,
  };

  /// Offene Fenster, die mit der Werkzeugleiste unsichtbar geworden sind.
  late final _hidden = {
    for (final p in widget.workspace.panels)
      if (p.isHidden) p.kind,
  };

  final _area = GlobalKey();
  final _panelKeys = {for (final kind in PanelKind.values) kind: GlobalKey()};

  /// Schreibt den Stand kurz nach der letzten Änderung weg.
  Timer? _saving;
  late String _saved = widget.workspace.encode();

  final _zoomLevels = MenuController();

  /// Datei, in die zuletzt gespeichert wurde.
  String? _target;

  /// Läuft gerade ein Dateidialog?
  bool _busy = false;

  /// Wird gerade eine Datei über das Fenster gezogen?
  bool _dropping = false;

  /// Steht die Frage nach ungespeicherten Strichen schon da?
  bool _asking = false;

  /// Knöpfe in der Leiste. Die Einführung zeigt alle.
  List<ToolbarItem> get _items => [
    for (final item in ToolbarItem.values)
      if (_isTouring || !_hiddenItems.contains(item)) item,
  ];

  /// Ist die Werkzeugleiste zu sehen?
  bool get _hasToolbar =>
      (_isToolbarVisible || _isTouring) && _items.isNotEmpty;

  /// Der Regler reicht bis zu 15 % der längeren Bildseite, unten feiner.
  double get _size {
    final level = _levels[_tool]!;
    final largest = math.max(20, _sketch.size.longestSide * 0.15);
    return 1 + (largest - 1) * level * level;
  }

  @override
  void initState() {
    super.initState();
    _shownSize = _sketch.size;
    _view.show(_shownSize);
    _sketch.addListener(_followSize);
    if (widget.showIntro) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        await showTour(context, _tourKeys, _side);
        if (mounted) setState(() => _isTouring = false);
      });
    }
    _lifecycle = AppLifecycleListener(
      onExitRequested: _exitRequested,
      onInactive: _store,
    );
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

  /// Fast alles hier gehört zum gemerkten Stand.
  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    _saving?.cancel();
    _saving = Timer(const Duration(milliseconds: 400), _store);
  }

  Future<void> _store() async {
    _saving?.cancel();
    final data = Workspace(
      tool: _tool,
      levels: _levels,
      hardness: _hardness,
      color: _color,
      panels: [
        for (final kind in _panels)
          OpenPanel(
            kind,
            position: _moved[kind],
            isHidden: _hidden.contains(kind),
          ),
      ],
      hiddenItems: _hiddenItems,
    ).encode();
    if (data == _saved) return;
    _saved = data;
    await saveWorkspace(data);
  }

  /// Rückgängig und Wiederholen von Zuschnitten ändern die Bildgröße.
  late Size _shownSize;
  void _followSize() {
    final size = _sketch.size;
    if (size == _shownSize) return;
    setState(() => _shownSize = size);
    _view.show(size);
  }

  @override
  void dispose() {
    _saving?.cancel();
    widget.files.onHandedOver(null);
    _lifecycle.dispose();
    _sketch.dispose();
    _view.dispose();
    super.dispose();
  }

  Future<ui.AppExitResponse> _exitRequested() async {
    await _store();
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
    if (_cancelCrop()) return;
    _guard(SystemNavigator.pop);
  }

  /// Führt [next] aus, bei ungespeicherten Strichen erst nach Rückfrage.
  Future<void> _guard(Future<void> Function() next) async {
    if (_asking) return;
    _cancelCrop();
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
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(Toast(message, isError: isError));
  }

  void _show(OpenedImage? opened) {
    if (opened == null) return;
    if (!mounted) return opened.image.dispose();
    _recent.add(opened);
    setState(() {
      _target = null;
      _sketch.load(opened.image, opened.path);
      _view.show(_sketch.size);
    });
  }

  void _openMenu() => _scaffold.currentState!.openDrawer();

  void _closeMenu() => _scaffold.currentState?.closeDrawer();

  void _open() {
    _closeMenu();
    _guard(() => _run(() async => _show(await widget.files.open())));
  }

  Future<void> _openRecent() async {
    _closeMenu();
    final item = await showRecentDialog(context, _recent);
    if (item == null || !mounted) return;
    await _guard(
      () => _run(() async {
        if (!await _recent.exists(item)) {
          await _recent.remove(item);
          throw UserMessageException('${item.name} gibt es dort nicht mehr');
        }
        _show(await widget.files.load(XFile(item.path)));
      }),
    );
  }

  void _drop(DropDoneDetails details) {
    final file = details.files.where(ImageFiles.isImage).firstOrNull;
    if (file == null) {
      _toast('Das ist kein Bild', isError: true);
      return;
    }
    _guard(() => _run(() async => _show(await widget.files.load(file))));
  }

  void _saveAs() => _save(asNew: true);

  /// Liefert, ob gespeichert wurde. Nach dem ersten Mal geht es ohne Frage in
  /// dieselbe Datei, außer mit [asNew]. Beim Zuschneiden steht noch nicht fest,
  /// was ins Bild kommt.
  Future<bool> _save({bool asNew = false}) async {
    _closeMenu();
    if (_isCropping) return false;
    var saved = false;
    await _run(() async {
      final state = _sketch.state;
      final image = await _sketch.render();
      try {
        final result = await widget.files.save(
          image,
          source: _sketch.path,
          target: asNew ? null : _target,
        );
        if (result == null || !mounted) return;
        _target = result.path;
        _sketch.markSaved(state);
        saved = true;
        _toast(result.message);
      } finally {
        image.dispose();
      }
    });
    return saved;
  }

  void _selectTool(Tool tool) {
    _cancelCrop();
    setState(() {
      _tool = tool;
      _picking = false;
      _adjusting = false;
      if (_closesByItself(PanelKind.tools)) _panels.remove(PanelKind.tools);
    });
  }

  void _startAdjusting({required bool enlarged}) {
    final spot = _findPreviewSpot();
    setState(() {
      _adjusting = true;
      _enlarged = enlarged;
      _previewSpot = spot;
    });
  }

  void _startCrop() {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    _sketch.cancel();
    setState(() {
      _picking = false;
      _adjusting = false;
      _closeUnmoved();
      _view.startCrop();
    });
  }

  /// Liefert, ob gerade zugeschnitten wurde.
  bool _cancelCrop() {
    if (!_isCropping) return false;
    setState(_view.cancelCrop);
    return true;
  }

  void _applyCrop() {
    final part = _view.cropped;
    final hasChanged = _sketch.crop(
      center: part.center,
      extent: part.size,
      rotation: part.rotation,
    );
    if (!hasChanged) {
      _cancelCrop();
      return;
    }
    // Auch bei gleicher Größe, etwa auf den Kopf gestellt, wieder ganz zeigen.
    setState(() => _view.show(_sketch.size));
  }

  void _toggleCrop() {
    if (!_cancelCrop()) _startCrop();
  }

  void _undo() {
    if (!_cancelCrop()) _sketch.undo();
  }

  void _redo() {
    if (!_isCropping) _sketch.redo();
  }

  /// Schaltet einen Knopf der Leiste ein oder aus. Sein offenes Fenster bleibt
  /// stehen, wo es ist.
  void _showItem(ToolbarItem item, bool isShown) {
    final panel = item.panel;
    final place = isShown || panel == null ? null : _placeOf(panel);
    setState(() {
      if (isShown) {
        _hiddenItems.remove(item);
        return;
      }
      _hiddenItems.add(item);
      if (panel != null && place != null) {
        _moved.putIfAbsent(panel, () => place.topLeft);
      }
    });
  }

  /// Wo ein offenes Fenster in der Zeichenfläche liegt.
  Rect? _placeOf(PanelKind panel) {
    final box = _panelKeys[panel]!.currentContext?.findRenderObject();
    if (box is! RenderBox) return null;
    final area = _area.currentContext!.findRenderObject();
    return box.localToGlobal(Offset.zero, ancestor: area) & box.size;
  }

  void _openSettings() {
    _closeMenu();
    showSettingsDialog(
      context,
      toolbarSide: _side,
      onToolbarSide: _placeAt,
      toolbarVisible: _isToolbarVisible,
      onToolbarVisible: _showToolbar,
      hiddenItems: _hiddenItems,
      onItem: _showItem,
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
            (panel) => _hidden.contains(panel) && !_moved.containsKey(panel),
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

  void _toggle(PanelKind panel) {
    // Beim Zuschneiden sind auch die verschobenen Fenster ausgeblendet. Der
    // Knopf holt seins hervor, statt es zu schließen.
    if (_cancelCrop() && _panels.contains(panel) && !_hidden.contains(panel)) {
      return;
    }
    setState(() {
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
  }

  /// Nicht verschobene Fenster schließen sich, sobald es woanders weitergeht.
  bool _closesByItself(PanelKind panel) =>
      !_moved.containsKey(panel) && !_hidden.contains(panel);

  void _closeUnmoved() => _panels.removeWhere(_closesByItself);

  void _togglePipette() {
    _cancelCrop();
    setState(() {
      _picking = !_picking;
      if (_picking) _closeUnmoved();
    });
  }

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

  void _raise(PanelKind panel) {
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
      canPop: !_sketch.isDirty && !_isCropping,
      onPopInvokedWithResult: _backPressed,
      child: child!,
    ),
    child: _buildScreen(),
  );

  Widget _buildScreen() => CallbackShortcuts(
    bindings: {
      const SingleActivator(LogicalKeyboardKey.keyO, control: true): _open,
      const SingleActivator(LogicalKeyboardKey.keyS, control: true): _save,
      const SingleActivator(
        LogicalKeyboardKey.keyS,
        control: true,
        shift: true,
      ): _saveAs,
      const SingleActivator(LogicalKeyboardKey.keyZ, control: true): _undo,
      const SingleActivator(LogicalKeyboardKey.keyY, control: true): _redo,
      const SingleActivator(
        LogicalKeyboardKey.keyZ,
        control: true,
        shift: true,
      ): _redo,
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
          _toggle(PanelKind.color),
      for (final key in const [
        LogicalKeyboardKey.keyS,
        LogicalKeyboardKey.keyH,
      ])
        SingleActivator(key, includeRepeats: false): () =>
            _toggle(PanelKind.stroke),
      const SingleActivator(LogicalKeyboardKey.keyZ, includeRepeats: false):
          _toggleCrop,
      if (_isCropping) ...{
        const SingleActivator(LogicalKeyboardKey.escape): _cancelCrop,
        const SingleActivator(LogicalKeyboardKey.enter): _applyCrop,
        const SingleActivator(LogicalKeyboardKey.numpadEnter): _applyCrop,
      },
    },
    child: Focus(
      autofocus: true,
      child: Scaffold(
        key: _scaffold,
        drawer: MenuDrawer(
          onOpen: _busy ? null : _open,
          onRecent: _busy ? null : _openRecent,
          onSave: _busy || _isCropping ? null : _save,
          onSaveAs: _busy || _isCropping ? null : _saveAs,
          onSettings: _openSettings,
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
                  onSave: _busy || _isCropping ? null : _save,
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
      cropMargin: _cropMargin(area),
    );
    return Stack(
      key: _area,
      children: [
        Positioned.fill(
          child: SketchCanvas(
            sketch: _sketch,
            view: _view,
            tool: _tool,
            size: _size,
            color: _color.toColor(),
            softness: 1 - _hardness,
            isCropping: _isCropping,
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
                    _enlarged ? _previewSpot.$2 : _size * _view.scale,
                    isMarker: _tool == Tool.marker,
                    softness: 1 - _hardness,
                    center: _previewSpot.$1,
                  ),
                ),
              ),
            ),
          ),
        ),
        if (_isCropping) Positioned.fill(child: CropFrame(view: _view)),
        if (_hasToolbar) _placeToolbar(area),
        if (_isCropping)
          _placeCropButtons()
        else ...[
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
                    visibilityIcon(_hasToolbar),
                    _hasToolbar
                        ? 'Werkzeugleiste ausblenden'
                        : 'Werkzeugleiste einblenden',
                    // Ohne ausgewählte Werkzeuge gibt es nichts einzublenden.
                    _items.isEmpty
                        ? null
                        : () => _showToolbar(!_isToolbarVisible),
                  ),
                  _quiet(
                    toolbarIcon,
                    'Werkzeugleiste im Uhrzeigersinn versetzen',
                    _hasToolbar ? () => _placeAt(_side.next) : null,
                  ),
                ],
              ),
            ),
          ),
        ],
        for (final panel in _panels) _buildPanel(panel, area),
        if (_isCropping) Positioned.fill(child: CropHandles(view: _view)),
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

  Widget _buildPanel(PanelKind panel, Size area) => FloatingPanel(
    key: ValueKey(panel),
    panelKey: _panelKeys[panel]!,
    anchor: (area, size) => _besideButton(
      area,
      size,
      _items.indexWhere((item) => item.panel == panel),
    ),
    position: _moved[panel],
    onMoved: (position) => setState(() => _moved[panel] = position),
    onTouched: () => _raise(panel),
    isVisible: !_hidden.contains(panel) && !_isCropping,
    child: switch (panel) {
      PanelKind.tools => _toolChoice(),
      PanelKind.stroke => _strokeSliders(area),
      PanelKind.color => ColorPicker(
        color: _color,
        // Auf Handys schmal genug für den Platz neben einer seitlichen Leiste.
        width: math.min(350, area.width - 84),
        shadeHeight: (_panelSpace(area) - 68).clamp(80, 180),
        onChanged: (color) => setState(() => _color = color),
      ),
    },
  );

  static const _buttonSize = 48.0;
  static const _buttonGap = 6.0;
  static const _barPadding = 5.0;
  static const _barThickness = _buttonSize + 2 * _barPadding;

  double get _barLength =>
      _items.length * (_buttonSize + _buttonGap) - _buttonGap + 2 * _barPadding;

  /// Höhe der Reihe ganz unten mit Rückgängig, Zoom und dem Platz der Leiste.
  static const _bottomRow = 66.0;

  /// Platz, den die Werkzeugleiste oben oder unten samt Rand braucht.
  static const _marginAbove = 10 + _barThickness + 10;
  static const _marginBelow = _bottomRow + _barThickness + 10;

  /// Auf niedrigen Displays rückt die Leiste am Seitenrand hoch, sonst läge sie
  /// auf der Reihe unten.
  static double _lift(double height) => _isLow(height) ? _bottomRow : 0;

  static bool _isLow(double height) => height < 390;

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
        bottom: isTop ? null : _belowBar(area, isCropping: _isCropping),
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

  /// Beim Zuschneiden ist die Reihe unten leer. Auf niedrigen Displays nimmt
  /// eine waagerechte Leiste dann ihren Platz, damit der Rahmen größer wird.
  double _belowBar(Size area, {required bool isCropping}) =>
      isCropping && _isLow(area.height) ? 10 : _bottomRow;

  /// Die Knöpfe zum Zuschneiden sitzen unten, außer dort ist die Leiste.
  bool get _areCropButtonsAbove => _hasToolbar && _side == ToolbarSide.bottom;

  /// Platz für die Bedienung und die Anfasser um den Rahmen.
  EdgeInsets _cropMargin(Size area) {
    const edge = 24.0, beside = 10 + _barThickness + 18;
    final isAbove = _areCropButtonsAbove;
    return EdgeInsets.fromLTRB(
      _hasToolbar && _side.isLeft ? beside : edge,
      isAbove || (_hasToolbar && _side == ToolbarSide.top) ? beside : edge,
      _hasToolbar && _side.isRight ? beside : edge,
      isAbove ? _belowBar(area, isCropping: true) + _barThickness + 18 : beside,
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

  /// Freier Platz für die Vorschau: die Mitte oder, wo dort das Fenster mit den
  /// Reglern liegt, die größte Fläche daneben.
  (Offset, double) _findPreviewSpot() {
    final area = (_area.currentContext!.findRenderObject()! as RenderBox).size;
    final middle = area.center(Offset.zero);
    final panel = _placeOf(PanelKind.stroke);
    final wanted = Rect.fromCircle(
      center: middle,
      radius: _hardnessPreview / 2 + 8,
    );
    if (panel == null || !panel.overlaps(wanted)) {
      return (middle, _hardnessPreview);
    }
    final free = Rect.fromLTRB(
      _hasToolbar && _side.isLeft ? 68 : 0,
      _hasToolbar && _side == ToolbarSide.top ? _marginAbove - 10 : 0,
      area.width - (_hasToolbar && _side.isRight ? 68 : 0),
      area.height -
          (_hasToolbar && _side == ToolbarSide.bottom
              ? _marginBelow - 10
              : _bottomRow - 10),
    );
    var best = free;
    var room = 0.0;
    for (final part in [
      Rect.fromLTRB(free.left, free.top, panel.left, free.bottom),
      Rect.fromLTRB(panel.right, free.top, free.right, free.bottom),
      Rect.fromLTRB(free.left, free.top, free.right, panel.top),
      Rect.fromLTRB(free.left, panel.bottom, free.right, free.bottom),
    ]) {
      final least = math.min(part.width, part.height);
      if (least > room) (best, room) = (part, least);
    }
    return (best.center, (room - 16).clamp(40, _hardnessPreview));
  }

  /// Neben dem Knopf mit der Nummer [index], zur Bildmitte hin. Reicht der
  /// Platz nicht für alle Knöpfe, sind sie verkleinert. Ohne Knopf, bei -1,
  /// mittig neben der Leiste.
  Offset _besideButton(Size area, Size panel, int index) {
    final (top, bottom) = _barMargin(area);
    final count = _items.length;
    final length = math.min(
      _barLength,
      _side.isHorizontal ? area.width - 20 : area.height - top - bottom,
    );
    final along = index < 0
        ? 0.0
        : (index - (count - 1) / 2) *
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

  /// Inhalt des Fensters für Größe und Härte. Beim Marker ist die Härte ohne
  /// Wirkung und deshalb ausgegraut.
  Widget _strokeSliders(Size area) {
    final space = _panelSpace(area);
    // Auf niedrigen Displays zählt jeder Punkt für die Regler.
    final isTight = space < 200;
    final height = (space - (isTight ? 80 : 98)).clamp(76.0, 150.0);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const PanelGrip(),
        Padding(
          padding: EdgeInsets.fromLTRB(
            4,
            isTight ? 9 : 14,
            14,
            isTight ? 9 : 14,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 10,
            children: [
              _panelSlider(
                height,
                gap: isTight ? 14 : 18,
                key: const ValueKey('size'),
                title: 'Größe',
                value: _levels[_tool]!,
                label: '${_size.round()} px',
                enlarged: false,
                onChanged: (value) => setState(() => _levels[_tool] = value),
              ),
              _panelSlider(
                height,
                gap: isTight ? 14 : 18,
                key: const ValueKey('hardness'),
                title: 'Härte',
                value: _hardness,
                label: '${(_hardness * 100).round()} %',
                enlarged: true,
                onChanged: _tool == Tool.marker
                    ? null
                    : (value) => setState(() => _hardness = value),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Ein Regler mit Überschrift und Wert. Ohne [onChanged] ist er ausgegraut.
  Widget _panelSlider(
    double height, {
    required double gap,
    required Key key,
    required String title,
    required double value,
    required String label,
    required bool enlarged,
    required ValueChanged<double>? onChanged,
  }) {
    Widget text(String text, Color color) => Text(
      text,
      textAlign: TextAlign.center,
      softWrap: false,
      style: textStyle(
        13,
        weight: 700,
        color: onChanged == null ? Colors.white30 : color,
      ),
    );
    return SizedBox(
      // Fest, damit das Fenster beim Regeln nicht zuckt.
      width: 54,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: gap,
        children: [
          text(title, Palette.text),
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
          text(label, Palette.muted),
        ],
      ),
    );
  }

  Widget _toolButtons() => _bar(
    padding: const EdgeInsets.all(_barPadding),
    child: Flex(
      direction: _side.isHorizontal ? Axis.horizontal : Axis.vertical,
      mainAxisSize: MainAxisSize.min,
      spacing: _buttonGap,
      children: [for (final item in _items) _itemButton(item)],
    ),
  );

  Widget _itemButton(ToolbarItem item) {
    final (key, shortcut, onPressed) = switch (item) {
      ToolbarItem.tools => (
        'tool-button',
        null,
        () => _toggle(PanelKind.tools),
      ),
      ToolbarItem.stroke => (
        'stroke-button',
        'S',
        () => _toggle(PanelKind.stroke),
      ),
      ToolbarItem.crop => ('crop-button', 'Z', _toggleCrop),
      ToolbarItem.pipette => ('pipette-button', 'I', _togglePipette),
      ToolbarItem.color => (
        'color-button',
        'C',
        () => _toggle(PanelKind.color),
      ),
    };
    return _menuButton(
      key: ValueKey(key),
      tooltip: shortcut == null ? 'Werkzeug' : withKey(item.label, shortcut),
      isActive: switch (item) {
        ToolbarItem.crop => _isCropping,
        ToolbarItem.pipette => _picking,
        _ => _panels.contains(item.panel) && !_isCropping,
      },
      onPressed: onPressed,
      icon: switch (item) {
        ToolbarItem.tools => Icon(toolIcons[_tool], size: 26),
        ToolbarItem.color => Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: _color.toColor(),
            border: Border.all(color: Colors.white, width: 2),
          ),
        ),
        _ => Icon(itemIcons[item], size: 26),
      },
    );
  }

  Widget _placeCropButtons() => Positioned(
    left: 0,
    right: 0,
    top: _areCropButtonsAbove ? 10 : null,
    bottom: _areCropButtonsAbove ? null : 10,
    child: Align(
      heightFactor: 1,
      child: _bar(
        padding: const EdgeInsets.all(_barPadding),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 14,
          children: [
            _menuButton(
              key: const ValueKey('crop-cancel'),
              tooltip: withKey('Abbrechen', 'Esc'),
              isActive: false,
              onPressed: _cancelCrop,
              icon: const Icon(Icons.close_rounded, size: 28),
            ),
            _menuButton(
              key: const ValueKey('crop-apply'),
              tooltip: withKey('Übernehmen', 'Enter'),
              isActive: false,
              onPressed: _applyCrop,
              icon: const Icon(
                Icons.check_rounded,
                size: 28,
                color: Palette.accent,
              ),
            ),
          ],
        ),
      ),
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
            _sketch.canUndo ? _undo : null,
          ),
          _quiet(
            Icons.redo_rounded,
            withKey('Wiederholen', 'Strg+Y'),
            _sketch.canRedo ? _redo : null,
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

/// Vorschau beim Regeln: ein Tupfer mit Größe und Härte, beim Marker in
/// der Form seiner Spitze.
class _SizePreview extends CustomPainter {
  final double diameter;
  final bool isMarker;
  final double softness;

  final Offset center;
  const _SizePreview(
    this.diameter, {
    required this.isMarker,
    required this.softness,
    required this.center,
  });

  @override
  void paint(Canvas canvas, Size size) {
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
      old.center != center ||
      old.softness != softness;
}
