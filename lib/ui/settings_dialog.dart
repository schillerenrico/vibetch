import 'package:material_ui/material_ui.dart';

import '../services/settings.dart';
import 'theme.dart';

/// Einstellungen im Aufbau von Vibify. Jede Änderung gilt sofort.
Future<void> showSettingsDialog(
  BuildContext context, {
  required ToolbarSide toolbarSide,
  required ValueChanged<ToolbarSide> onToolbarSide,
  required bool toolbarVisible,
  required ValueChanged<bool> onToolbarVisible,
}) => showDialog(
  context: context,
  builder: (_) => _SettingsDialog(
    toolbarSide,
    onToolbarSide,
    toolbarVisible,
    onToolbarVisible,
  ),
);

class _SettingsDialog extends StatefulWidget {
  final ToolbarSide toolbarSide;
  final ValueChanged<ToolbarSide> onToolbarSide;
  final bool toolbarVisible;
  final ValueChanged<bool> onToolbarVisible;
  const _SettingsDialog(
    this.toolbarSide,
    this.onToolbarSide,
    this.toolbarVisible,
    this.onToolbarVisible,
  );

  @override
  State<_SettingsDialog> createState() => _SettingsDialogState();
}

class _SettingsDialogState extends State<_SettingsDialog> {
  late ToolbarSide _side = widget.toolbarSide;
  late bool _isVisible = widget.toolbarVisible;

  void _changeSide(ToolbarSide side) {
    setState(() => _side = side);
    widget.onToolbarSide(side);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: Palette.panel,
    insetPadding: const EdgeInsets.all(16),
    title: _title(),
    content: SizedBox(
      width: 560,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 12),
            Text('Werkzeugleiste', style: textStyle(16, weight: 700)),
            const SizedBox(height: 10),
            _row('Sichtbar', _visibleSwitch()),
            const SizedBox(height: 8),
            _row('Ausrichtung', _sideChoice()),
            _hint(),
          ],
        ),
      ),
    ),
  );

  Widget _title() => Row(
    children: [
      Expanded(child: Text('Einstellungen', style: textStyle(26, weight: 800))),
      // Das X selbst schließt rechts mit den Bedienelementen ab.
      Transform.translate(
        offset: const Offset(11, 0),
        child: IconButton(
          tooltip: 'Schließen',
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.close, size: 24),
          color: Colors.white70,
          style: IconButton.styleFrom(
            fixedSize: const Size.square(40),
            padding: EdgeInsets.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ),
      ),
    ],
  );

  /// Eine Einstellung: Text ganz links, Bedienelement ganz rechts.
  Widget _row(String label, Widget control) => MergeSemantics(
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 40),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: textStyle(14, color: Colors.white70)),
          ),
          const SizedBox(width: 16),
          control,
        ],
      ),
    ),
  );

  /// Bricht um, bevor er unter die Auswahl reicht. Hochkant am Handy bliebe
  /// dafür zu wenig Platz, dort nimmt er die ganze Breite.
  Widget _hint() {
    final isNarrow = MediaQuery.sizeOf(context).width < 600;
    return Padding(
      padding: EdgeInsets.only(top: isNarrow ? 14 : 8),
      child: FractionallySizedBox(
        alignment: Alignment.centerLeft,
        widthFactor: isNarrow ? 1 : 0.6,
        child: Text.rich(
          TextSpan(
            text: 'Beides kann auch über die Symbole ',
            children: [
              _symbol(visibilityIcon(_isVisible)),
              const TextSpan(text: ' und '),
              _symbol(toolbarIcon),
              const TextSpan(text: ' unten rechts gesteuert werden.'),
            ],
          ),
          style: textStyle(13, color: Palette.muted),
        ),
      ),
    );
  }

  static WidgetSpan _symbol(IconData icon) => WidgetSpan(
    alignment: PlaceholderAlignment.middle,
    child: Icon(icon, size: 18, color: Palette.muted),
  );

  /// Schalter wie in Vibify.
  Widget _visibleSwitch() => SizedBox(
    height: 32,
    child: FittedBox(
      child: Switch(
        key: const ValueKey('toolbar-visible'),
        value: _isVisible,
        onChanged: (value) {
          setState(() => _isVisible = value);
          widget.onToolbarVisible(value);
        },
        padding: EdgeInsets.zero,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        thumbColor: const WidgetStatePropertyAll(Colors.white),
        // Ein Icon hält den Punkt auch ausgeschaltet groß.
        thumbIcon: const WidgetStatePropertyAll(Icon(null)),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
        activeTrackColor: Palette.accent,
        inactiveTrackColor: const Color(0xFF4B535D),
      ),
    ),
  );

  Widget _sideChoice() => PopupMenuButton<ToolbarSide>(
    key: const ValueKey('toolbar-side'),
    tooltip: '',
    color: Palette.surface,
    position: PopupMenuPosition.under,
    constraints: const BoxConstraints(minWidth: 180),
    initialValue: _side,
    onSelected: _changeSide,
    itemBuilder: (_) => [
      for (final side in ToolbarSide.values)
        PopupMenuItem(
          value: side,
          height: 40,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  side.label,
                  style: textStyle(
                    14,
                    color: side == _side ? Palette.accent : Palette.text,
                  ),
                ),
              ),
              if (side == _side)
                const Icon(Icons.check, size: 18, color: Palette.accent),
            ],
          ),
        ),
    ],
    child: Container(
      width: 140,
      height: 40,
      padding: const EdgeInsets.only(left: 14, right: 8),
      decoration: BoxDecoration(
        color: Palette.surface,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        children: [
          Expanded(child: Text(_side.label, style: textStyle(14))),
          const Icon(Icons.expand_more, size: 20, color: Colors.white70),
        ],
      ),
    ),
  );
}
