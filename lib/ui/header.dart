import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Kopf wie in Vibist: Logo, Name und Version in der Mitte, links das Menü,
/// rechts das Speichern.
class Header extends StatelessWidget {
  final String version;
  final VoidCallback onMenu;

  /// `null`, solange es gerade nicht geht.
  final VoidCallback? onSave;

  /// Am Menüknopf, darauf zeigt die Einführung.
  final Key? menuKey;
  const Header({
    super.key,
    required this.version,
    required this.onMenu,
    required this.onSave,
    this.menuKey,
  });

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 56,
    width: double.infinity,
    child: Stack(
      alignment: Alignment.center,
      children: [
        _title(),
        Positioned(
          left: 6,
          child: KeyedSubtree(
            key: menuKey,
            child: _button(Icons.menu_rounded, 'Menü', onMenu),
          ),
        ),
        Positioned(
          right: 6,
          child: _button(
            Icons.save_outlined,
            withKey('Speichern', 'Strg+S'),
            onSave,
          ),
        ),
      ],
    ),
  );

  Widget _button(IconData icon, String label, VoidCallback? onPressed) =>
      IconButton(
        onPressed: onPressed,
        tooltip: label,
        color: Colors.white70,
        disabledColor: Colors.white24,
        icon: Icon(icon, size: 26),
      );

  Widget _title() {
    const style = TextStyle(
      fontFamily: 'CaveatBrush',
      fontSize: 31,
      height: 1.2,
      color: Palette.text,
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const _Logo(size: 38),
        const SizedBox(width: 9),
        Stack(
          clipBehavior: Clip.none,
          children: [
            const Text('Vibetch', style: style),
            // Ragt rechts heraus, damit Logo und Name mittig bleiben. Der
            // unsichtbare Name davor sorgt für dieselbe Grundlinie.
            Positioned(
              left: 0,
              top: 0,
              child: Text.rich(
                TextSpan(
                  text: 'Vibetch',
                  style: style.copyWith(color: Colors.transparent),
                  children: [
                    const WidgetSpan(child: SizedBox(width: 7)),
                    TextSpan(
                      text: 'v$version',
                      style: textStyle(
                        12,
                        weight: 500,
                        color: Colors.white60,
                      ).copyWith(fontFamily: 'Nunito'),
                    ),
                  ],
                ),
                softWrap: false,
                semanticsLabel: 'v$version',
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _Logo extends StatelessWidget {
  final double size;
  const _Logo({required this.size});

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/logo.png',
    width: size,
    height: size,
    cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).ceil(),
    filterQuality: FilterQuality.medium,
    excludeFromSemantics: true,
  );
}
