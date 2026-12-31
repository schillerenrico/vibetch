import 'dart:io';
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;

/// Ein geöffnetes Bild samt Herkunft.
class OpenedImage {
  final ui.Image image;
  final String path;

  /// Inhalt der Datei.
  final Uint8List? bytes;
  const OpenedImage(this.image, this.path, [this.bytes]);
}

/// Ergebnis des Speicherns.
class SavedImage {
  /// Meldung für den Benutzer.
  final String message;

  /// Geschriebene Datei. Null in der Galerie, dort entsteht immer eine neue.
  final String? path;
  const SavedImage(this.message, [this.path]);
}

/// Fehler mit Text, der so angezeigt werden kann.
class UserMessageException implements Exception {
  final String message;
  const UserMessageException(this.message);
}

/// Öffnen und Speichern von Bildern samt Dateidialogen.
class ImageFiles {
  const ImageFiles();

  static const _png = XTypeGroup(
    label: 'PNG',
    extensions: ['png'],
    mimeTypes: ['image/png'],
  );
  static const _jpeg = XTypeGroup(
    label: 'JPEG',
    extensions: ['jpg', 'jpeg'],
    mimeTypes: ['image/jpeg'],
  );
  static const _images = XTypeGroup(
    label: 'Bilder',
    extensions: ['png', 'jpg', 'jpeg', 'webp', 'bmp', 'gif'],
    mimeTypes: ['image/*'],
  );

  /// Größere Bilder passen in keine Textur der Grafikkarte.
  static const _maxSide = 16384;

  static bool isImage(XFile file) =>
      _images.extensions!.contains(file.path.split('.').last.toLowerCase());

  /// Fragt nach einem Bild; null, wenn abgebrochen wurde.
  Future<OpenedImage?> open() async {
    final file = await openFile(acceptedTypeGroups: const [_images]);
    return file == null ? null : load(file);
  }

  Future<OpenedImage> load(XFile file) async {
    final ui.Image image;
    final Uint8List bytes;
    try {
      bytes = await file.readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      image = (await codec.getNextFrame()).image;
      codec.dispose();
    } catch (_) {
      throw const UserMessageException('Bild lässt sich nicht öffnen');
    }
    if (image.width > _maxSide || image.height > _maxSide) {
      image.dispose();
      throw const UserMessageException(
        'Bild ist zu groß (höchstens $_maxSide Pixel je Seite)',
      );
    }
    return OpenedImage(image, file.path, bytes);
  }

  static const _gallery = MethodChannel('vibetch/gallery');

  /// Bild, das eine andere Android-App übergeben hat, sonst null.
  Future<XFile?> handedOver() async {
    final Map<String, Object?>? file;
    try {
      // Unter Windows antwortet niemand, das zählt wie kein Bild.
      file = await OptionalMethodChannel(_gallery.name)
          .invokeMapMethod<String, Object?>('takeHandedOver');
    } on PlatformException {
      throw const UserMessageException('Bild lässt sich nicht öffnen');
    }
    if (file == null) return null;
    return XFile.fromData(
      file['bytes']! as Uint8List,
      path: file['name']! as String,
    );
  }

  /// Ruft [callback], wenn ein Bild kommt, während die App schon läuft.
  void onHandedOver(VoidCallback? callback) => _gallery.setMethodCallHandler(
    callback == null
        ? null
        : (call) async {
            if (call.method == 'handedOver') callback();
          },
  );

  /// Schreibt das Bild als PNG oder JPEG nach [target], sonst fragt es nach dem
  /// Speicherort. Unter Android kommt es ohne Frage in die Galerie, im Format
  /// des Originals. [source] ist der Pfad des geöffneten Bilds. Liefert null,
  /// wenn abgebrochen wurde.
  Future<SavedImage?> save(
    ui.Image image, {
    String? source,
    String? target,
  }) async {
    if (defaultTargetPlatform == TargetPlatform.android) {
      return SavedImage(await _saveToGallery(image, source));
    }
    final path = target ?? await _askForPath(source);
    if (path == null) return null;
    try {
      await File(path).writeAsBytes(await encode(image, jpeg: _isJpeg(path)));
    } on FileSystemException {
      throw const UserMessageException('Speichern fehlgeschlagen');
    }
    return SavedImage('${_name(path)} gespeichert', path);
  }

  static Future<String?> _askForPath(String? source) async {
    // Der Vorschlag hat keine Endung, die bestimmt der gewählte Dateityp.
    final location = await getSaveLocation(
      acceptedTypeGroups: source != null && _isJpeg(source)
          ? const [_jpeg, _png]
          : const [_png, _jpeg],
      initialDirectory: source == null ? null : File(source).parent.path,
      suggestedName: suggestedName(source),
    );
    return location == null ? null : _withExtension(location);
  }

  static Future<String> _saveToGallery(ui.Image image, String? source) async {
    final jpeg = source != null && _isJpeg(source);
    final type = jpeg ? _jpeg : _png;
    try {
      final name = await _gallery.invokeMethod<String>('save', {
        'name': '${suggestedName(source)}.${type.extensions!.first}',
        'mimeType': type.mimeTypes!.first,
        'bytes': await encode(image, jpeg: jpeg),
      });
      return '$name in der Galerie gespeichert';
    } on PlatformException {
      throw const UserMessageException('Speichern fehlgeschlagen');
    }
  }

  /// Vorschlag ohne Endung, für das leere Blatt „Skizze“.
  @visibleForTesting
  static String suggestedName(String? source) => source == null
      ? 'Skizze'
      : '${_name(source).replaceFirst(RegExp(r'\.[^.]+$'), '')}-vibetch';

  static String _withExtension(FileSaveLocation location) {
    final path = location.path;
    if (_isJpeg(path) || path.toLowerCase().endsWith('.png')) return path;
    final extension = location.activeFilter?.label == _jpeg.label
        ? '.jpg'
        : '.png';
    // Nach dem Überschreiben dieser Datei hat der Dialog nicht gefragt.
    var free = '$path$extension';
    for (var i = 1; File(free).existsSync(); i++) {
      free = '$path ($i)$extension';
    }
    return free;
  }

  static bool _isJpeg(String path) =>
      RegExp(r'\.jpe?g$', caseSensitive: false).hasMatch(path);

  static String _name(String path) => path.split(RegExp(r'[/\\]')).last;

  @visibleForTesting
  static Future<Uint8List> encode(ui.Image image, {required bool jpeg}) async {
    if (!jpeg) {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) {
        throw const UserMessageException('Speichern fehlgeschlagen');
      }
      return data.buffer.asUint8List();
    }
    // JPEG kennt keine Transparenz, darunter liegt deshalb Weiß.
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder)
      ..drawColor(const ui.Color(0xFFFFFFFF), ui.BlendMode.src)
      ..drawImage(image, ui.Offset.zero, ui.Paint());
    final picture = recorder.endRecording();
    final opaque = await picture.toImage(image.width, image.height);
    picture.dispose();
    final data = await opaque.toByteData();
    opaque.dispose();
    if (data == null) {
      throw const UserMessageException('Speichern fehlgeschlagen');
    }
    return compute(_encodeJpeg, (
      data.buffer.asUint8List(),
      image.width,
      image.height,
    ));
  }
}

Uint8List _encodeJpeg((Uint8List, int, int) raw) {
  final (bytes, width, height) = raw;
  return img.encodeJpg(
    img.Image.fromBytes(
      width: width,
      height: height,
      bytes: bytes.buffer,
      bytesOffset: bytes.offsetInBytes,
      numChannels: 4,
    ),
    quality: 95,
  );
}
