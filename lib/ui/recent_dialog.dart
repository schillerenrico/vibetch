import 'package:material_ui/material_ui.dart';

import '../services/recent_images.dart';
import 'dialog_title.dart';
import 'theme.dart';

/// Zeigt die zuletzt geöffneten Bilder als Kacheln und liefert das gewählte.
Future<RecentImage?> showRecentDialog(
  BuildContext context,
  RecentImages recent,
) => showDialog<RecentImage>(
  context: context,
  builder: (_) => _RecentDialog(recent),
);

class _RecentDialog extends StatefulWidget {
  final RecentImages recent;
  const _RecentDialog(this.recent);

  @override
  State<_RecentDialog> createState() => _RecentDialogState();
}

class _RecentDialogState extends State<_RecentDialog> {
  late List<RecentImage> _items = widget.recent.items;

  void _clear() {
    widget.recent.clear();
    setState(() => _items = const []);
  }

  @override
  Widget build(BuildContext context) => Dialog(
    backgroundColor: Palette.panel,
    insetPadding: const EdgeInsets.all(16),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 660),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const DialogTitle('Zuletzt geöffnet'),
            const SizedBox(height: 14),
            if (_items.isEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Text(
                  'Hier erscheinen die Bilder, die du öffnest.',
                  style: textStyle(14, color: Colors.white70),
                ),
              )
            else ...[
              Flexible(
                child: GridView.builder(
                  shrinkWrap: true,
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 160,
                    mainAxisExtent: 142,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                  ),
                  itemCount: _items.length,
                  itemBuilder: (context, i) => _tile(_items[i]),
                ),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                // Der Text selbst schließt links mit den Kacheln ab.
                child: Transform.translate(
                  offset: const Offset(-12, 0),
                  child: TextButton(
                    onPressed: _clear,
                    // Überall gleich hoch, am Handy käme sonst Rand dazu.
                    style: TextButton.styleFrom(
                      fixedSize: const Size.fromHeight(40),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      visualDensity: VisualDensity.standard,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(
                      'Liste leeren',
                      style: textStyle(13, color: Palette.muted),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    ),
  );

  Widget _tile(RecentImage item) => Tooltip(
    // Am PC unterscheidet der Ordner gleichnamige Bilder.
    message: hasKeyboard ? item.path : item.name,
    waitDuration: const Duration(milliseconds: 600),
    child: Semantics(
      button: true,
      child: Material(
        color: Palette.surface,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => Navigator.pop(context, item),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Ink.image(
                  image: FileImage(item.thumbnail),
                  fit: BoxFit.cover,
                  onImageError: (_, _) {},
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 7, 10, 8),
                child: Text(
                  item.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textStyle(13),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
