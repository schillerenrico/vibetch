import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../drawing/stroke.dart';
import '../services/workspace.dart';

/// Farben der App, bis auf den Akzent dieselben Töne wie in Vibify und Vibess.
abstract final class Palette {
  static const background = Color(0xFF0A0F14);
  static const panel = Color(0xFF0E141B);
  static const surface = Color(0xFF22272E);
  static const line = Color(0xFF2D353F);
  static const text = Color(0xFFF1F5F9);
  static const muted = Color(0xFF8E99A6);

  /// Blau aus dem Logo.
  static const accent = Color(0xFF25A7FF);
  static const red = Color(0xFFFF3B3B);

  /// Meldungen heben sich von Oberfläche und Bild ab, Fehler in Rot.
  static const toast = Color(0xFF1763A6);
  static const toastLine = Color(0xFF3B8BD0);
  static const toastError = Color(0xFFA62B2B);
  static const toastErrorLine = Color(0xFFD05A5A);
}

const toolIcons = {
  Tool.marker: Icons.border_color_rounded,
  Tool.brush: Icons.brush_rounded,
  Tool.shape: Icons.interests_rounded,
};

const itemIcons = {
  ToolbarItem.tools: Icons.brush_rounded,
  ToolbarItem.stroke: Icons.line_weight_rounded,
  ToolbarItem.crop: Icons.crop_rounded,
  ToolbarItem.pipette: Icons.colorize_rounded,
  ToolbarItem.color: Icons.palette_rounded,
};

const settingsIcon = Icons.settings_outlined;

/// Zeigt, ob die Werkzeugleiste gerade zu sehen ist.
IconData visibilityIcon(bool isVisible) =>
    isVisible ? Icons.visibility_outlined : Icons.visibility_off_outlined;

/// Versetzt die Werkzeugleiste.
const toolbarIcon = Icons.view_sidebar_outlined;

/// Bedient man die App mit Maus und Tasten statt mit Fingern?
bool get hasKeyboard => defaultTargetPlatform != TargetPlatform.android;

/// Beschriftung mit Tastenkürzel, wo es Tasten gibt.
String withKey(String label, String key) =>
    hasKeyboard ? '$label ${key.startsWith('[') ? key : '($key)'}' : label;

ThemeData buildTheme() => ThemeData(
  brightness: Brightness.dark,
  fontFamily: 'Nunito',
  scaffoldBackgroundColor: Palette.background,
  colorScheme: const ColorScheme.dark(
    primary: Palette.accent,
    onPrimary: Palette.background,
    surface: Palette.background,
    onSurface: Palette.text,
  ),
  // Aussehen und Bewegung stehen in `toast.dart`.
  snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
);

/// Schlanke Regler für Größe, Härte und Zoom.
final sliderTheme = SliderThemeData(
  trackHeight: 4,
  thumbShape: const RoundSliderThumbShape(
    enabledThumbRadius: 8,
    elevation: 0,
    pressedElevation: 0,
  ),
  overlayShape: SliderComponentShape.noOverlay,
  activeTrackColor: Palette.accent,
  inactiveTrackColor: Colors.white24,
  thumbColor: Colors.white,
  disabledActiveTrackColor: Colors.white24,
  disabledInactiveTrackColor: Colors.white12,
  disabledThumbColor: const Color(0xFF6B737D),
);

/// Nunito ist eine variable Schrift, die Stärke wird deshalb doppelt gesetzt.
TextStyle textStyle(
  double size, {
  int weight = 600,
  Color color = Palette.text,
}) => TextStyle(
  fontSize: size,
  height: 1.3,
  color: color,
  fontWeight: FontWeight.values[weight ~/ 100 - 1],
  fontVariations: [FontVariation.weight(weight.toDouble())],
  fontFeatures: const [FontFeature.tabularFigures()],
);
