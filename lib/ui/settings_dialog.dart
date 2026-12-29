import 'package:material_ui/material_ui.dart';

import '../services/settings.dart';
import 'theme.dart';

/// Einstellungen im Aufbau von Vibify. Jede Änderung gilt sofort.
Future<void> showSettingsDialog(
  BuildContext context, {
  required ToolbarSide toolbarSide,
  required ValueChanged<ToolbarSide> onToolbarSide,
}) => showDialog(
  context: context,
  builder: (_) => _SettingsDialog(toolbarSide, onToolbarSide),
);

class _SettingsDialog extends StatefulWidget {
  final ToolbarSide toolbarSide;
  final ValueChanged<ToolbarSide> onToolbarSide;
  const _SettingsDialog(this.toolbarSide, this.onToolbarSide);

  @override
  State<_SettingsDialog> createState() => _SettingsDialogState();
}

class _SettingsDialogState extends State<_SettingsDialog> {
  late ToolbarSide _side = widget.toolbarSide;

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
            _groupTitle('Ansicht'),
            _row('Ausrichtung der Werkzeugleiste', _sideChoice()),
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

  Widget _groupTitle(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(text, style: textStyle(16, weight: 700, color: Colors.white)),
  );

  /// Eine Einstellung: Text ganz links, Bedienelement ganz rechts.
  Widget _row(String label, Widget control) => MergeSemantics(
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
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
      width: 112,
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
