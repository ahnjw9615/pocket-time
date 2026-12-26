import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import 'ai_usage.dart';
import 'catalog.dart';
import 'game.dart';
import 'i18n.dart';
import 'stat_data.dart' show natures;

part 'backup.dart';

enum Pose {
  front('일반', ''),
  icon('아이콘', '_icon'),
  shiny('이로치', '_shiny'),
  shinyIcon('이로치 아이콘', '_shiny_icon');

  const Pose(this._label, this.suffix);
  final String _label, suffix;
  String get label => tr(_label);
  String filename(int id) => '${number(id)}$suffix.png';
  bool get isShiny => this == shiny || this == shinyIcon;
  static Pose select({bool shiny = false, bool icon = false}) =>
      shiny ? (icon ? shinyIcon : Pose.shiny) : (icon ? Pose.icon : front);
  List<Pose> get alternatives => switch (this) {
    front => [],
    icon || shiny => [front],
    shinyIcon => [shiny, icon, front],
  };
}

List<String> forms(int id) => formSuffixes[id] ?? const [''];
String assetPath(int id, int form) =>
    'assets/partners/${number(id)}${forms(id)[form]}.png';

typedef SpriteKey = (int, Pose);
SpriteKey? parseFilename(String name) {
  final match = RegExp(
    r'^([0-9]{1,3})(_[a-z_]+)?\.png$',
    caseSensitive: false,
  ).firstMatch(name);
  if (match == null) return null;
  final id = int.parse(match[1]!);
  if (id < 1 || id > speciesCount) return null;
  for (final pose in Pose.values) {
    if (pose.suffix == (match[2] ?? '').toLowerCase()) return (id, pose);
  }
  return null;
}

class ImportResult {
  int added = 0, ignored = 0;
  final List<String> invalid = [];
  String get summary =>
      tr('저장 {0}장 · 제외 {1}장 · 오류 {2}장', [added, ignored, invalid.length]);
}

class Library {
  Library(this.db) {
    db.execute(
      'CREATE TABLE IF NOT EXISTS preferences (key TEXT PRIMARY KEY, value TEXT NOT NULL);'
      'CREATE TABLE IF NOT EXISTS saves (id INTEGER PRIMARY KEY, payload TEXT NOT NULL);'
      'CREATE TABLE IF NOT EXISTS restore_point (id INTEGER PRIMARY KEY, bytes BLOB NOT NULL);'
      'CREATE TABLE IF NOT EXISTS images (species INTEGER, pose TEXT, bytes BLOB NOT NULL, PRIMARY KEY(species,pose));'
      'CREATE TABLE IF NOT EXISTS appearance (species INTEGER PRIMARY KEY, variant INTEGER NOT NULL);'
      'CREATE TABLE IF NOT EXISTS badge_images (gym INTEGER PRIMARY KEY, bytes BLOB NOT NULL);'
      'CREATE TEMP TABLE incoming AS SELECT * FROM images WHERE 0;',
    );
    for (final row in db.select('SELECT species,variant FROM appearance')) {
      final id = row['species'] as int, form = row['variant'] as int;
      if (form >= 0 && form < forms(id).length) variants[id] = form;
    }
    for (final row in db.select('SELECT species,pose FROM images')) {
      // Keep unused legacy poses intact without loading them into the picker.
      final savedPose = Pose.values
          .where((v) => v.name == row['pose'])
          .firstOrNull;
      if (savedPose != null) keys.add((row['species'] as int, savedPose));
    }
  }
  String? get languageCode =>
      db
              .select("SELECT value FROM preferences WHERE key='language'")
              .firstOrNull?['value']
          as String?;

  set languageCode(String? code) {
    if (code == null) {
      db.execute("DELETE FROM preferences WHERE key='language'");
    } else {
      db.execute("INSERT OR REPLACE INTO preferences VALUES('language',?)", [
        code,
      ]);
    }
  }

  String? get shellName =>
      db
              .select("SELECT value FROM preferences WHERE key='shell'")
              .firstOrNull?['value']
          as String?;
  set shellName(String name) => db.execute(
    "INSERT OR REPLACE INTO preferences VALUES('shell',?)",
    [name],
  );
  String? get desktopSettings =>
      db
              .select("SELECT value FROM preferences WHERE key='desktop'")
              .firstOrNull?['value']
          as String?;
  set desktopSettings(String value) => db.execute(
    "INSERT OR REPLACE INTO preferences VALUES('desktop',?)",
    [value],
  );

  Map<AiTool, String> get aiFolders {
    final result = <AiTool, String>{};
    for (final tool in AiTool.values) {
      final folder = db.select('SELECT value FROM preferences WHERE key=?', [
        'ai.${tool.name}',
      ]).firstOrNull?['value'];
      if (folder is String && p.isAbsolute(folder)) result[tool] = folder;
    }
    return result;
  }

  void setAiFolder(AiTool tool, String? folder) {
    final key = 'ai.${tool.name}';
    if (folder == null) {
      db.execute('DELETE FROM preferences WHERE key=?', [key]);
    } else {
      db.execute('INSERT OR REPLACE INTO preferences VALUES(?,?)', [
        key,
        folder,
      ]);
    }
  }

  final variants = <int, int>{};
  int variant(int id) => variants[id] ?? 0;
  void chooseVariant(int id, int form) {
    RangeError.checkValidIndex(form, forms(id));
    db.execute('INSERT OR REPLACE INTO appearance VALUES(?,?)', [id, form]);
    variants[id] = form;
  }

  final Database db;
  final keys = <SpriteKey>{};
  final _cache = <SpriteKey, Uint8List>{};
  bool _busy = false;
  String? get saved =>
      db.select('SELECT payload FROM saves WHERE id=1').firstOrNull?['payload']
          as String?;
  void save(String value) =>
      db.execute('INSERT OR REPLACE INTO saves VALUES(1,?)', [value]);

  (Pose, Uint8List)? image(int id, Pose pose, {bool exact = false}) {
    for (final candidate in [pose, if (!exact) ...pose.alternatives]) {
      final key = (id, candidate);
      if (!keys.contains(key)) continue;
      final bytes =
          _cache.remove(key) ??
          db.select('SELECT bytes FROM images WHERE species=? AND pose=?', [
                id,
                candidate.name,
              ]).single['bytes']
              as Uint8List;
      _cache[key] = bytes;
      if (_cache.length > 32) _cache.remove(_cache.keys.first);
      return (candidate, bytes);
    }
    return null;
  }

  void remove(int id, Pose pose) {
    db.execute('DELETE FROM images WHERE species=? AND pose=?', [
      id,
      pose.name,
    ]);
    keys.remove((id, pose));
    _cache.remove((id, pose));
  }

  // Stage only validated PNGs so an interrupted folder scan leaves the library intact.
  Future<ImportResult> importFiles(
    Stream<FileSystemEntity> files, {
    SpriteKey? single,
    void Function(int)? progress,
  }) async {
    if (_busy) throw StateError('이미지를 가져오는 중입니다.');
    _busy = true;
    final report = ImportResult();
    final selected = <SpriteKey>{};
    try {
      db.execute('DELETE FROM incoming');
      await for (final file in files) {
        if (file is! File) continue;
        final name = p.basename(file.path);
        final key = single ?? parseFilename(name);
        if (key == null ||
            key.$1 < 1 ||
            key.$1 > speciesCount ||
            selected.contains(key)) {
          report.ignored++;
          continue;
        }
        Uint8List bytes;
        try {
          bytes = await _checkedPng(file);
        } on Exception {
          report.invalid.add(name);
          continue;
        }
        db.execute('INSERT INTO incoming VALUES(?,?,?)', [
          key.$1,
          key.$2.name,
          bytes,
        ]);
        selected.add(key);
        report.added++;
        if (report.added % 10 == 0) progress?.call(report.added);
      }
      db.execute('INSERT OR REPLACE INTO images SELECT * FROM incoming');
      keys.addAll(selected);
      for (final key in selected) {
        _cache.remove(key);
      }
      return report;
    } finally {
      _busy = false;
      db.execute('DELETE FROM incoming');
    }
  }

  // The 32 images are separate from earned badges and partner sprites.
  late final _pins = <int, Uint8List>{
    for (final row in db.select('SELECT gym,bytes FROM badge_images'))
      row['gym'] as int: row['bytes'] as Uint8List,
  };
  Uint8List? badgeImage(Gym gym) => _pins[gym.id];
  void removeBadgeImage(Gym gym) {
    db.execute('DELETE FROM badge_images WHERE gym=?', [gym.id]);
    _pins.remove(gym.id);
  }

  Future<ImportResult> importBadges(
    Stream<FileSystemEntity> files, {
    Gym? single,
  }) async {
    final report = ImportResult();
    final pattern = RegExp(r'^badge_(\d{2})\.png$', caseSensitive: false);
    final pending = <int, Uint8List>{};
    await for (final file in files) {
      if (file is! File) continue;
      final name = p.basename(file.path);
      final number = pattern.firstMatch(name)?.group(1);
      final id = single?.id ?? (number == null ? -1 : int.parse(number) - 1);
      if (id < 0 || id >= gyms.length || pending.containsKey(id)) {
        report.ignored++;
        continue;
      }
      try {
        pending[id] = await _checkedPng(file);
      } on Exception {
        report.invalid.add(name);
      }
    }
    if (pending.isEmpty) return report;
    db.execute('BEGIN');
    try {
      for (final entry in pending.entries) {
        db.execute('INSERT OR REPLACE INTO badge_images VALUES(?,?)', [
          entry.key,
          entry.value,
        ]);
      }
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
    _pins.addAll(pending);
    report.added = pending.length;
    return report;
  }

  Future<Uint8List> _checkedPng(File file) async {
    const max = 1024 * 1024;
    final handle = await file.open();
    final Uint8List bytes;
    try {
      bytes = await handle.read(max + 1);
    } finally {
      await handle.close();
    }
    await _validatePng(bytes);
    return bytes;
  }

  static Future<void> _validatePng(Uint8List bytes) async {
    if (bytes.length < 33 || bytes.length > 1024 * 1024) {
      throw const FormatException();
    }
    final header = ByteData.sublistView(bytes);
    if (header.getUint32(0) != 0x89504e47 ||
        header.getUint32(4) != 0x0d0a1a0a ||
        header.getUint32(12) != 0x49484452 ||
        header.getUint32(16) > 512 ||
        header.getUint32(20) > 512 ||
        header.getUint32(bytes.length - 8) != 0x49454e44) {
      throw const FormatException();
    }
    try {
      final codec = await ui.instantiateImageCodec(bytes);
      try {
        if (codec.frameCount != 1) throw const FormatException();
        final frame = await codec.getNextFrame();
        frame.image.dispose();
      } finally {
        codec.dispose();
      }
    } catch (_) {
      throw const FormatException('Invalid PNG');
    }
  }
}
