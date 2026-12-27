import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pocket_time/game.dart';
import 'package:pocket_time/main.dart';
import 'package:pocket_time/shell.dart';
import 'package:pocket_time/sparkles.dart';
import 'package:pocket_time/storage.dart';
import 'package:sqlite3/sqlite3.dart' show sqlite3;

class _ShinyRoll implements Random {
  _ShinyRoll([this.value = 0]);

  final int value;
  int draws = 0;

  @override
  int nextInt(int max) {
    if (max != 256) return 0;
    draws++;
    return value;
  }

  @override
  double nextDouble() => 0;
  @override
  bool nextBool() => true;
}

void main() {
  Library library() {
    final lib = Library(sqlite3.openInMemory());
    addTearDown(lib.db.dispose);
    return lib;
  }

  Iterable<StarBurst> bursts(WidgetTester tester) => tester
      .widgetList<CustomPaint>(find.byType(CustomPaint))
      .map((item) => item.painter)
      .whereType<StarBurst>();

  test('Each starter has one shiny outcome in 256 on a new game', () {
    for (var region = 0; region < regions.length; region++) {
      for (var choice = 0; choice < 3; choice++) {
        var shinies = 0;
        for (var roll = 0; roll < 256; roll++) {
          final rng = _ShinyRoll(roll);
          final game = Game(0, random: rng)..start(region, choice);
          if (game.party.single.shiny) shinies++;
          expect(rng.draws, 1);
        }
        expect(shinies, 1);
      }
    }
  });

  testWidgets('Choosing a shiny starter registers and saves it once', (
    tester,
  ) async {
    final lib = library();
    final rng = _ShinyRoll();
    final game = Game(nowSeconds(), random: rng);
    await tester.pumpWidget(PocketTime(lib, game));
    await tester.pumpAndSettle();
    await tester.tap(find.text('성도'));
    await tester.pumpAndSettle();
    expect(rng.draws, 0);
    await tester.tap(find.text('리아코'));
    await tester.pumpAndSettle();
    expect(find.text('☆ 리아코'), findsOneWidget);
    game.start(0, 0);
    expect(rng.draws, 1);
    final restored = Game.read(lib.saved!);
    expect(restored.party.single.id, 158);
    expect(restored.party.single.shiny, isTrue);
    expect(restored.caught, {158});
    expect(restored.seenShiny, {158});
    expect(restored.caughtShiny, {158});
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Shell defaults safely and every choice survives a restart', (
    tester,
  ) async {
    final lib = library()..shellName = 'obsolete';
    final game = Game(nowSeconds())..start(0, 0);
    Future<Shell> open() async {
      await tester.pumpWidget(PocketTime(lib, game));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('설정 열기'));
      await tester.pumpAndSettle();
      return tester.widget<ShellPicker>(find.byType(ShellPicker)).selected;
    }

    expect(await open(), Shell.charcoal);
    for (final choice in Shell.values) {
      await tester.tap(find.byTooltip(choice.labelText));
      await tester.pumpAndSettle();
      expect(lib.shellName, choice.name);
      await tester.pumpWidget(const SizedBox.shrink());
      expect(await open(), choice);
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('A new shiny encounter glints once and resuming keeps it still', (
    tester,
  ) async {
    final lib = library();
    final game = Game(nowSeconds(), random: _ShinyRoll())..start(0, 0);
    await tester.pumpWidget(PocketTime(lib, game));
    await tester.pumpAndSettle();
    await tester.tap(find.text('배틀'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('첫 야생 조우  ·  무료'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(game.enemy!.shiny, isTrue);
    final animation = bursts(tester).single.animation;
    expect(animation.value, inExclusiveRange(0, 1));
    await tester.pump(const Duration(milliseconds: 800));
    expect(animation.isCompleted, isTrue);
    await tester.tap(find.text('몸통박치기'));
    await tester.pump();
    expect(animation.isCompleted, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(PocketTime(lib, Game.read(lib.saved!)));
    await tester.pump(const Duration(milliseconds: 400));
    expect(bursts(tester).single.animation.value, 0);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Preview can replay a burst without changing the collection', (
    tester,
  ) async {
    final lib = library();
    final game = Game(nowSeconds(), random: _ShinyRoll(1))..start(0, 0);
    await tester.pumpWidget(PocketTime(lib, game));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('설정 열기'));
    await tester.pumpAndSettle();
    for (final title in ['도트 관리', '배틀 미리보기']) {
      await tester.tap(find.text(title));
      await tester.pumpAndSettle();
    }
    expect(bursts(tester), isEmpty);
    for (int i = 0; i < 2; i++) {
      await tester.tap(find.text('이로치'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(bursts(tester).single.animation.value, inExclusiveRange(0, 1));
      await tester.pumpAndSettle();
    }
    expect(game.seenShiny, isEmpty);
    await tester.tap(find.text('일반'));
    await tester.pumpAndSettle();
    expect(bursts(tester), isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
