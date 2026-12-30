import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Platz der Werkzeugleiste: mittig an einem Rand oder in einer Ecke, der Reihe
/// nach im Uhrzeigersinn. In den Ecken steht sie senkrecht.
enum ToolbarSide {
  topLeft('Links oben'),
  top('Oben'),
  topRight('Rechts oben'),
  right('Rechts'),
  bottomRight('Rechts unten'),
  bottom('Unten'),
  bottomLeft('Links unten'),
  left('Links');

  final String label;
  const ToolbarSide(this.label);

  /// Oben und unten stehen die Symbole nebeneinander.
  bool get isHorizontal => this == top || this == bottom;
  bool get isLeft => this == left || this == topLeft || this == bottomLeft;
  bool get isRight => this == right || this == topRight || this == bottomRight;
  bool get isTopCorner => this == topLeft || this == topRight;
  bool get isBottomCorner => this == bottomLeft || this == bottomRight;

  /// Der nächste Platz im Uhrzeigersinn.
  ToolbarSide get next => values[(index + 1) % values.length];

  /// Am Handy sind die Werkzeuge unten besser zu erreichen.
  static ToolbarSide get standard =>
      defaultTargetPlatform == TargetPlatform.android ? bottom : right;
}

const _toolbarKey = 'toolbarSide';

Future<ToolbarSide> loadToolbarSide() async {
  try {
    final store = await SharedPreferences.getInstance();
    return ToolbarSide.values.asNameMap()[store.getString(_toolbarKey)] ??
        ToolbarSide.standard;
  } catch (_) {
    return ToolbarSide.standard;
  }
}

/// Liefert, ob es geklappt hat.
Future<bool> saveToolbarSide(ToolbarSide side) async {
  try {
    final store = await SharedPreferences.getInstance();
    return await store.setString(_toolbarKey, side.name);
  } catch (_) {
    return false;
  }
}

const _visibleKey = 'toolbarVisible';

Future<bool> loadToolbarVisible() async {
  try {
    final store = await SharedPreferences.getInstance();
    return store.getBool(_visibleKey) ?? true;
  } catch (_) {
    return true;
  }
}

/// Liefert, ob es geklappt hat.
Future<bool> saveToolbarVisible(bool isVisible) async {
  try {
    final store = await SharedPreferences.getInstance();
    return await store.setBool(_visibleKey, isVisible);
  } catch (_) {
    return false;
  }
}

/// Nur beim ersten Start jeder Version true, denn mit ihr ändert sich auch die
/// Oberfläche. Das merkt sich die App sofort.
Future<bool> isIntroDue(String version) async {
  const key = 'introVersion';
  try {
    final store = await SharedPreferences.getInstance();
    if (store.getString(key) == version) return false;
    return await store.setString(key, version);
  } catch (_) {
    // Ohne Speicher startet die App trotzdem, dann ohne Einführung.
    return false;
  }
}
