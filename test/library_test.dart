import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:pocket_time/game.dart';
import 'package:pocket_time/storage.dart';
import 'package:sqlite3/sqlite3.dart';

Future<List<int>> swatch(int color) async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawColor(ui.Color(color), ui.BlendMode.src);
  final picture = recorder.endRecording();
  final image = await picture.toImage(16, 16);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return data!.buffer.asUint8List();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'Badge PNGs stay independent of progress, invalid files and partner art',
    () async {
      final temp = await Directory.systemTemp.createTemp('pt_badge');
      addTearDown(() => temp.delete(recursive: true));
      final path = p.join(temp.path, 'test.db');
      final lib = Library(sqlite3.open(path))..save('unaltered');
      final a = await swatch(0xff22cc88), b = await swatch(0xff7654ef);
      final single = File(p.join(temp.path, '001.png'))..writeAsBytesSync(a);
      await lib.importBadges(Stream.value(single), single: gyms[8]);
      expect(lib.badgeImage(gyms[8]), a);
      for (final n in ['00', '01', '32', '33']) {
        await File(p.join(temp.path, 'badge_$n.png')).writeAsBytes(b);
      }
      await File(p.join(temp.path, 'badge_09.png')).writeAsBytes([0, 1]);
      final result = await lib.importBadges(temp.list());
      expect(result.added, 2);
      expect(result.invalid, ['badge_09.png']);
      expect(lib.badgeImage(gyms[8]), a);
      expect(lib.badgeImage(gyms.last), b);
      expect(lib.image(1, Pose.front), isNull);
      lib.removeBadgeImage(gyms[8]);
      lib.db.dispose();
      final copy = Library(sqlite3.open(path));
      expect(copy.badgeImage(gyms[8]), isNull);
      expect(copy.badgeImage(gyms.first), b);
      expect(copy.badgeImage(gyms.last), b);
      expect(copy.saved, 'unaltered');
      copy.db.dispose();
    },
  );
  test('Filename contract for all appearance slots', () {
    for (int i = 1; i <= 493; i++) {
      for (final pose in Pose.values) {
        expect(parseFilename(pose.filename(i)), (i, pose));
      }
    }
    for (final name in [
      '6s.png',
      '000.png',
      '494.png',
      '5.jpeg',
      '5_bak.png',
    ]) {
      expect(parseFilename(name), isNull);
    }
    expect(parseFilename('6.PNG'), (6, Pose.front));
  });
  test(
    'Disk round trip, corrupted replacement, cache and exact preview',
    () async {
      final temp = await Directory.systemTemp.createTemp('pt_test');
      addTearDown(() => temp.delete(recursive: true));
      final dbFile = p.join(temp.path, 'test.db');
      final original = Library(sqlite3.open(dbFile));
      final a = await swatch(0xffeeee11), b = await swatch(0xffab90ca);
      final file = File(p.join(temp.path, '001.png'));
      await file.writeAsBytes(a);
      final batch = await original.importFiles(temp.list(followLinks: false));
      expect(batch.added, 1);
      expect(original.image(1, Pose.front)!.$2, a);
      await file.writeAsBytes([0, 1, 2]);
      final bad = await original.importFiles(Stream.value(file));
      expect(bad.invalid, ['001.png']);
      expect(original.image(1, Pose.front)!.$2, a);
      await file.writeAsBytes(b);
      await original.importFiles(Stream.value(file));
      expect(original.image(1, Pose.front)!.$2, b);
      original.save('test');
      original.db.dispose();
      await file.delete();
      final restored = Library(sqlite3.open(dbFile));
      expect(restored.saved, 'test');
      expect(restored.image(1, Pose.shinyIcon)!.$2, b);
      expect(restored.image(1, Pose.shinyIcon, exact: true), isNull);
      restored.remove(1, Pose.front);
      expect(restored.image(1, Pose.front), isNull);
      restored.db.dispose();
    },
  );
}
