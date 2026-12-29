import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Rand, an dem die Werkzeugleiste mittig sitzt.
enum ToolbarSide {
  left('Links'),
  right('Rechts'),
  top('Oben'),
  bottom('Unten');

  final String label;
  const ToolbarSide(this.label);

  /// Oben und unten stehen die Symbole nebeneinander.
  bool get isHorizontal => this == top || this == bottom;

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
