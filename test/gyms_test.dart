import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pocket_time/game.dart';
import 'package:pocket_time/main.dart';
import 'package:pocket_time/stat_data.dart';
import 'package:pocket_time/storage.dart';
import 'package:sqlite3/sqlite3.dart' show sqlite3;

import 'battle_fixture.dart';

Game fresh([int seed = 4]) => Game(0, random: Random(seed))
  ..party.addAll([
    battler(493, [245, 425, 55, 150], level: 100),
    battler(158, [10, 55, 45, 150], level: 30),
    battler(7, [55, 33, 110, 150], level: 40),
    battler(25, [84, 98, 86, 45], level: 50),
  ]);

Game resume(Game game) {
  final data = game.encode();
  final copy = Game.read(data);
  expect(copy.encode(), data);
  return copy;
}

void sweep(Game g) {
  // The battle engine still resolves priorities, damage and each replacement.
  // Isolate the reward and unlock rules by keeping each target at 1 HP.
  for (int i = 0; i < 16 && g.enemy != null; i++) {
    g.enemy!.damage = g.enemy!.maxHp - 1;
    g.attack(g.matchup(g.party.first.moves[0]) == 0 ? 1 : 0);
  }
  expect(
    g.enemy,
    isNull,
    reason: '${g.match?.leader.name} ${g.message} ${g.field.log}',
  );
  expect(g.gymResult!.outcome, GymOutcome.victory);
}

void main() {
  test('All 32 first-challenge rosters match the published team guide', () {
    final guide = File('docs/GYMS.md').readAsLinesSync();
    int count = 0, moves = 0;
    for (final gym in gyms) {
      final number = (gym.id + 1).toString().padLeft(2, '0');
      final summary = guide.singleWhere((l) => l.startsWith('| $number |'));
      expect(summary, contains('| ${gym.city} | [${gym.name}]'));
      expect(
        summary,
        contains(
          '| ${gym.type} | ${gym.badge}배지 | ${gym.capacity} | ${gym.cap} |',
        ),
      );
      final rows = guide.where((l) => l.startsWith('| ${gym.name} |'));
      final expected = <String>[];
      for (final rival in gym.team) {
        final m = rival.create();
        final gender = switch (m.female) {
          null => '',
          true => '♀',
          false => '♂',
        };
        final names = m.moves.equipped.map((move) => move.name).join(' · ');
        expected.add(
          '| ${gym.name} | ${m.name}$gender | ${m.level} | ${m.ability.label} | ${rival.item?.label ?? '—'} | $names |',
        );
        count++;
        moves += m.moves.length;
      }
      expect(rows, expected, reason: gym.name);
    }
    expect(count, 108);
    expect(moves, 417);
  });
  test(
    '32 distinct leaders and badges, valid teams and accessible counter moves',
    () {
      expect(gyms.length, 32);
      expect(gyms.map((e) => e.name).toSet(), hasLength(32));
      expect(gyms.map((e) => e.badge).toSet(), hasLength(32));
      for (final (id, gym) in gyms.indexed) {
        expect(gym.id, id);
        expect(gym.cap, gym.level + 5);
        for (final r in gym.team) {
          expect(r.moves.length, inInclusiveRange(1, 4));
          expect(r.moves.toSet(), hasLength(r.moves.length));
          expect(r.moves.any((i) => moveDex[i]!.damaging), isTrue);
          expect(r.moves.any((i) => moveDex[i]!.requiresItem), isFalse);
          if (r.opening != null) expect(r.moves, contains(r.opening));
          expect(rankOf(r.species), 0);
        }
        final local = habitats[gym.region]
            .take(gym.stage + 1)
            .expand((area) => area.species);
        final counters = <int>{};
        // Other regions' first areas are always open for travel.
        final accessible = {
          ...local,
          for (final region in habitats) ...region.first.species,
        };
        for (final species in accessible) {
          final member = Member(
            species,
            false,
            (gym.cap - 1) * Member.levelCost,
            List.filled(6, 15),
          );
          for (final (level, id) in learnsets[species]) {
            final move = moveDex[id]!;
            if (level > gym.cap ||
                !move.damaging ||
                move.powerFor(member) <= 0 ||
                move.fixedDamage(member, member) != null ||
                move.requiresItem ||
                move.retaliation ||
                move.knockout) {
              continue;
            }
            if ((typeChart[move.type]![gym.type] ?? 1) <= 1) continue;
            if (gym.team.any(
              (r) => typeEffectiveness(move.type, r.species) > 1,
            )) {
              counters.add(species);
            }
          }
        }
        expect(
          counters,
          isNotEmpty,
          reason: '${gym.id} ${gym.name} ${gym.type}',
        );
      }
    },
  );

  test(
    'All 32 first clears and rematches award only the local first prize',
    () {
      var g = fresh();
      int points = 0;
      for (final gym in gyms) {
        expect(g.selectArea(gym.region, gym.stage), isTrue);
        expect(g.currentGym, same(gym));
        expect(g.selectArea(gym.region, gym.stage + 1), isFalse);
        for (final first in [true, false]) {
          g.party.first.heal();
          expect(g.enterGym(gym, [0]), isTrue);
          expect(
            g.opposingTeam.map((m) => m.id),
            gym.team.map((e) => e.species),
          );
          expect(g.match!.remaining, gym.capacity);
          // Encounter generation after reload has an independent RNG. Seed
          // this simulated battle before testing its next-turn persistence.
          g.field.seed = 100 + gym.id;
          g = resume(g);
          sweep(g);
          if (first) points += gym.reward;
          expect(g.points, points);
          expect(g.badgeCount, gym.id + 1);
          expect(g.badges[gym.region], gym.stage + 1);
          expect(g.gymResult!.reward, first ? gym.reward : 0);
          expect(g.selectArea(gym.region, gym.stage + 1), isTrue);
          expect(g.tickets, 0);
          expect(g.free, isTrue);
          g.attack(0);
          g.run();
          g = resume(g);
        }
      }
      expect(g.badges, [8, 8, 8, 8]);
    },
  );

  test(
    'Each team plays a full-health match to completion across save boundaries',
    () {
      for (final leader in gyms) {
        final g = Game(0, random: Random(leader.id))..region = leader.region;
        g.badges[g.region] = leader.stage;
        for (final id in [9, 6, 3, 25, 143].take(leader.capacity)) {
          g.party.add(
            Member(
              id,
              false,
              (leader.cap - 1) * Member.levelCost,
              List.filled(6, 15),
            ),
          );
        }
        g.enterGym(leader, List.generate(g.party.length, (i) => i));
        void turn(Game game) {
          if (game.lockedTurn) return game.continueTurn();
          if (game.needsStruggle) return game.useStruggle();
          final m = game.party[game.active];
          final moves = m.moves.equipped.toList();
          final choices = moves
              .where((move) => move.damaging && game.canUse(move))
              .toList();
          double score(Move move) =>
              game.matchup(move) * move.powerFor(m, game.enemy);
          choices.sort((a, b) => score(b).compareTo(score(a)));
          game.attack(
            moves.indexOf(choices.firstOrNull ?? moves.firstWhere(game.canUse)),
          );
        }

        for (int i = 0; i < 100 && g.enemy != null; i++) {
          final loaded = resume(g);
          turn(loaded);
          turn(g);
          expect(loaded.encode(), g.encode(), reason: '${leader.id} turn $i');
        }
        expect(g.enemy, isNull, reason: leader.name);
        expect(g.gymResult!.outcome, isNot(GymOutcome.quit));
      }
    },
  );

  test(
    'Lineup validation is atomic and combat excludes the resting partner',
    () {
      final g = fresh();
      g.party.last.damage = g.party.last.maxHp;
      final before = g.encode();
      for (final slots in <List<int>>[
        [],
        [-1],
        [3],
        [4],
        [0, 0],
        [0, 1, 2],
      ]) {
        expect(g.enterGym(gyms.first, slots), isFalse);
      }
      expect(g.enterGym(gyms[1], [1]), isFalse);
      expect(g.enterGym(gyms[8], [1]), isFalse);
      expect(g.encode(), before);
      final slots = [2, 1];
      expect(g.enterGym(gyms.first, slots), isTrue);
      slots.clear();
      expect(g.active, 2);
      expect(g.party.first.level, 100);
      expect(g.combatSlots, [2, 1]);
      final start = g.encode();
      g.toss(0);
      g.heal();
      g.switchTo(0);
      g.encounter(trainer: true);
      expect(g.selectArea(1, 0), isFalse);
      expect(g.enterGym(gyms.first, [0]), isFalse);
      expect(g.encode(), start);
      g.switchTo(1);
      expect(g.turn, 2);
      expect(g.active, 1);
      expect(g.field.opponent.turns, 1);
      expect(g.enemy!.moves.depleted, isTrue);
      g.run();
      expect(g.gymResult!.outcome, GymOutcome.quit);
      expect(g.party.map((m) => m.id), [493, 158, 7, 25]);
      expect(g.active, 0);
      expect(g.points + g.badgeCount, 0);
      expect(g.enterGym(gyms.first, [0]), isTrue);
    },
  );

  test('Temporary level cap and HP fraction survive save, quit and defeat', () {
    final g = fresh();
    final m = g.party[1]..damage = 19;
    final maxHp = m.maxHp, hp = m.hp, xp = m.xp;
    for (int n = 0; n < 3; n++) {
      g.enterGym(gyms.first, [1]);
      expect(m.level, gyms.first.cap);
      expect(m.hp, (hp * m.maxHp / maxHp).ceil());
      g.run();
      expect(m.hp, hp);
      expect(m.xp, xp);
    }
    g.enterGym(gyms.first, [1]);
    m.damage += 3;
    m.status = Status.burn;
    final expected = (m.hp * maxHp / m.maxHp).ceil();
    final saved = resume(g)..run();
    expect(saved.party[1].level, 30);
    expect(saved.party[1].hp, expected);
    expect(saved.party[1].status, Status.burn);
    m.damage = m.maxHp - 1;
    g.attack(3);
    expect(g.gymResult!.outcome, GymOutcome.defeat);
    expect(m.hp, 0);
    expect(m.moves.pp(150), moveDex[150]!.maxPp - 1);
    expect(g.party.first.hp, g.party.first.maxHp);
    expect(g.badgeCount + g.points, 0);
    expect(g.enterGym(gyms.first, [1]), isFalse);
    expect(g.enterGym(gyms.first, [0]), isTrue);
  });

  test('Exploration earns XP without moving the match stats or unlocking moves mid-turn', () {
    final m = Member(158, false, 4 * Member.levelCost, List.filled(6, 15));
    final g = Game(0)
      ..party.add(m)
      ..adjustFocus(65)
      ..startExploration()
      ..enterGym(gyms.first, [0]);
    final stats = Stat.values.map(m.stat).toList();
    final hp = m.hp;
    g.tick(5000);
    expect(m.permanentLevel, 6);
    expect(m.level, 5);
    expect(m.moves.unlocked(55), isFalse);
    expect(g.tickets, 4);
    final copy = resume(g);
    final member = copy.party.first;
    expect(Stat.values.map(member.stat), stats);
    expect(member.hp, hp);
    copy.run();
    expect(member.level, 6);
    expect(member.moves.unlocked(55), isTrue);
    expect(member.xp, 4 * Member.levelCost + 15000);
  });

  test(
    'Only the fighters against each opponent earn its effort, no extra turns',
    () {
      final g = fresh()..enterGym(gyms.first, [1, 0]);
      g.switchTo(0);
      g.enemy!.damage = g.enemy!.maxHp - 1;
      g.attack(0);
      expect(g.turn, 3);
      expect(g.enemy!.id, 95);
      expect(g.field.opponent.turns, 0);
      expect(g.badgeCount, 0);
      expect(g.party[1].ev, speciesStats[74].yieldEv);
      final copy = resume(g);
      sweep(copy);
      expect(copy.party[1].ev, speciesStats[74].yieldEv);
      expect(copy.party[0].totalEv, greaterThan(copy.party[1].totalEv));
      expect(copy.party[2].totalEv, 0);
      expect(copy.seen, containsAll([74, 95]));
      expect(copy.caught, isEmpty);
    },
  );

  test('Bugsy pivots with U-turn, his berry and PP stay spent across switches and reload', () {
    final g = fresh()..region = 1;
    g.badges[1] = 1;
    g.enterGym(gyms[9], [0, 1]);
    expect(g.match!.item, GymItem.sitrus);
    final scyther = g.enemy!..damage = g.enemy!.maxHp - 1;
    g.attack(3);
    expect(g.enemy!.id, 11);
    expect(g.match!.remaining, 3);
    expect(scyther.hp, 1 + scyther.maxHp ~/ 4);
    expect(g.match!.bench.last, same(scyther));
    final copy = resume(g);
    for (int i = 0; i < 2; i++) {
      copy.enemy!.damage = copy.enemy!.maxHp - 1;
      copy.attack(0);
    }
    expect(copy.enemy!.id, 123);
    expect(copy.match!.item, isNull);
    expect(copy.enemy!.moves.pp(369), moveDex[369]!.maxPp - 1);
    expect(copy.enemy!.hp, scyther.hp);
    resume(copy);
  });

  test(
    'Identical Geodude have separate slots and PP, invalid duplicates rejected',
    () {
      final g = fresh()..region = 2;
      g.enterGym(gyms[16], [0]);
      final bad = jsonDecode(g.encode());
      bad['gymMatch']['bench'][0]['index'] = 0;
      expect(() => Game.read(jsonEncode(bad)), throwsFormatException);
      final first = g.enemy!;
      g.attack(3);
      expect(first.moves.depleted, isTrue);
      first.damage = first.maxHp - 1;
      g.attack(0);
      final saved = resume(g);
      expect(saved.enemy!.id, 74);
      expect(saved.match!.activeIndex, 1);
      expect(saved.enemy!.moves.depleted, isFalse);
      expect(saved.match!.current!.opening, 88);
    },
  );

  test(
    'Trainer items are one-use and stay separate from the player inventory',
    () {
      Game lastOpponent(int id) {
        final gym = gyms[id];
        final g = fresh()..region = gym.region;
        g.badges[g.region] = gym.stage;
        g.enterGym(gym, [0]);
        for (int i = 1; i < gym.capacity; i++) {
          g.enemy!.damage = g.enemy!.maxHp - 1;
          g.attack(0);
        }
        return g;
      }

      final miltank = lastOpponent(10);
      miltank.enemy!.status = Status.paralysis;
      miltank.attack(3);
      expect(miltank.enemy!.status, Status.healthy);
      expect(resume(miltank).match!.item, isNull);

      final kingdra = lastOpponent(23);
      kingdra.enemy!
        ..status = Status.sleep
        ..sleepTurns = 3;
      kingdra.attack(3);
      expect(kingdra.enemy!.status, Status.healthy);
      expect(resume(kingdra).match!.item, isNull);

      final nosepass = lastOpponent(16);
      nosepass.enemy!.damage = nosepass.enemy!.maxHp - 1;
      nosepass.attack(3);
      expect(nosepass.enemy!.hp, 11);
      expect(resume(nosepass).match!.item, isNull);

      final torkoal = lastOpponent(19);
      final stages = torkoal.field.opponent.stages;
      stages[Stage.defense.index] = 1;
      stages[Stage.speed.index] = -1;
      torkoal.attack(3);
      expect(stages[Stage.defense.index], 1);
      expect(stages[Stage.speed.index], 0);
      expect(resume(torkoal).match!.item, isNull);
    },
  );

  test('An earlier v7 match can finish with its saved roster and limits', () {
    final g = fresh()..enterGym(gyms.first, [0]);
    final previous = jsonDecode(g.encode());
    final match = previous['gymMatch'] as Map;
    match.remove('rosterIndex');
    match.remove('spent');
    match['bench'][0].remove('index');
    previous['enemy'] = battler(27, [10], level: 3).toJson();
    previous['party'][0]['gymStats']['level'] = 8;
    final copy = resume(Game.read(jsonEncode(previous)));
    expect(copy.match!.legacy, isTrue);
    expect(copy.enemy!.id, 27);
    sweep(copy);
    expect(copy.points, gyms.first.reward);
    copy.enterGym(gyms.first, [0]);
    expect(copy.enemy!.id, 74);
    expect(copy.match!.legacy, isFalse);
  });

  test(
    'A knockout with reserves still ticks both sides before replacement',
    () {
      final g = fresh()..enterGym(gyms.first, [0]);
      g.field.opponent.team[Effect.reflect] = 3;
      g.party.first.status = Status.poison;
      g.enemy!.damage = g.enemy!.maxHp - 1;
      g.attack(0);
      expect(g.party.first.damage, g.party.first.maxHp ~/ 8);
      expect(g.field.opponent.team[Effect.reflect], 2);
      expect(g.field.player.turns, 1);
      expect(g.enemy!.id, 95);
    },
  );

  test('A player knockout uses the next selected slot, hazards can chain through reserves', () {
    final g = fresh()..enterGym(gyms.first, [1, 2]);
    g.party[1].damage = g.party[1].maxHp - 1;
    g.attack(3);
    expect(g.active, 2);
    expect(g.turn, 2);
    expect(g.party[1].hp, 0);
    g.run();
    expect(g.party[1].hp, 0);
    final next = fresh()..enterGym(gyms.first, [0]);
    next.match!.bench.first.damage = next.match!.bench.first.maxHp - 1;
    next.field.opponent.team[Effect.spikes] = -1;
    next.attack(2);
    expect(next.turn, 2);
    expect(next.badgeCount, 1);
  });

  test(
    'Leader decision uses revealed moves and preserves benched PP and HP',
    () {
      final g = fresh()..region = 2;
      g.badges[2] = 7;

      g.enterGym(gyms[23], [3, 2]);
      g.field.player.lastMove = 84;
      final out = g.enemy!..damage = 4;
      final copy = resume(g);
      g.attack(3);
      copy.switchTo(2);
      expect(g.enemy!.id, copy.enemy!.id);
      expect(g.enemy!.id, 340);
      expect(g.match!.bench.last, same(out));
      expect(g.match!.bench.last.damage, 4);
      resume(g);
    },
  );

  test(
    'Version 6 single-opponent match finishes once under its original rules',
    () {
      final g = fresh()
        ..enemy = battler(74, [33], level: 3)
        ..gym = true;
      final old = jsonDecode(g.encode())..['version'] = 6;
      old['gymParticipants'] = [0];
      final copy = resume(Game.read(jsonEncode(old)));
      expect(copy.match, isNull);
      expect(copy.party.first.level, 100);
      sweep(copy);
      expect(copy.badgeCount, 1);
      expect(copy.points, gyms.first.reward);
      expect(copy.enterGym(gyms.first, [0]), isTrue);
      expect(copy.match!.remaining, 2);
    },
  );

  testWidgets('Map, locked gym, lineup, switch, forfeit and retry at 430x670', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(430, 670);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final lib = Library(sqlite3.openInMemory());
    addTearDown(lib.db.dispose);
    final g = fresh()..last = nowSeconds();
    g.party.last.damage = g.party.last.maxHp;
    await tester.pumpWidget(PocketTime(lib, g));
    await tester.pumpAndSettle();
    Future<void> tap(String name) async {
      await tester.tap(find.text(name).first);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: name);
    }

    await tap('배틀');
    await tap('지역 변경');
    await tap('체육관');
    expect(find.text('회색체육관  ·  웅'), findsOneWidget);
    await tap('배지함  0/32');
    expect(find.text('회색배지'), findsOneWidget);
    await tester.tap(find.byTooltip('전진 · 비컨배지'));
    await tester.pumpAndSettle();
    expect(find.text('비컨배지'), findsOneWidget);
    await tap('그림 변경');
    expect(find.text('badge_32.png'), findsOneWidget);
    await tap('돌아가기');
    expect(g.region, 0);
    await tap('돌아가기');
    await tap('기술 보기');
    expect(find.text('암석봉인'), findsOneWidget);
    expect(find.text('구멍파기'), findsNothing);
    await tap('돌아가기');
    await tap('성도');
    expect(find.text('도라지체육관  ·  비상'), findsOneWidget);
    await tap('호연');
    await tap('신오');
    await tap('관동');
    await tap('출전 준비');
    await tap('피카츄');
    await tap('꼬부기');
    await tap('리아코');
    await tap('아르세우스');
    await tap('도전 시작');
    expect(g.combatSlots, [2, 1]);
    expect(find.text('볼 던지기'), findsNothing);
    await tap('출전 현황');
    expect(find.text('아르세우스'), findsNothing);
    expect(g.turn, 1);
    await tap('돌아가기');
    await tap('교체');
    expect(find.text('아르세우스'), findsNothing);
    await tap('돌아가기');
    await tap('기권');
    expect(g.badgeCount, 0);
    expect(find.text('리아코'), findsOneWidget);
    await tap('나중에');
    expect(find.text('꼬부기'), findsOneWidget);
    await tap('나중에');
    expect(find.text('관장전에서 기권했어.'), findsOneWidget);
    await tap('다시 도전');
    await tap('취소');
    await tap('돌아가기');
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
