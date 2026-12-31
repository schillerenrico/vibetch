import 'package:material_ui/material_ui.dart';

import '../services/settings.dart';
import '../services/workspace.dart';
import 'dialog_title.dart';
import 'theme.dart';

/// Einstellungen im Aufbau von Vibify. Jede Änderung gilt sofort.
Future<void> showSettingsDialog(
  BuildContext context, {
  required ToolbarSide toolbarSide,
  required ValueChanged<ToolbarSide> onToolbarSide,
  required bool toolbarVisible,
  required ValueChanged<bool> onToolbarVisible,
  required Set<ToolbarItem> hiddenItems,
  required void Function(ToolbarItem item, bool isShown) onItem,
}) => showDialog(
  context: context,
  builder: (_) => _SettingsDialog(
    toolbarSide,
    onToolbarSide,
    toolbarVisible,
    onToolbarVisible,
    hiddenItems,
    onItem,
  ),
);

class _SettingsDialog extends StatefulWidget {
  final ToolbarSide toolbarSide;
  final ValueChanged<ToolbarSide> onToolbarSide;
  final bool toolbarVisible;
  final ValueChanged<bool> onToolbarVisible;
  final Set<ToolbarItem> hiddenItems;
  final void Function(ToolbarItem item, bool isShown) onItem;
  const _SettingsDialog(
    this.toolbarSide,
    this.onToolbarSide,
    this.toolbarVisible,
    this.onToolbarVisible,
    this.hiddenItems,
    this.onItem,
  );

  @override
  State<_SettingsDialog> createState() => _SettingsDialogState();
}

class _SettingsDialogState extends State<_SettingsDialog> {
  late ToolbarSide _side = widget.toolbarSide;
  late bool _isVisible = widget.toolbarVisible;
  late final _hiddenItems = {...widget.hiddenItems};

  /// Ohne einen einzigen Knopf gibt es nichts zu zeigen.
  bool get _isEmpty => _hiddenItems.length == ToolbarItem.values.length;

  void _changeSide(ToolbarSide side) {
    setState(() => _side = side);
    widget.onToolbarSide(side);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: Palette.panel,
    insetPadding: const EdgeInsets.all(16),
    title: const DialogTitle('Einstellungen'),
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
            const SizedBox(height: 22),
            Text('Werkzeuge in der Leiste', style: textStyle(16, weight: 700)),
            const SizedBox(height: 10),
            for (final item in ToolbarItem.values)
              _row(item.label, _itemSwitch(item), icon: itemIcons[item]),
          ],
        ),
      ),
    ),
  );

  /// Eine Einstellung: Text ganz links, Bedienelement ganz rechts.
  Widget _row(String label, Widget control, {IconData? icon}) => MergeSemantics(
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 40),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, size: 20, color: Palette.muted),
            const SizedBox(width: 12),
          ],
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
              _symbol(visibilityIcon(_isVisible && !_isEmpty)),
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

  Widget _visibleSwitch() => _switch(
    key: const ValueKey('toolbar-visible'),
    value: _isVisible && !_isEmpty,
    onChanged: _isEmpty
        ? null
        : (value) {
            setState(() => _isVisible = value);
            widget.onToolbarVisible(value);
          },
  );

  Widget _itemSwitch(ToolbarItem item) => _switch(
    key: ValueKey('show-${item.name}'),
    value: !_hiddenItems.contains(item),
    onChanged: (value) {
      setState(
        () => value ? _hiddenItems.remove(item) : _hiddenItems.add(item),
      );
      widget.onItem(item, value);
    },
  );

  /// Schalter wie in Vibify.
  Widget _switch({
    required Key key,
    required bool value,
    required ValueChanged<bool>? onChanged,
  }) => SizedBox(
    height: 32,
    child: FittedBox(
      child: Switch(
        key: key,
        value: value,
        onChanged: onChanged,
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
