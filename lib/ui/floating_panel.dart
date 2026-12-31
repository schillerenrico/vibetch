import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Kleines Fenster über der Zeichenfläche, das nichts sperrt und sich nur am
/// [PanelGrip] in seinem Inhalt verschieben lässt. Gehört in einen [Stack].
class FloatingPanel extends StatefulWidget {
  /// Platz beim Öffnen, aus der Größe der Fläche und des Fensters.
  final Offset Function(Size area, Size panel) anchor;

  /// Ecke oben links nach dem Verschieben, sonst null.
  final Offset? position;
  final ValueChanged<Offset> onMoved;

  /// Am sichtbaren Fenster, damit sich seine Lage abfragen lässt.
  final GlobalKey panelKey;

  /// Meldet jedes Anfassen, damit es über andere Fenster rücken kann.
  final VoidCallback? onTouched;

  /// Unsichtbar behält es seinen Platz, bis es wieder erscheint.
  final bool isVisible;
  final Widget child;
  const FloatingPanel({
    super.key,
    required this.anchor,
    this.position,
    required this.onMoved,
    required this.panelKey,
    this.onTouched,
    this.isVisible = true,
    required this.child,
  });

  @override
  State<FloatingPanel> createState() => _FloatingPanelState();
}

class _FloatingPanelState extends State<FloatingPanel> {
  /// Stelle im Fenster, an der es angefasst wurde.
  Offset _grip = Offset.zero;

  RenderBox get _area => context.findRenderObject()! as RenderBox;

  void _start(DragStartDetails details) {
    final panel =
        widget.panelKey.currentContext!.findRenderObject()! as RenderBox;
    _grip = panel.globalToLocal(details.globalPosition);
    _moveTo(details.globalPosition);
  }

  void _moveTo(Offset pointer) =>
      widget.onMoved(_area.globalToLocal(pointer) - _grip);

  @override
  Widget build(BuildContext context) => Positioned.fill(
    child: Visibility(
      visible: widget.isVisible,
      maintainState: true,
      child: CustomSingleChildLayout(
        delegate: _PanelLayout(widget.anchor, widget.position),
        child: Listener(
          onPointerDown: (_) => widget.onTouched?.call(),
          child: Material(
            key: widget.panelKey,
            color: Palette.panel,
            elevation: 8,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: const BorderSide(color: Palette.line),
            ),
            clipBehavior: Clip.antiAlias,
            child: widget.child,
          ),
        ),
      ),
    ),
  );
}

class _PanelLayout extends SingleChildLayoutDelegate {
  final Offset Function(Size area, Size panel) anchor;
  final Offset? position;
  const _PanelLayout(this.anchor, this.position);

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      constraints.loosen();

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final wanted = position ?? anchor(size, childSize);
    return Offset(
      wanted.dx.clamp(0, size.width - childSize.width),
      wanted.dy.clamp(0, size.height - childSize.height),
    );
  }

  @override
  bool shouldRelayout(_PanelLayout old) => true;
}

/// Anfasser am linken Rand, nur hier lässt sich das Fenster verschieben.
class PanelGrip extends StatelessWidget {
  const PanelGrip({super.key});

  @override
  Widget build(BuildContext context) {
    final panel = context.findAncestorStateOfType<_FloatingPanelState>();
    return MouseRegion(
      cursor: SystemMouseCursors.move,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        dragStartBehavior: DragStartBehavior.down,
        onPanStart: panel?._start,
        onPanUpdate: (details) => panel?._moveTo(details.globalPosition),
        child: Padding(
          // Mit dem Finger braucht es mehr Fläche als den Strich.
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          child: Container(
            width: 4,
            height: 28,
            decoration: BoxDecoration(
              color: Colors.white24,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
      ),
    );
  }
}
