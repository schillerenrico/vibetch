import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vibetch/services/settings.dart';

void main() {
  test('Einführung beim ersten Start jeder Version', () async {
    // So stand es bis 1.1.0 im Speicher.
    SharedPreferences.setMockInitialValues({'introSeen': true});
    for (final version in ['1.2.0', '1.3.0']) {
      expect(await isIntroDue(version), isTrue);
      expect(await isIntroDue(version), isFalse);
    }
  });

  test('Werkzeugleiste: am PC rechts, unter Android unten', () async {
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    for (final (platform, side) in const [
      (TargetPlatform.windows, ToolbarSide.right),
      (TargetPlatform.android, ToolbarSide.bottom),
    ]) {
      SharedPreferences.setMockInitialValues({});
      debugDefaultTargetPlatformOverride = platform;
      expect(await loadToolbarSide(), side);
      expect(await saveToolbarSide(ToolbarSide.top), isTrue);
      expect(await loadToolbarSide(), ToolbarSide.top);
    }
  });
}
