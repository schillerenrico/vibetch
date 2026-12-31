import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../drawing/stroke.dart';
import '../services/settings.dart';
import '../services/workspace.dart';
import 'theme.dart';
import 'tour_arrow.dart';
import 'vibi.dart';

/// Inhalt einer Sprechblase. Text in eckigen Klammern erscheint als Taste.
class Speech {
  final VibiPose pose;
  final TourTarget target;
  final String title;
  final String? text;

  /// Punkte mit Symbol davor.
  final List<(IconData, String)> points;
  final String? closing;
  const Speech({
    required this.pose,
    required this.target,
    required this.title,
    this.text,
    this.points = const [],
    this.closing,
  });
}

/// Die drei Sprechblasen der Einführung, passend zu Maus und Tasten oder Fingern.
List<Speech> _introduction() {
  final keys = hasKeyboard;
  return [
    Speech(
      pose: VibiPose.greeting,
      target: TourTarget.menu,
      title: 'Willkommen bei Vibetch',
      text: keys
          ? 'Ich bin Vibi Ross und zeige dir kurz das Wichtigste. Im Menü oben '
                'links öffnest du Bilder, oder du ziehst eins ins Fenster. Ohne '
                'Bild zeichnest du auf dem leeren Blatt. Schnell speichern '
                'kannst du oben rechts.'
          : 'Ich bin Vibi Ross und zeige dir kurz das Wichtigste. Im Menü oben '
                'links öffnest du Bilder, ohne Bild zeichnest du auf dem leeren '
                'Blatt. Gezeichnet wird mit einem Finger oder Stift. '
                'Schnell speichern kannst du oben rechts.',
    ),
    Speech(
      pose: VibiPose.pointing,
      target: TourTarget.tools,
      title: 'Werkzeuge',
      points: [
        (toolIcons[Tool.brush]!, withKey('Pinsel', '[B]')),
        (toolIcons[Tool.shape]!, withKey('Formpinsel', '[F]')),
        (toolIcons[Tool.marker]!, withKey('Marker', '[M]')),
        for (final (item, key) in const [
          (ToolbarItem.stroke, '[S]'),
          (ToolbarItem.crop, '[Z]'),
          (ToolbarItem.pipette, '[I]'),
          (ToolbarItem.color, '[C]'),
        ])
          (itemIcons[item]!, withKey(item.label, key)),
      ],
      closing:
          'In den Einstellungen kannst du jedes Werkzeug einzeln ein- und '
          'ausblenden.',
    ),
    Speech(
      pose: VibiPose.relaxed,
      target: TourTarget.zoom,
      title: 'Ansicht steuern',
      points: keys
          ? const [
              (Icons.open_with_rounded, 'Verschieben: rechte Maustaste halten'),
              (
                Icons.screen_rotation_alt_rounded,
                'Drehen: [Shift] und rechte Maustaste halten',
              ),
              (
                Icons.zoom_in_rounded,
                'Zoomen: Mausrad, Regler oder Klick auf die Prozentzahl',
              ),
              (Icons.filter_center_focus_rounded, 'Zurücksetzen: [Strg] + [0]'),
              (
                toolbarIcon,
                'Werkzeugleiste ausblenden oder versetzen: unten rechts',
              ),
            ]
          : const [
              (Icons.open_with_rounded, 'Verschieben: mit zwei Fingern ziehen'),
              (
                Icons.screen_rotation_alt_rounded,
                'Drehen: zwei Finger im Kreis bewegen',
              ),
              (
                Icons.zoom_in_rounded,
                'Zoomen: zwei Finger spreizen, Regler oder Prozentzahl antippen',
              ),
              (
                Icons.filter_center_focus_rounded,
                'Zurücksetzen: Knopf neben dem Regler',
              ),
              (
                toolbarIcon,
                'Werkzeugleiste ausblenden oder versetzen: unten rechts',
              ),
            ],
      closing: 'Probiers aus!',
    ),
  ];
}

/// Zeigt die Einführung, abgedunkelt über der ganzen App.
/// [keys] sitzen an den Stellen, auf die Vibi zeigt, die Werkzeugleiste am Rand
/// [side].
Future<void> showTour(
  BuildContext context,
  Map<TourTarget, GlobalKey> keys,
  ToolbarSide side,
) => showGeneralDialog<void>(
  context: context,
  // Abgedunkelt wird mit dem Pfeil, die gezeigte Stelle bleibt hell.
  barrierColor: Colors.transparent,
  transitionDuration: const Duration(milliseconds: 200),
  transitionBuilder: (_, animation, _, child) =>
      FadeTransition(opacity: animation, child: child),
  pageBuilder: (_, _, _) => _Tour(_introduction(), keys, side),
);

/// Vibi unten links mit Sprechblase. Ein Klick irgendwohin geht weiter, der
/// Knopf beendet alles. Im letzten Schritt gibt es ihn nicht mehr.
class _Tour extends StatefulWidget {
  final List<Speech> speeches;
  final Map<TourTarget, GlobalKey> keys;
  final ToolbarSide side;
  const _Tour(this.speeches, this.keys, this.side);

  @override
  State<_Tour> createState() => _TourState();
}

class _TourState extends State<_Tour> with SingleTickerProviderStateMixin {
  int _step = 0;

  /// Zeichnet den Pfeil, sobald die Blase steht.
  late final _arrow = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  )..forward();
  late final _drawn = CurvedAnimation(
    parent: _arrow,
    curve: const Interval(0.3, 1, curve: Curves.easeInOut),
  );

  @override
  void dispose() {
    _drawn.dispose();
    _arrow.dispose();
    super.dispose();
  }

  bool get _isLast => _step == widget.speeches.length - 1;

  void _close() => Navigator.of(context).pop();

  void _next() {
    if (_isLast) return _close();
    setState(() => _step++);
    _arrow.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final target = widget.keys[widget.speeches[_step].target]!;
    return CallbackShortcuts(
      bindings: {
        for (final key in const [
          LogicalKeyboardKey.space,
          LogicalKeyboardKey.enter,
          LogicalKeyboardKey.arrowRight,
        ])
          SingleActivator(key, includeRepeats: false): _next,
        const SingleActivator(LogicalKeyboardKey.escape): _close,
      },
      child: Focus(
        autofocus: true,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _next,
            child: Material(
              type: MaterialType.transparency,
              child: CustomPaint(
                painter: TourDimPainter(target),
                // Darf in die Sprechblase ragen.
                foregroundPainter: TourArrowPainter(
                  widget.speeches[_step].target,
                  target,
                  _drawn,
                ),
                child: SafeArea(child: LayoutBuilder(builder: _buildLayout)),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLayout(BuildContext context, BoxConstraints box) {
    final narrow = box.maxWidth < 700;
    final margin = narrow ? 16.0 : 28.0;
    final width = narrow
        ? (box.maxHeight * 0.24).clamp(110.0, 230.0)
        : (box.maxHeight * (widget.side == ToolbarSide.bottom ? 0.48 : 0.55))
              .clamp(150.0, 330.0);
    final height = width * VibiView.aspect;
    final speech = widget.speeches[_step];
    final small = narrow || box.maxHeight < 520;
    // Im Querformat dicht am Rand, sonst läge der Knopf auf den Werkzeugen.
    final low = narrow ? 8.0 : (small ? 10.0 : margin);
    // Oberkante der Werkzeugleiste, wenn sie unten sitzt.
    final bar = widget.side == ToolbarSide.bottom ? 124.0 : 0.0;
    // Links macht alles der Leiste Platz.
    final indent = widget.side.isLeft ? 62.0 : 0.0;
    final isTools = speech.target == TourTarget.tools;
    // Oben bleiben die Leiste und darunter der Pfeil frei.
    final isBelowBar = isTools && widget.side == ToolbarSide.top;
    final vibi = VibiView(pose: speech.pose, width: width);

    /// Schrumpft notfalls, statt über den Rand zu laufen.
    Widget bubble(double width, Alignment alignment) => FittedBox(
      fit: BoxFit.scaleDown,
      alignment: alignment,
      child: SizedBox(
        width: width,
        child: _bubble(speech, below: narrow, small: small),
      ),
    );

    if (narrow) {
      return Padding(
        padding: EdgeInsets.fromLTRB(
          margin,
          // Platz für den Pfeil nach oben.
          speech.target == TourTarget.menu ||
                  (isTools && widget.side.isTopCorner)
              ? 130
              : (isBelowBar ? 196 : margin),
          margin,
          low,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Flexible(
              child: Padding(
                padding: EdgeInsets.only(left: indent),
                child: bubble(
                  // Rechts bleiben die Werkzeuge frei, wenn es um sie geht.
                  box.maxWidth -
                      margin -
                      (isTools && widget.side.isRight ? 78 : margin) -
                      indent,
                  Alignment.bottomLeft,
                ),
              ),
            ),
            const SizedBox(height: 22),
            Padding(
              padding: EdgeInsets.only(left: indent),
              child: Align(alignment: Alignment.centerLeft, child: vibi),
            ),
            SizedBox(height: math.max(14, bar + 14 - low - 48)),
            // Der Platz bleibt frei, damit Vibi nicht springt.
            _isLast ? const SizedBox(height: 48) : _button(),
          ],
        ),
      );
    }
    final left = margin + indent + width + 32;
    // Im Querformat unter der Leiste reicht die Blase neben dem Knopf bis unten.
    final isBeside = isBelowBar && small;
    final right = isBeside ? 182.0 : (small ? 90.0 : 134.0);
    return Stack(
      children: [
        Positioned(left: margin + indent, bottom: margin, child: vibi),
        // Unten fest, eine längere Blase wächst nur nach oben.
        Positioned(
          left: left,
          right: right,
          top: isBelowBar ? (small ? 134 : 196) : (small ? 10 : margin),
          bottom: isBeside
              ? low
              : math.max(
                  margin + height * 0.42,
                  math.max(
                    small ? low + 60 : 0,
                    bar == 0 ? 0 : bar + (small ? 12 : 76),
                  ),
                ),
          child: bubble(
            (box.maxWidth - left - right).clamp(0, 540),
            Alignment.bottomLeft,
          ),
        ),
        if (!_isLast)
          Positioned(
            // Neben einer Leiste unten rechts.
            right: margin + (widget.side == ToolbarSide.bottomRight ? 62 : 0),
            bottom: low,
            child: _button(),
          ),
      ],
    );
  }

  Widget _button() => FilledButton(
    onPressed: _close,
    style: FilledButton.styleFrom(
      backgroundColor: Colors.white,
      foregroundColor: Palette.background,
      minimumSize: const Size(0, 48),
      padding: const EdgeInsets.symmetric(horizontal: 22),
    ),
    child: Text(
      'Überspringen',
      style: textStyle(15, weight: 800, color: Palette.background),
    ),
  );

  Widget _bubble(Speech speech, {required bool below, required bool small}) =>
      CustomPaint(
        key: const ValueKey('bubble'),
        painter: _BubblePainter(below: below),
        child: Padding(
          padding: small
              ? const EdgeInsets.fromLTRB(18, 12, 18, 12)
              : const EdgeInsets.fromLTRB(24, 18, 24, 18),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            alignment: Alignment.bottomLeft,
            child: SizedBox(
              width: double.infinity,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                spacing: small ? 7 : 10,
                children: [
                  Padding(
                    padding: EdgeInsets.only(bottom: small ? 5 : 8),
                    child: Text(
                      speech.title,
                      // Schrift des Logos.
                      style: TextStyle(
                        fontFamily: 'CaveatBrush',
                        fontSize: small ? 26 : 30,
                        height: 1.25,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  if (speech.text case final text?) _rich(text, small),
                  for (final (icon, text) in speech.points)
                    Row(
                      // Das Symbol steht auch neben zwei Zeilen mittig.
                      spacing: 12,
                      children: [
                        Icon(icon, size: 22, color: Palette.accent),
                        Expanded(child: _rich(text, small)),
                      ],
                    ),
                  if (speech.closing case final closing?)
                    Padding(
                      padding: const EdgeInsets.only(top: 14),
                      child: _rich(closing, small),
                    ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      '${_step + 1}/${widget.speeches.length} · '
                      '${hasKeyboard ? 'Klicken' : 'Tippen'} '
                      '${_isLast ? 'zum Starten' : 'für weiter'}',
                      style: textStyle(13, weight: 700, color: Palette.muted),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

  /// Text mit Tasten in eckigen Klammern.
  Widget _rich(String text, bool small) {
    final style = textStyle(
      small ? 15.5 : 17,
      color: Colors.white,
    ).copyWith(height: 1.4);
    final spans = <InlineSpan>[];
    text.splitMapJoin(
      RegExp(r'\[(\w+)\]'),
      onMatch: (match) {
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(
                color: Palette.surface,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: Palette.muted),
              ),
              child: Text(match[1]!, style: textStyle(14, weight: 800)),
            ),
          ),
        );
        return '';
      },
      onNonMatch: (plain) {
        spans.add(TextSpan(text: plain));
        return '';
      },
    );
    return Text.rich(TextSpan(children: spans), style: style);
  }
}

class _BubblePainter extends CustomPainter {
  /// Steht Vibi unter der Blase statt links daneben?
  final bool below;
  const _BubblePainter({required this.below});

  @override
  void paint(Canvas canvas, Size size) {
    final body = Path()
      ..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(18)),
      );
    // Der Zipfel zeigt schräg zu Vibi.
    final tail = Path();
    if (below) {
      tail
        ..moveTo(96, size.height - 2)
        ..lineTo(92, size.height + 18)
        ..lineTo(124, size.height - 2);
    } else {
      tail
        ..moveTo(2, size.height - 48)
        ..lineTo(-20, size.height - 10)
        ..lineTo(2, size.height - 22);
    }
    final path = Path.combine(PathOperation.union, body, tail..close());
    canvas
      ..drawPath(path, Paint()..color = Palette.panel)
      ..drawPath(
        path,
        Paint()
          ..color = Palette.muted
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round,
      );
  }

  @override
  bool shouldRepaint(_BubblePainter old) => old.below != below;
}
