import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_time/art.dart';
import 'package:pocket_time/game.dart';
import 'package:pocket_time/main.dart';
import 'package:pocket_time/pixel_art.dart';
import 'package:pocket_time/storage.dart';
import 'package:sqlite3/sqlite3.dart' show sqlite3;

import 'battle_fixture.dart';

void main() {
  late Library lib;
  late Game game;
  setUp(() {
    lib = Library(sqlite3.openInMemory());
    addTearDown(lib.db.dispose);
    game = Game(nowSeconds())
      ..start(1, 2)
      ..points = 55;
  });

  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(PocketTime(lib, game));
    await tester.pumpAndSettle();
    await tester.tap(find.text('센터'));
    await tester.pumpAndSettle();
    expect(find.image(const AssetImage('assets/center.png')), findsOneWidget);
    expect(tester.takeException(), isNull);
  }

  testWidgets('The PC on the map and its shortcut return to the same center', (
    tester,
  ) async {
    game.party.add(battler(25, [33])..damage = 1);
    await open(tester);
    expect(tester.widget<Portrait>(find.byType(Portrait)).id, 158);
    for (final pc in [find.byTooltip('PC 보관함 열기'), find.text('PC 보관함')]) {
      await tester.tap(pc);
      await tester.pumpAndSettle();
      expect(find.text('보관함  0마리'), findsOneWidget);
      await tester.tap(find.text('돌아가기'));
      await tester.pumpAndSettle();
      expect(find.text('PC 보관함'), findsOneWidget);
      expect(game.points, 55);
      expect(game.party.last.hurt, isTrue);
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'Healing saves before playback and loads one ball per party member',
    (tester) async {
      game.party.first.damage = game.party.first.maxHp;
      for (final id in [10, 16, 19, 25, 133]) {
        game.party.add(battler(id, [33])..status = Status.poison);
      }
      await open(tester);
      await tester.tap(find.text('회복하기  ·  20 pt'));
      await tester.pump();
      expect(find.text('회복 중…'), findsOneWidget);
      final saved = Game.read(lib.saved!);
      expect(saved.points, 35);
      expect(saved.party.any((m) => m.hurt), isFalse);
      await tester.pump(const Duration(milliseconds: 240));
      final tray = find.descendant(
        of: find.byType(AspectRatio),
        matching: find.byType(BallIcon),
      );
      expect(tray, findsNWidgets(2));
      await tester.pump(const Duration(milliseconds: 700));
      expect(tray, findsNWidgets(6));
      await tester.tap(find.text('회복 중…'));
      await tester.pumpAndSettle();
      expect(find.text('회복 완료!'), findsOneWidget);
      expect(tray, findsNothing);
      expect(find.byType(Portrait), findsOneWidget);
      expect(game.points, 35);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('Changing tabs during treatment never repeats the payment', (
    tester,
  ) async {
    game.party.first.damage = 1;
    await open(tester);
    await tester.tap(find.text('회복하기  ·  20 pt'));
    await tester.pump();
    await tester.tap(find.text('홈'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('센터'));
    await tester.pumpAndSettle();
    expect(find.text('모두 건강해!'), findsOneWidget);
    expect(find.text('회복 중…'), findsNothing);
    expect(Game.read(lib.saved!).points, 35);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Insufficient points, emergency treatment and reduced motion', (
    tester,
  ) async {
    final dispatcher = tester.binding.platformDispatcher;
    dispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
    addTearDown(dispatcher.clearAccessibilityFeaturesTestValue);
    game.points = 3;
    game.party.first.damage = 2;
    await open(tester);
    await tester.tap(find.text('포인트 부족  ·  20 pt'));
    await tester.pumpAndSettle();
    expect(game.party.first.hurt, isTrue);
    await tester.tap(find.text('홈'));
    await tester.pumpAndSettle();
    game.party.first.damage = game.party.first.maxHp;
    await tester.tap(find.text('센터'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('무료 긴급 치료'));
    await tester.pump();
    expect(find.text('회복 완료!'), findsOneWidget);
    expect(game.points, 3);
    expect(game.wiped, isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('The center cannot heal during an encounter', (tester) async {
    game.encounter();
    game.party.first.damage = 1;
    await open(tester);
    await tester.tap(find.text('배틀 중에는 치료할 수 없어'));
    await tester.pumpAndSettle();
    expect(game.enemy, isNotNull);
    expect(game.points, 55);
    expect(game.party.first.damage, 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
