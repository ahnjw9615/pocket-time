import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_time/game.dart';
import 'package:pocket_time/main.dart';
import 'package:pocket_time/storage.dart';
import 'package:sqlite3/sqlite3.dart' show sqlite3;

import 'battle_fixture.dart';

Game battle() => Game(nowSeconds())
  ..party.add(battler(143, [82, 98]))
  ..enemy = battler(6, [82])
  ..field = BattleField(1);

void main() {
  test('Recording preserves speed order, damage, RNG and save contents', () {
    final g = battle();
    final direct = Game.read(g.encode())..attack(0);
    final steps = g.recordTurn(() => g.attack(0));
    expect(g.encode(), direct.encode());
    expect(steps.map((s) => s.player), [false, true]);
    expect(steps.map((s) => s.move?.id), [82, 82]);
    final first = steps.first;
    expect(first.before.player.hp - first.after.player.hp, 40);
    expect(first.after.opponent.hp, first.before.opponent.hp);
    expect(steps.last.before, same(first.after));
    expect(steps.last.after.opponent.hp, first.after.opponent.hp - 40);
    g.party.first.heal();
    expect(first.after.player.hp, first.before.player.hp - 40);
  });

  test(
    'A priority KO is visible after the encounter ends, without a reply',
    () {
      final g = battle();
      final foe = g.enemy!;
      foe.damage = foe.maxHp - 1;
      final steps = g.recordTurn(() => g.attack(1));
      expect(g.enemy, isNull);
      expect(steps.single.player, isTrue);
      expect(steps.single.move?.id, 98);
      expect(steps.single.before.opponent.hp, 1);
      expect(steps.single.after.opponent.hp, 0);
      expect(foe.moves.pp(82), moveDex[82]!.maxPp);
    },
  );

  test('A replacement enters at its own HP and does not inherit an action', () {
    final g = battle();
    final slow = g.party.first;
    slow.damage = slow.maxHp - 1;
    final backup = battler(7, [55])..damage = 10;
    g.party.add(backup);
    final steps = g.recordTurn(() => g.attack(0));
    expect(steps.map((s) => s.kind), [
      BattleStepKind.action,
      BattleStepKind.entry,
    ]);
    expect(steps.first.after.player.hp, 0);
    expect(steps.last.after.player.id, 7);
    expect(steps.last.after.player.hp, backup.maxHp - 10);
    expect(slow.moves.pp(82), moveDex[82]!.maxPp);
  });

  test('Voluntary switch, counterattack and residual damage are separate', () {
    final g = battle();
    final backup = battler(9, [55])..status = Status.poison;
    g.party.add(backup);
    final steps = g.recordTurn(() => g.switchTo(1));
    expect(steps.map((s) => s.kind), [
      BattleStepKind.entry,
      BattleStepKind.action,
      BattleStepKind.residual,
    ]);
    expect(steps.map((s) => s.player), [true, false, true]);
    expect(steps[1].before.player.id, 9);
    expect(steps[1].after.player.hp, backup.maxHp - 40);
    expect(steps.last.after.player.hp, lessThan(backup.maxHp - 40));
  });

  Future<Library> open(WidgetTester tester, Game g) async {
    final lib = Library(sqlite3.openInMemory());
    addTearDown(lib.db.dispose);
    await tester.pumpWidget(PocketTime(lib, g));
    await tester.pumpAndSettle();
    return lib;
  }

  double bar(WidgetTester tester, String which) => tester
      .widget<FractionallySizedBox>(find.byKey(ValueKey('$which-health')))
      .widthFactor!;

  testWidgets('Two HP bars drain in order while the whole turn is saved once', (
    tester,
  ) async {
    final g = battle();
    final lib = await open(tester, g);
    final button = find.text('용의분노');
    await tester.tap(button);
    await tester.tap(button);
    await tester.pump();
    expect(g.turn, 2);
    final saved = Game.read(lib.saved!);
    expect(saved.turn, 2);
    expect(saved.party.first.damage, 40);
    expect(saved.enemy!.damage, 40);
    expect(saved.party.first.moves.pp(82), moveDex[82]!.maxPp - 1);
    final p = g.party.first, o = g.enemy!;
    final playerEnd = p.hp / p.maxHp, opponentEnd = o.hp / o.maxHp;
    expect(bar(tester, 'player'), 1);
    expect(bar(tester, 'opponent'), 1);
    await tester.pump(const Duration(milliseconds: 520));
    expect(bar(tester, 'player'), inExclusiveRange(playerEnd, 1.0));
    expect(bar(tester, 'opponent'), 1);
    await tester.pump(const Duration(milliseconds: 1050));
    expect(bar(tester, 'player'), closeTo(playerEnd, 1e-6));
    expect(bar(tester, 'opponent'), inExclusiveRange(opponentEnd, 1.0));
    await tester.pumpAndSettle();
    expect(bar(tester, 'opponent'), closeTo(opponentEnd, 1e-6));
    expect(find.text('건너뛰기'), findsNothing);
    expect(g.turn, 2);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Skipping and reopening mid-turn never replay the command', (
    tester,
  ) async {
    final g = battle();
    final lib = await open(tester, g);
    await tester.tap(find.text('전광석화'));
    await tester.pump();
    await tester.tap(find.text('건너뛰기'));
    await tester.pumpAndSettle();
    expect(g.turn, 2);
    expect(g.party.first.damage, 40);
    await tester.tap(find.text('용의분노'));
    await tester.pump();
    await tester.pumpWidget(const SizedBox.shrink());
    final restored = Game.read(lib.saved!);
    await tester.pumpWidget(PocketTime(lib, restored));
    await tester.pumpAndSettle();
    expect(find.text('건너뛰기'), findsNothing);
    expect(restored.turn, 3);
    expect(restored.party.first.damage, 80);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Reduced motion applies the same turn immediately', (
    tester,
  ) async {
    final dispatcher = tester.binding.platformDispatcher;
    dispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
    addTearDown(dispatcher.clearAccessibilityFeaturesTestValue);
    final g = battle();
    await open(tester, g);
    await tester.tap(find.text('용의분노'));
    await tester.pump();
    expect(find.text('건너뛰기'), findsNothing);
    expect(g.turn, 2);
    expect(bar(tester, 'player'), lessThan(1));
    expect(bar(tester, 'opponent'), lessThan(1));
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
