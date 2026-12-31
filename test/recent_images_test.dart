import 'dart:io';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart' show XFile;
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:vibetch/services/image_files.dart';
import 'package:vibetch/services/recent_images.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory temp;
  setUp(() => temp = Directory.systemTemp.createTempSync('vibetch'));
  tearDown(() => temp.deleteSync(recursive: true));

  Future<OpenedImage> image(String name, {int width = 900}) async {
    final file = File('${temp.path}/$name')
      ..writeAsBytesSync(img.encodePng(img.Image(width: width, height: 300)));
    return const ImageFiles().load(XFile(file.path));
  }

  Directory folder() => Directory('${temp.path}/recent');
  Iterable<String> names(RecentImages recent) =>
      recent.items.map((item) => item.name);

  test('neueste zuerst, höchstens zwölf, auch nach einem Neustart', () async {
    final recent = RecentImages(folder());
    for (var i = 0; i < 14; i++) {
      recent.add(await image('$i.png'));
    }
    await recent.add(await image('5.png'));
    const wanted = [5, 13, 12, 11, 10, 9, 8, 7, 6, 4, 3, 2];
    expect(names(recent), [for (final i in wanted) '$i.png']);
    final again = RecentImages(folder());
    await again.load();
    expect(names(again), names(recent));
    // Liste und je ein Vorschaubild, sonst bleibt nichts liegen.
    expect(folder().listSync(), hasLength(13));
    final small = img.decodePng(again.items.first.thumbnail.readAsBytesSync())!;
    expect((small.width, small.height), (360, 120));
    // Die Originale bleiben, wo sie sind.
    expect(await again.exists(again.items.first), isTrue);
    await again.remove(again.items.first);
    expect(File('${temp.path}/5.png').existsSync(), isTrue);
    expect(folder().listSync(), hasLength(12));
  });

  test('unter Android bleibt eine Kopie', () async {
    final recent = RecentImages(folder(), keepsCopy: true);
    final first = await image('foto.png');
    await recent.add(first);
    await recent.add(await image('zwei.png'));
    File(first.path).deleteSync();
    final item = recent.items.last;
    expect(File(item.path).readAsBytesSync(), first.bytes);
    // Aus der Liste geöffnet rückt es nach vorn, ohne zweite Kopie.
    await recent.add(await const ImageFiles().load(XFile(item.path)));
    expect(names(recent), ['foto.png', 'zwei.png']);
    // Ebenso noch einmal aus der Galerie gewählt, dort mit anderem Pfad.
    final Uint8List bytes = first.bytes!;
    await recent.add(OpenedImage(first.image, '/cache/9/zwei.png', bytes));
    expect(names(recent), ['zwei.png', 'foto.png']);
    expect(ImageFiles.suggestedName(item.path), 'foto-vibetch');
    // Gleicher Name, anderer Inhalt ist ein anderes Bild.
    await recent.add(await image('foto.png', width: 50));
    expect(names(recent), ['foto.png', 'zwei.png', 'foto.png']);
    await recent.clear();
    expect(folder().existsSync(), isFalse);
  });

  test('ohne Ordner oder mit unlesbarer Liste geht alles weiter', () async {
    await RecentImages(null).add(await image('a.png'));
    folder().createSync();
    File('${folder().path}/index.json').writeAsStringSync('kaputt');
    final recent = RecentImages(folder());
    await recent.load();
    expect(recent.items, isEmpty);
    await recent.add(await image('a.png'));
    expect(names(recent), ['a.png']);
  });
}
