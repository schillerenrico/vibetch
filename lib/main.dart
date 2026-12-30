import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'drawing/soft_mix.dart';
import 'services/image_files.dart';
import 'services/settings.dart';
import 'ui/sketch_screen.dart';
import 'ui/theme.dart';

/// [args] enthält unter Windows den Pfad bei „Öffnen mit“.
Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.light);
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'Nunito',
    ], await rootBundle.loadString('assets/fonts/OFL.txt'));
    yield LicenseEntryWithLineBreaks([
      'Caveat Brush',
    ], await rootBundle.loadString('assets/fonts/OFL-CaveatBrush.txt'));
  });
  await SoftMix.load();
  final version = await loadAppVersion();
  runApp(
    VibetchApp(
      version: version,
      showIntro: await isIntroDue(version),
      toolbarSide: await loadToolbarSide(),
      toolbarVisible: await loadToolbarVisible(),
      initialPath: args.firstOrNull,
    ),
  );
}

/// Version aus der mitgelieferten `pubspec.yaml`, ohne Baunummer.
Future<String> loadAppVersion() async {
  final pubspec = await rootBundle.loadString('pubspec.yaml');
  return RegExp(
        r'^version:\s*([^+\s]+)',
        multiLine: true,
      ).firstMatch(pubspec)?.group(1) ??
      '';
}

class VibetchApp extends StatelessWidget {
  final String version;
  final String? initialPath;

  /// Beginnt mit der Einführung.
  final bool showIntro;
  final ToolbarSide toolbarSide;
  final bool toolbarVisible;
  final ImageFiles files;
  const VibetchApp({
    super.key,
    this.version = '',
    this.initialPath,
    this.showIntro = false,
    this.toolbarSide = ToolbarSide.right,
    this.toolbarVisible = true,
    this.files = const ImageFiles(),
  });

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Vibetch',
    debugShowCheckedModeBanner: false,
    theme: buildTheme(),
    home: SketchScreen(
      version: version,
      files: files,
      initialPath: initialPath,
      showIntro: showIntro,
      toolbarSide: toolbarSide,
      toolbarVisible: toolbarVisible,
    ),
  );
}
