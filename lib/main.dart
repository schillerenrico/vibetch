import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'drawing/soft_mix.dart';
import 'services/image_files.dart';
import 'services/recent_images.dart';
import 'services/settings.dart';
import 'services/workspace.dart';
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
      workspace: await loadWorkspace(),
      recent: await RecentImages.ofApp(),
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
  final Workspace workspace;
  final ImageFiles files;
  final RecentImages? recent;
  const VibetchApp({
    super.key,
    this.version = '',
    this.initialPath,
    this.showIntro = false,
    this.toolbarSide = ToolbarSide.right,
    this.toolbarVisible = true,
    this.workspace = const Workspace(),
    this.files = const ImageFiles(),
    this.recent,
  });

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Vibetch',
    debugShowCheckedModeBanner: false,
    theme: buildTheme(),
    home: SketchScreen(
      version: version,
      files: files,
      recent: recent,
      initialPath: initialPath,
      showIntro: showIntro,
      toolbarSide: toolbarSide,
      toolbarVisible: toolbarVisible,
      workspace: workspace,
    ),
  );
}
