import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pocket_time/game.dart';
import 'package:pocket_time/main.dart';
import 'package:pocket_time/storage.dart';
import 'package:sqlite3/sqlite3.dart' show sqlite3;

import 'battle_fixture.dart';

Game duel(Member user, Member enemy, {int seed = 1}) =>
    Game(0, random: Random(3))
      ..party.add(user)
      ..enemy = enemy
      ..field = BattleField(seed);

Game resume(Game g) {
  final copy = Game.read(g.encode());
  expect(copy.encode(), g.encode());
  return copy;
}

void main() {
  test('Generation IV slots and move metadata are complete', () {
    for (final row in battleSpecies.skip(1)) {
      expect(row.weight, greaterThan(0));
      expect(row.abilities.length, inInclusiveRange(1, 2));
      expect(row.abilities.every((a) => a.label.isNotEmpty), isTrue);
    }
    expect(battler(94, [122]).ability, Ability.levitate);
    expect(battler(279, [55], slot: 1).ability, Ability.keenEye);
    expect(battler(158, [10]).ability, Ability.torrent);
    expect(battler(91, [333], slot: 1).ability, Ability.skillLink);
    for (final move in moveDex.values) {
      expect(move.accuracy, inInclusiveRange(0, 100));
      expect(move.priority, inInclusiveRange(-7, 5));
      expect(move.chance, inInclusiveRange(0, 100));
    }
    expect(moveDex[182]!.priority, 3);
    expect(moveDex[245]!.priority, 1);
    expect(moveDex[433]!.priority, -7);
    expect(moveDex[33]!.accuracy, 95);
    expect(moveDex[86]!.accuracy, 100);
    expect(moveDex[81]!.changes[Stage.speed], -1);
  });

  test(
    'Faster knockout cancels the action and its PP. Priority wins over speed',
    () {
      final slow = battler(143, [10, 98])..damage = 0;
      final fast = battler(65, [10]);
      slow.damage = slow.maxHp - 1;
      final g = duel(slow, fast);
      g.party.add(battler(7, [55]));
      g.attack(0);
      expect(slow.hp, 0);
      expect(slow.moves.pp(10), moveDex[10]!.maxPp);
      expect(g.active, 1);
      expect(g.turn, 2);
      expect(g.party.last.damage, 0);
      slow.heal();
      fast.damage = fast.maxHp - 1;
      final pp = fast.moves.pp(10);
      final second = duel(slow, fast)..attack(1);
      expect(second.enemy, isNull);
      expect(fast.moves.pp(10), pp);
      expect(slow.moves.pp(98), moveDex[98]!.maxPp - 1);
    },
  );

  test(
    'Speed ties, equal priority, misses and critical rolls replay exactly',
    () {
      final leads = <String>{};
      bool miss = false, crit = false;
      for (int seed = 0; seed < 90; seed++) {
        final g = duel(battler(7, [152]), battler(7, [10]), seed: seed);
        final copy = resume(g);
        g.attack(0);
        copy.attack(0);
        expect(copy.encode(), g.encode(), reason: 'seed $seed');
        leads.add(g.field.log.first.split(' ').first);
        if (g.message.contains('빗나감')) {
          miss = true;
          expect(g.enemy!.damage, 0);
          expect(g.party.first.moves.pp(152), moveDex[152]!.maxPp - 1);
        }
        crit |= g.message.contains('급소');
      }
      expect(leads, {'내', '상대'});
      expect(miss && crit, isTrue);
    },
  );

  test('Accuracy stages, immunity, boosted accuracy and multiple hits affect real turns', () {
    final g = duel(battler(25, [28, 104, 84]), battler(27, [10]));
    expect(g.matchup(moveDex[84]!), 0);
    g.attack(0);
    expect(g.field.opponent.stages[Stage.accuracy.index], -1);
    expect(g.hitChance(moveDex[33]!), 95);
    g.field.player.stages[Stage.accuracy.index] = -2;
    expect(g.hitChance(moveDex[33]!), 57);
    expect(g.hitChance(moveDex[396]!), 100);
    final multi = duel(
      battler(91, [333], slot: 1),
      battler(143, [10], level: 70),
    );
    multi.attack(0);
    expect(multi.message, contains('5회'));
    expect(multi.party.first.moves.pp(333), moveDex[333]!.maxPp - 1);
    expect(multi.enemy!.damage, greaterThan(5));
  });

  test('Admission triggers weather and Intimidate once. Pressure costs an extra PP', () {
    final g = Game(1, random: Random(1))
      ..party.add(battler(130, [10], level: 100))
      ..encounter();
    expect(g.field.opponent.stages[0], -1);
    expect(resume(g).field.opponent.stages[0], -1);
    final rain = Game(1)
      ..party.add(battler(382, [55]))
      ..encounter();
    expect(rain.field.weather, Weather.rain);
    expect(rain.field.weatherTurns, -1);
    final pressure = duel(battler(7, [55, 110]), battler(144, [10]));
    pressure.attack(0);
    pressure.attack(1);
    expect(pressure.party.first.moves.pp(55), moveDex[55]!.maxPp - 2);
    expect(pressure.party.first.moves.pp(110), moveDex[110]!.maxPp - 1);
  });

  test(
    'Ability immunity is shared by the card and damage, including absorption',
    () {
      final g = duel(battler(27, [89]), battler(94, [45]));
      expect(g.matchup(moveDex[89]!), 0);
      g.attack(0);
      expect(g.enemy!.damage, 0);
      final absorb = duel(battler(7, [55]), battler(134, [45])..damage = 30);
      expect(absorb.matchup(moveDex[55]!), 0);
      absorb.attack(0);
      expect(absorb.enemy!.damage, lessThan(30));
      final breaker = duel(battler(409, [89]), battler(94, [45]));
      expect(breaker.matchup(moveDex[89]!), 2);
    },
  );

  test(
    'Player and opponent move conditions, choice and PP drive turn results',
    () {
      final g = duel(battler(130, [150]), battler(25, [10, 84]));
      g.attack(0);
      expect(g.enemy!.moves.pp(84), moveDex[84]!.maxPp - 1);
      expect(g.enemy!.moves.pp(10), moveDex[10]!.maxPp);
      final heal = duel(battler(143, [150]), battler(65, [10, 105]));
      heal.enemy!.damage = heal.enemy!.maxHp - 5;
      heal.attack(0);
      expect(heal.enemy!.moves.pp(105), moveDex[105]!.maxPp - 1);
      expect(heal.enemy!.hp, greaterThan(5));
      final sleep = duel(battler(143, [10]), battler(47, [147], level: 50));
      expect(sleep.battleSpeed(true), greaterThan(sleep.battleSpeed(false)));
      sleep.attack(0);
      expect(sleep.party.first.status, Status.sleep);
      expect(sleep.party.first.moves.pp(10), moveDex[10]!.maxPp);
    },
  );

  test('Status damage stops after battle. The center cures persistent ailments even at full HP', () {
    final g = duel(battler(143, [150]), battler(1, [10]));
    g.party.first.status = Status.poison;
    g.attack(0);
    expect(
      g.party.first.damage,
      greaterThanOrEqualTo(g.party.first.maxHp ~/ 8),
    );
    final copy = resume(g)..run();
    final m = copy.party.first;
    final before = m.damage;
    copy.startExploration();
    copy.tick(600);
    expect(m.damage, before);
    expect(m.status, Status.poison);
    m.heal();
    m.status = Status.sleep;
    m.sleepTurns = 3;
    copy.points = 20;
    expect(copy.canHeal, isTrue);
    copy.heal();
    expect(copy.points, 0);
    expect(m.status, Status.healthy);
    expect(m.sleepTurns, 0);
  });

  test('Status immunity, burn, paralysis, freeze and sleep block only their intended actions', () {
    final fire = duel(battler(65, [261]), battler(4, [10]));
    fire.attack(0);
    expect(fire.enemy!.status, Status.healthy);
    final p = duel(battler(25, [86]), battler(143, [10]));
    final speed = p.battleSpeed(true);
    p.attack(0);
    expect(p.battleSpeed(true), speed ~/ 4);
    final iced = duel(
      battler(4, [394])..status = Status.freeze,
      battler(143, [10]),
    );
    iced.attack(0);
    expect(iced.party.first.status, Status.healthy);
    final asleep = duel(
      battler(143, [10])
        ..status = Status.sleep
        ..sleepTurns = 1,
      battler(7, [10]),
    );
    asleep.attack(0);
    expect(asleep.party.first.moves.pp(10), moveDex[10]!.maxPp);
    final next = resume(asleep)..attack(0);
    expect(next.party.first.status, Status.healthy);
    expect(next.party.first.moves.pp(10), moveDex[10]!.maxPp - 1);
    int hit(Status status) {
      final g = duel(battler(143, [10])..status = status, battler(7, [10]));
      g.attack(0);
      return g.enemy!.damage;
    }

    expect(hit(Status.burn), hit(Status.healthy) ~/ 2);
  });

  test(
    'Stat caps, reflection, switching and expiring weather survive saves',
    () {
      final g = duel(
        battler(143, [14, 240, 115, 150], level: 85),
        battler(7, [10], level: 10),
      );
      g.party.add(battler(25, [150], level: 80));
      for (int i = 0; i < 5; i++) {
        g.attack(0);
      }
      expect(g.field.player.stages.first, 6);
      g.attack(1);
      g.attack(2);
      final copy = resume(g);
      expect(copy.field.weatherTurns, 3);
      expect(copy.field.player.team[Effect.reflect], 4);
      copy.switchTo(1);
      expect(copy.field.player.stages.first, 0);
      expect(copy.field.player.team[Effect.reflect], 3);
      expect(copy.party.last.damage, greaterThan(0));
      copy.attack(0);
      copy.attack(0);
      expect(copy.field.weather, Weather.clear);
      copy.attack(0);
      expect(copy.field.player.team.has(Effect.reflect), isFalse);
    },
  );

  test('Trick Room reverses speed while priority still wins. Rain boosts water attacks', () {
    final g = duel(battler(143, [433, 10]), battler(65, [10]));
    g.attack(0);
    expect(g.field.log.first, startsWith('상대'));
    final next = resume(g)..attack(1);
    expect(next.field.log.first, startsWith('내'));
    expect(next.field.global[Effect.room], 3);
    int damage(Weather w, {bool screen = false}) {
      final d = duel(battler(7, [55]), battler(143, [10]));
      d.field.weather = w;
      if (screen) d.field.opponent.team[Effect.screen] = 5;
      d.attack(0);
      return d.enemy!.damage;
    }

    expect(damage(Weather.rain), greaterThan(damage(Weather.clear)));
    expect(damage(Weather.sun), lessThan(damage(Weather.clear)));
    expect(
      damage(Weather.clear, screen: true),
      lessThan(damage(Weather.clear)),
    );
  });

  test(
    'Prepared attack and recharge each resume once without spending PP again',
    () {
      final g = duel(battler(25, [91]), battler(143, [10]))..attack(0);
      expect(g.forcedMove?.id, 91);
      expect(g.party.first.damage, 0);
      final charged = resume(g);
      final before = charged.encode();
      charged.attack(0);
      charged.toss(0);
      charged.useStruggle();
      expect(charged.encode(), before);
      charged.continueTurn();
      expect(charged.enemy!.damage, greaterThan(0));
      expect(charged.forcedMove, isNull);
      expect(charged.party.first.moves.pp(91), moveDex[91]!.maxPp - 1);
      final attack = duel(battler(7, [63]), battler(143, [10]))..attack(0);
      expect(attack.resting, isTrue);
      final rested = resume(attack)..continueTurn();
      expect(rested.turn, 3);
      expect(rested.resting, isFalse);
      expect(rested.party.first.moves.pp(63), moveDex[63]!.maxPp - 1);
    },
  );

  test('V4 in-progress battle gains stable abilities with no entry replay, no PP loss or fee', () {
    final old = Game(1)
      ..party.add(battler(130, [10]))
      ..tickets = 4
      ..free = false
      ..encounter();
    final json = jsonDecode(old.encode())
      ..['version'] = 4
      ..remove('field');
    for (final m in [json['party'].first, json['enemy']]) {
      m.remove('status');
      m.remove('sleepTurns');
      m.remove('abilitySlot');
    }
    final g = Game.read(jsonEncode(json));
    expect(g.turn, old.turn);
    expect(g.tickets, 3);
    expect(g.field.opponent.stages.first, 0);
    expect(g.party.first.status, Status.healthy);
    expect(g.party.first.moves.remaining, old.party.first.moves.remaining);
    final next = resume(g);
    expect(next.enemy!.ability, g.enemy!.ability);
    expect(next.field.seed, g.field.seed);
  });

  test('All level-up moves can resolve or be declined without corrupting a saved turn', () {
    for (final move in moveDex.values.where((m) => m != struggle)) {
      final g = duel(battler(25, [move.id]), battler(143, [10]));
      g.attack(0);
      if (g.lockedTurn && g.enemy != null) g.continueTurn();
      if (g.enemy != null) {
        expect(
          g.enemy!.hp,
          inInclusiveRange(1, g.enemy!.maxHp),
          reason: move.name,
        );
        resume(g);
      }
      expect(g.party.first.moves.pp(move.id), inInclusiveRange(0, move.maxPp));
    }
  });

  test('Delayed hits and locked attacks survive a save without repeating PP or damage', () {
    final g = duel(battler(65, [248, 150]), battler(143, [10], level: 28));
    g.attack(0);
    expect(g.field.opponent.team[Effect.delayed], 2);
    expect(g.enemy!.damage, 0);
    final next = resume(g)..attack(1);
    expect(next.enemy!.damage, 0);
    final hit = resume(next)..attack(1);
    expect(hit.enemy!.damage, greaterThan(0));
    expect(hit.field.opponent.team.has(Effect.delayed), isFalse);
    final rampage = duel(
      battler(147, [200], level: 35),
      battler(143, [45], level: 44),
    )..attack(0);
    expect(rampage.forcedMove?.id, 200);
    final a = resume(rampage)..continueTurn();
    if (a.lockedTurn) a.continueTurn();
    expect(a.party.single.moves.pp(200), moveDex[200]!.maxPp - 1);
    expect(a.field.player.active.has(Effect.confusion), isTrue);
  });

  test('A failed capture and a forced replacement each consume one turn', () {
    final g = duel(
      battler(129, [150], level: 10),
      battler(144, [63], level: 65),
    );
    g.party.add(battler(7, [10], level: 100));
    g.field.opponent.copied = Ability.noGuard;
    g.party.first.damage = g.party.first.maxHp - 1;
    final copy = resume(g);
    g.toss(0);
    copy.toss(0);
    expect(g.encode(), copy.encode());
    expect(g.balls.first, 4);
    expect(g.turn, 2);
    expect(g.active, 1);
    expect(g.party.last.damage, 0);
    expect(g.field.opponent.active[Effect.recharge], 1);
    final next = resume(g)..attack(0);
    expect(next.field.opponent.active.has(Effect.recharge), isFalse);
    expect(next.party.last.damage, 0);
    expect(next.balls.first, 4);
  });

  test(
    'Every species can play multiple turns with a real opponent and reload',
    () {
      for (int id = 1; id <= speciesCount; id++) {
        final rng = Random(id);
        final g = Game(0, random: rng)
          ..party.add(Member.roll(id, rng, level: 50));
        g.party.add(Member.roll(7, rng, level: 50));
        g.enemy = Member.roll(494 - id, rng, level: 50);
        g.field = BattleField(id);
        for (int i = 0; i < 5 && g.enemy != null; i++) {
          final before = g.turn;
          if (g.lockedTurn) {
            g.continueTurn();
          } else if (g.needsStruggle) {
            g.useStruggle();
          } else {
            final set = g.party[g.active].moves;
            final slots = [
              for (int n = 0; n < set.length; n++)
                if (g.canUse(set[n])) n,
            ];
            g.attack(slots[rng.nextInt(slots.length)]);
          }
          if (g.enemy != null) {
            expect(g.turn, before + 1, reason: 'species $id');
            expect(g.party[g.active].hp, greaterThan(0));
            expect(g.enemy!.hp, greaterThan(0));
          }
        }
        resume(g);
      }
    },
  );

  testWidgets(
    'Turn details, weather and continuing a charged move fit the desktop display',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(430, 670);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final lib = Library(sqlite3.openInMemory());
      addTearDown(lib.db.dispose);
      final g = duel(battler(25, [240, 91, 86, 98]), battler(143, [10]))
        ..last = nowSeconds();
      await tester.pumpWidget(PocketTime(lib, g));
      await tester.pumpAndSettle();
      Future<void> tap(String title) async {
        await tester.tap(find.text(title).first);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: title);
      }

      await tap('비바라기');
      final saved = lib.saved;
      await tap('비 4턴');
      expect(find.text('지난 턴 기록'), findsOneWidget);
      expect(find.text('정전기'), findsOneWidget);
      await tap('돌아가기');
      expect(lib.saved, saved);
      await tap('구멍파기');
      expect(Game.read(lib.saved!).forcedMove?.id, 91);
      await tap('기술 이어가기');
      expect(Game.read(lib.saved!).turn, 4);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
