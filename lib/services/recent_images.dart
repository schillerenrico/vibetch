import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'image_files.dart';

/// Ein zuletzt geöffnetes Bild.
class RecentImage {
  final String id;
  final String name;

  /// Unter Windows das Original, unter Android die eigene Kopie.
  final String path;
  final File thumbnail;
  const RecentImage(this.id, this.name, this.path, this.thumbnail);
}

/// Die zuletzt geöffneten Bilder, das neueste zuerst. Vorschaubilder und Liste
/// liegen in [folder], ohne Ordner merkt es sich nichts.
class RecentImages {
  static const max = 12;
  static const _thumbnailSide = 360;

  final Directory? folder;

  /// Unter Android ist das Original später nicht mehr zu erreichen, deshalb
  /// bleibt dort eine Kopie.
  final bool keepsCopy;
  RecentImages(this.folder, {this.keepsCopy = false});

  final _items = <RecentImage>[];
  List<RecentImage> get items => List.unmodifiable(_items);

  /// Ein Vorgang nach dem anderen, sonst überschreiben sie sich die Liste.
  Future<void> _queue = Future.value();

  /// Ordner der App auf diesem Gerät, null ohne Zugriff.
  static Future<RecentImages> ofApp() async {
    final isAndroid = defaultTargetPlatform == TargetPlatform.android;
    String? parent;
    try {
      parent = isAndroid
          ? await const MethodChannel('vibetch/gallery')
                .invokeMethod<String>('privateFolder')
          // Neben den Einstellungen.
          : '${Platform.environment['APPDATA']!}/de.vibetch/vibetch';
    } catch (_) {
      // Dann bleibt die Liste leer.
    }
    final recent = RecentImages(
      parent == null ? null : Directory('$parent/recent'),
      keepsCopy: isAndroid,
    );
    await recent._load();
    return recent;
  }

  File get _index => File('${folder!.path}/index.json');
  File _thumbnail(String id) => File('${folder!.path}/$id.png');
  Directory _copy(String id) => Directory('${folder!.path}/$id');

  @visibleForTesting
  Future<void> load() => _load();

  Future<void> _load() async {
    if (folder == null) return;
    try {
      final saved = jsonDecode(await _index.readAsString()) as List;
      _items
        ..clear()
        ..addAll([
          for (final entry in saved.cast<Map>())
            RecentImage(
              entry['id'] as String,
              entry['name'] as String,
              entry['path'] as String,
              _thumbnail(entry['id'] as String),
            ),
        ]);
    } catch (_) {
      // Erster Start oder unlesbar.
    }
  }

  /// Setzt ein geöffnetes Bild an die Spitze.
  Future<void> add(OpenedImage opened) {
    if (folder == null) return Future.value();
    // Das Original gehört dem Aufrufer und kann jederzeit verschwinden.
    final image = opened.image.clone();
    return _enqueue(() async {
      try {
        await _add(opened, image);
      } finally {
        image.dispose();
      }
    });
  }

  Future<void> remove(RecentImage item) => _enqueue(() async {
    _items.remove(item);
    await _write();
    await _delete(item);
  });

  Future<void> clear() => _enqueue(() async {
    _items.clear();
    await folder!.delete(recursive: true);
  });

  Future<bool> exists(RecentImage item) => File(item.path).exists();

  /// Misslingt etwas, fehlt höchstens ein Eintrag. Beim Zeichnen stört das nicht.
  Future<void> _enqueue(Future<void> Function() action) =>
      _queue = _queue.then((_) => action()).catchError((Object _) {});

  Future<void> _add(OpenedImage opened, ui.Image image) async {
    await folder!.create(recursive: true);
    final name = opened.path.split(RegExp(r'[/\\]')).last;
    final bytes = opened.bytes;
    if (keepsCopy) {
      for (final item in _items) {
        final isSame =
            item.path == opened.path ||
            (item.name == name &&
                (await File(item.path).stat()).size == bytes?.length);
        if (!isSame) continue;
        _items
          ..remove(item)
          ..insert(0, item);
        return _write();
      }
      if (bytes == null) return;
    }
    final id = '${DateTime.now().microsecondsSinceEpoch}';
    var path = File(opened.path).absolute.path;
    if (keepsCopy) {
      // Der Name bleibt, aus ihm entsteht der Vorschlag beim Speichern.
      path = '${(await _copy(id).create()).path}/$name';
      await File(path).writeAsBytes(bytes!);
    }
    await _thumbnail(id).writeAsBytes(await _shrink(image));
    final old = [
      if (!keepsCopy)
        for (final item in _items)
          if (item.path.toLowerCase() == path.toLowerCase()) item,
    ];
    _items
      ..removeWhere(old.contains)
      ..insert(0, RecentImage(id, name, path, _thumbnail(id)));
    if (_items.length > max) {
      old.addAll(_items.skip(max));
      _items.length = max;
    }
    await _write();
    for (final item in old) {
      await _delete(item);
    }
  }

  static Future<Uint8List> _shrink(ui.Image image) async {
    final size = ui.Size(image.width.toDouble(), image.height.toDouble());
    final scale = (_thumbnailSide / size.longestSide).clamp(0.0, 1.0);
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder)
      ..scale(scale)
      ..drawImage(
        image,
        ui.Offset.zero,
        ui.Paint()..filterQuality = ui.FilterQuality.medium,
      );
    final picture = recorder.endRecording();
    final small = await picture.toImage(
      (size.width * scale).ceil(),
      (size.height * scale).ceil(),
    );
    picture.dispose();
    final data = await small.toByteData(format: ui.ImageByteFormat.png);
    small.dispose();
    return data!.buffer.asUint8List();
  }

  Future<void> _write() => _index.writeAsString(
    jsonEncode([
      for (final item in _items)
        {'id': item.id, 'name': item.name, 'path': item.path},
    ]),
  );

  Future<void> _delete(RecentImage item) async {
    if (await item.thumbnail.exists()) await item.thumbnail.delete();
    final copy = _copy(item.id);
    if (await copy.exists()) await copy.delete(recursive: true);
  }
}
