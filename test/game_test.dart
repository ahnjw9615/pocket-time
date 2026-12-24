import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_time/game.dart';

import 'battle_fixture.dart';

void main() {
  Game start() => Game(0, random: Random(11))..start(0, 0);
  test('A clinic prompt does not persist after recovery or migration', () {
    final g = start()..message = '모두 지쳤어. 센터에서 치료해 줘.';
    final next = Game.read(g.encode());
    expect(next.message, isEmpty);
    next.enemy = battler(25, [98], level: 80);
    next.attack(0);
    expect(next.wiped, isTrue);
    next.heal();
    expect(next.wiped, isFalse);
    expect(next.message, isEmpty);
  });

  test('Time, cap, focus, pause, no automatic encounters', () {
    final g = start()
      ..focusing = true
      ..tick(1199);
    expect(g.tickets, 0);
    final next = Game.read(g.encode())
      ..tick(1200)
      ..tick(1500);
    expect(next.tickets, 1);
    expect(next.points, 125);
    next.exploring = false;
    next.tick(2000);
    expect(next.ticketTime, 300);
    next.exploring = true;
    next.tick(100000);
    expect(next.points, 1085);
    expect(next.tickets, 20);
    expect(next.ticketTime, 0);
    expect(next.party.single.damage, 0);
    expect(next.enemy, isNull);
    next.free = false;
    next.encounter();
    next.tick(101199);
    expect(next.tickets, 19);
    next.tick(101200);
    expect(next.tickets, 20);
  });
  test('Only one ticket spent on resume, and center cannot interrupt', () {
    final g = start()
      ..free = false
      ..tickets = 2
      ..points = 20
      ..encounter();
    g.enemy = battler(19, [10], level: 2);
    g.attack(0);
    final restored = Game.read(g.encode())
      ..encounter()
      ..heal();
    expect(restored.tickets, 1);
    expect(restored.enemy!.hp, g.enemy!.hp);
    expect(restored.party.single.hp, lessThan(restored.party.single.maxHp));
    expect(restored.points, 20);
    restored.run();
    restored.heal();
    expect(restored.points, 0);
    expect(restored.party.single.hurt, isFalse);
  });
  test('Partner earns bonus and shiny registration survives evolution', () {
    final g = start();
    final b = Member(4, true, 0, List.filled(6, 20));
    g.party.add(b);
    g.register(b, owned: true);
    g.tick(100);
    expect(g.party.first.xp, 300);
    expect(b.xp, 200);
    b.earn(36 * Member.levelCost - b.xp);
    g.evolve(b);
    g.evolve(b);
    final restored = Game.read(g.encode())..exploring = false;
    expect(restored.caughtShiny, containsAll([4, 5, 6]));
    expect(restored.party.last.id, 6);
  });
  test('Fixed encounters retain rolls, cooldowns and fees after save', () {
    final g = start()..tickets = 5;
    g.badges[0] = 8;
    g.caught.addAll([144, 145, 146]);
    for (final (id, hours) in [(144, 24), (151, 72)]) {
      g.encounter(target: id);
      final original = g.enemy!;
      g.run();
      final restored = Game.read(g.encode())..exploring = false;
      restored.tick(hours * 3600 - 1);
      expect(restored.canChallenge(id), isFalse);
      restored.tick(hours * 3600);
      restored.encounter(target: id);
      expect(restored.enemy!.iv, original.iv);
      expect(restored.enemy!.shiny, original.shiny);
      expect(restored.tickets, g.tickets);
    }
  });
  test(
    'Capture with full party goes to storage, gym does not allow captures',
    () {
      final g = start()..encounter();
      while (g.party.length < 6) {
        g.party.add(Member.roll(3, g.rng));
      }
      g.enemy!.damage = g.enemy!.maxHp - 1;
      g.balls[2] = 1;
      g.toss(2);
      expect(g.box.length, 1);
      expect(g.caught, contains(g.box.single.id));
      g.party.first.earn(Member.levelCost * 10);
      g.encounter(trainer: true);
      g.toss(0);
      expect(g.balls[0], 5);
      g.enemy!.damage = g.enemy!.maxHp - 1;
      g.attack(0);
      expect(g.badges, [0, 0, 0, 0]);
      expect(g.match!.remaining, 1);
      g.enemy!.damage = g.enemy!.maxHp - 1;
      g.attack(0);
      expect(g.badges, [1, 0, 0, 0]);
    },
  );
}
