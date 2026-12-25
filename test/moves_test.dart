import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pocket_time/catalog.dart';
import 'package:pocket_time/game.dart';
import 'package:pocket_time/main.dart';
import 'package:pocket_time/storage.dart';
import 'package:sqlite3/sqlite3.dart' show sqlite3;

import 'battle_fixture.dart';

Member mon(int id, [int level = 1]) =>
    Member(id, false, (level - 1) * Member.levelCost, List.filled(6, 15));

List<int> ids(Member m) => m.moves.equipped.map((v) => v.id).toList();

void main() {
  test('Platinum records cover every species and every permitted move', () {
    expect(learnsets, hasLength(494));
    final seen = <int>{};
    var lessons = 0;
    for (int i = 1; i <= 493; i++) {
      expect(typeChart.keys, containsAll(catalog[i].types.split(' · ')));
      final schedule = learnsets[i];
      expect(schedule.first.$1, 1);
      final learned = <int>{};
      var previous = 1;
      final m = mon(i);
      for (final (level, id) in schedule) {
        expect(level, inInclusiveRange(previous, 100));
        expect(learned.add(id), isTrue);
        final move = moveDex[id]!;
        expect(move.name, isNotEmpty);
        expect(move.maxPp, greaterThan(0));
        if (move.damaging) {
          expect(typeChart.containsKey(move.typeFor(m)), isTrue);
          expect(move.powerFor(m, m), greaterThan(0));
        }
        m.earn((level - previous) * Member.levelCost);
        expect(m.moves.pp(id), move.maxPp);
        previous = level;
        seen.add(id);
        lessons++;
      }
      expect(m.moves.length, min(4, learned.length));
      expect(ids(m).toSet().length, m.moves.length);
      expect(m.moves.remaining, m.moves.capacity);
      expect(learned, {...ids(m), ...m.moves.reserve.map((v) => v.id)});
    }
    expect(seen, hasLength(448));
    expect(lessons, 6239);
    expect(moveDex[33]!.power, 35);
    expect(moveDex[53]!.power, 95);
    expect(moveDex[105]!.maxPp, 10);
    expect(moveDex[204]!.type, '노말');
    expect(moveDex[22]!.maxPp, 15);
  });

  test('Dual typing, immunity, Gen IV steel and IV-dependent Hidden Power', () {
    expect(typeChart.length, 17);
    expect(catalog[35].types, '노말');
    expect(catalog[468].types, '노말 · 비행');
    expect(typeEffectiveness('바위', 6), 4);
    expect(typeEffectiveness('풀', 6), 0.25);
    expect(typeEffectiveness('전기', 130), 4);
    expect(typeEffectiveness('전기', 195), 0);
    expect(typeEffectiveness('독', 81), 0);
    expect(typeEffectiveness('고스트', 303), 0.5);
    expect(typeEffectiveness('악', 303), 0.5);
    expect(typeEffectiveness('불꽃', 130), 0.5);
    final hidden = moveDex[237]!, m = mon(201);
    expect(hidden.typeFor(m), '악');
    expect(hidden.powerFor(m), 70);
    m.iv.fillRange(0, 6, 0);
    expect(hidden.typeFor(m), '격투');
    expect(hidden.powerFor(m), 30);
  });

  test('Both sides lose PP on immunity and resume on the same turn', () {
    final m = mon(143), foe = battler(92, [122], level: 1);
    final g = Game(0)
      ..party.add(m)
      ..enemy = foe;
    g.attack(0);
    expect(foe.damage, 0);
    expect(m.damage, 0);
    expect(g.turn, 2);
    expect(g.message, contains('무효'));
    expect(m.moves.pp(33), 34);
    expect(foe.moves.pp(122), moveDex[122]!.maxPp - 1);
    final restored = Game.read(g.encode());
    expect(restored.encode(), g.encode());
    restored.attack(0);
    expect(restored.party.single.moves.pp(33), 33);
    expect(restored.enemy!.moves.pp(122), moveDex[122]!.maxPp - 2);
  });

  test(
    'Actual damage combines the IV stat formula with STAB and dual types',
    () {
      final user = mon(25, 10), foe = battler(130, [43], level: 60);
      final g = Game(0, random: Random(123))
        ..party.add(user)
        ..enemy = foe;
      final base =
          (6 *
              40 *
              user.stat(Stat.spAttack) ~/
              foe.stat(Stat.spDefense) ~/
              50) +
          2;
      final rolls = Random(g.field.seed);
      expect(rolls.nextInt(48), greaterThanOrEqualTo(3));
      final roll = base * (85 + rolls.nextInt(16)) ~/ 100;
      g.attack(0);
      expect(foe.damage, (roll * 3 ~/ 2) * 4);
      expect(user.moves.pp(84), moveDex[84]!.maxPp - 1);
    },
  );

  test('Exploration crosses several levels without overwriting full slots', () {
    final m = mon(1, 6), g = Game(0)..party.add(m);
    final stored = mon(7);
    g.box.add(stored);
    g.adjustFocus(95);
    for (int i = 1; i <= 5; i++) {
      g.startExploration();
      g.tick(i * 7200);
      g.acknowledgeExploration();
    }
    expect(m.level, 13);
    expect(ids(m), [33, 45, 73, 22]);
    expect(m.moves.hasNew, isTrue);
    expect(m.moves.reserve.map((v) => v.id), [77, 79]);
    expect(g.replaceMove(m, 2, 36), isFalse);
    expect(g.replaceMove(m, 1, 22), isFalse);
    expect(g.replaceMove(m, 4, 79), isFalse);
    expect(g.replaceMove(stored, 0, 79), isFalse);
    expect(ids(stored), [33]);
    final restored = Game.read(g.encode());
    expect(restored.party.first.moves.hasNew, isTrue);
    expect(restored.replaceMove(restored.party.first, 1, 79), isTrue);
    expect(ids(restored.party.first), [33, 79, 73, 22]);
  });

  test(
    'Battle XP unlocks a lesson, switching preserves PP even across evolution',
    () {
      final m = mon(1)..earn(Member.levelCost * 2 - 360);
      final foe = mon(19);
      foe.damage = foe.maxHp - 1;
      final g = Game(0)
        ..party.add(m)
        ..enemy = foe;
      g.attack(0);
      expect(m.level, 3);
      expect(ids(m), [33, 45]);
      expect(m.moves.pp(33), 34);
      m.earn(13 * Member.levelCost);
      g.enemy = mon(1);
      expect(g.replaceMove(m, 0, 77), isFalse);
      g.run();
      expect(g.replaceMove(m, 0, 77), isTrue);
      final restored = Game.read(g.encode());
      final next = restored.party.single;
      expect(next.hurt, isTrue);
      expect(restored.evolve(next), isTrue);
      expect(ids(next), [77, 45, 73, 22]);
      expect(restored.replaceMove(next, 0, 33), isTrue);
      expect(next.moves.pp(33), 34);
      expect(restored.replaceMove(next, 0, 77), isTrue);
      restored.points = 20;
      restored.heal();
      expect(next.moves.pp(33), 35);
      expect(next.moves.remaining, next.moves.capacity);
      expect(next.hurt, isFalse);
    },
  );

  test('All seven move evolutions need an active lesson, not just a level', () {
    var count = 0;
    for (final entry in evolutions.entries) {
      for (final route in entry.value) {
        final required = route.move;
        if (required == null) continue;
        count++;
        final m = mon(entry.key, 100);
        final g = Game(0)..party.add(m);
        expect(learnsets[m.id], contains((route.learnAt!, required)));
        if (!m.moves.knows(required)) {
          expect(g.replaceMove(m, 0, required), isTrue);
        }
        expect(g.canEvolve(m, route), isTrue);
        final index = ids(m).indexOf(required);
        expect(g.replaceMove(m, index, m.moves.reserve.first.id), isTrue);
        expect(g.evolve(m), isFalse);
        expect(g.replaceMove(m, index, required), isTrue);
        expect(g.evolve(m), isTrue);
        expect(m.moves.knows(required), isTrue);
      }
    }
    expect(count, 7);
  });

  test('Struggle is neutral with recoil, zero PP never spends a turn', () {
    final m = mon(143, 1), foe = battler(92, [122], level: 1);
    final g = Game(0)
      ..party.add(m)
      ..enemy = foe;
    g.useStruggle();
    expect(g.turn, 1);
    for (int i = 0; i < 35; i++) {
      foe.heal();
      g.attack(0);
    }
    expect(m.moves.pp(33), 0);
    expect(m.moves.needsStruggle, isTrue);
    final before = g.encode();
    g.attack(0);
    g.attack(-1);
    g.attack(4);
    expect(g.encode(), before);
    g.useStruggle();
    expect(foe.damage, greaterThan(0));
    expect(m.damage, m.maxHp ~/ 4);
    expect(m.moves.pp(33), 0);
    expect(mon(129).moves.needsStruggle, isTrue);
  });

  test('False Swipe leaves 1 HP and Protect blocks one counter', () {
    final user = mon(123, 13), foe = mon(19);
    final g = Game(0)
      ..party.add(user)
      ..enemy = foe;
    g.attack(ids(user).indexOf(206));
    expect(foe.hp, 1);
    g.attack(ids(user).indexOf(206));
    expect(foe.hp, 1);
    final turtle = mon(7, 22);
    g.party[0] = turtle;
    g.attack(ids(turtle).indexOf(182));
    expect(turtle.damage, 0);
    expect(turtle.moves.pp(182), moveDex[182]!.maxPp - 1);
  });

  test('V3 migrates slot PP once, including the box, opponent and retries', () {
    final g = Game(0)
      ..party.add(mon(1, 9))
      ..box.add(mon(4, 10))
      ..enemy = mon(6, 70);
    g.fixed[144] = mon(144, 65);
    final data = jsonDecode(g.encode());
    data['version'] = 3;
    for (final row in [
      data['party'][0],
      data['box'][0],
      data['enemy'],
      data['fixed'][0],
    ]) {
      row.remove('moves');
      row['pp'] = [0, 12, 15, 5];
    }
    final result = Game.read(jsonEncode(data));
    for (final m in [
      result.party.single,
      result.box.single,
      result.enemy!,
      result.fixed[144]!,
    ]) {
      expect(m.moves.pp(m.moves[0].id), 0);
      expect(m.moves.pp(m.moves[1].id), (m.moves[1].maxPp * 12 / 25).ceil());
      expect(m.moves.pp(m.moves[2].id), m.moves[2].maxPp);
    }
    expect(jsonDecode(result.encode())['version'], 7);
    expect(Game.read(result.encode()).encode(), result.encode());
  });

  testWidgets('Swap, cancel, confirm, save and see matchup at 430x670', (
    tester,
  ) async {
    final lib = Library(sqlite3.openInMemory());
    addTearDown(lib.db.dispose);
    final m = mon(1, 9)..earn(4 * Member.levelCost);
    final g = Game(nowSeconds())..party.add(m);
    await tester.pumpWidget(PocketTime(lib, g));
    await tester.pumpAndSettle();
    Future<void> tap(String title) async {
      await tester.tap(find.text(title).first);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: title);
    }

    await tap('파티');
    await tap('이상해씨');
    await tap('새 기술');
    await tap('수면가루');
    await tap('울음소리');
    await tap('취소');
    expect(ids(m), [33, 45, 73, 22]);
    await tap('수면가루');
    await tap('울음소리');
    await tap('교체 확정');
    expect(ids(Game.read(lib.saved!).party.first), [33, 79, 73, 22]);
    await tap('돌아가기');
    g.enemy = mon(112, 16);
    await tap('배틀');
    expect(find.text('×4'), findsOneWidget);
    await tap('덩굴채찍');
    expect(g.enemy!.damage, greaterThan(0));
    expect(find.text('PP 14/15'), findsOneWidget);
    await tap('파티');
    await tap('이상해씨');
    await tap('기술 관리');
    expect(find.text('배틀을 마치면 기술을 교체할 수 있어.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
