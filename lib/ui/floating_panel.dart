import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Kleines Fenster über der Zeichenfläche, das nichts sperrt und sich an jeder
/// freien Stelle anfassen und verschieben lässt. Gehört in einen [Stack].
class FloatingPanel extends StatefulWidget {
  /// Platz beim Öffnen, aus der Größe der Fläche und des Fensters.
  final Offset Function(Size area, Size panel) anchor;
  final VoidCallback? onMoved;

  /// Meldet jedes Anfassen, damit es über andere Fenster rücken kann.
  final VoidCallback? onTouched;
  final Widget child;
  const FloatingPanel({
    super.key,
    required this.anchor,
    this.onMoved,
    this.onTouched,
    required this.child,
  });

  @override
  State<FloatingPanel> createState() => _FloatingPanelState();
}

class _FloatingPanelState extends State<FloatingPanel> {
  final _panel = GlobalKey();

  /// Ecke oben links nach dem Verschieben.
  Offset? _position;

  /// Stelle im Fenster, an der es angefasst wurde.
  Offset _grip = Offset.zero;

  RenderBox get _area => context.findRenderObject()! as RenderBox;

  void _start(DragStartDetails details) {
    final panel = _panel.currentContext!.findRenderObject()! as RenderBox;
    _grip = panel.globalToLocal(details.globalPosition);
    widget.onMoved?.call();
  }

  @override
  Widget build(BuildContext context) => Positioned.fill(
    child: CustomSingleChildLayout(
      delegate: _PanelLayout(widget.anchor, _position),
      child: Listener(
        onPointerDown: (_) => widget.onTouched?.call(),
        child: GestureDetector(
          key: _panel,
          dragStartBehavior: DragStartBehavior.down,
          onPanStart: _start,
          onPanUpdate: (details) => setState(
            () =>
                _position = _area.globalToLocal(details.globalPosition) - _grip,
          ),
          child: Material(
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

/// Zeigt, dass sich das Fenster verschieben lässt.
class PanelGrip extends StatelessWidget {
  const PanelGrip({super.key});

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: SystemMouseCursors.move,
    child: Padding(
      padding: const EdgeInsets.all(8),
      child: Container(
        width: 4,
        height: 28,
        decoration: BoxDecoration(
          color: Colors.white24,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    ),
  );
}
