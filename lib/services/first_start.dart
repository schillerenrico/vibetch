import 'package:shared_preferences/shared_preferences.dart';

/// Nur beim allerersten Start true, das merkt sich die App sofort.
Future<bool> isFirstStart() async {
  const key = 'introSeen';
  try {
    final store = await SharedPreferences.getInstance();
    if (store.getBool(key) ?? false) return false;
    return await store.setBool(key, true);
  } catch (_) {
    // Ohne Speicher startet die App trotzdem, dann ohne Einführung.
    return false;
  }
}
