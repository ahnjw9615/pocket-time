import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_time/game.dart';

void main() {
  const starterXp = 4 * Member.levelCost;

  test('Fractional XP carries through save, reset and partner changes', () {
    final g = Game(0)..start(1, 2);
    g.party.add(Member(7, false, 0, List.filled(6, 15)));
    g
      ..startExploration()
      ..tick(1)
      ..resetExploration();
    expect((g.party.first.xp - starterXp, g.party.last.xp), (2, 1));
    final saved = Game.read(g.encode())
      ..partner(1)
      ..startExploration();
    saved.tick(2);
    expect((saved.party.first.xp, saved.party.last.xp - starterXp), (4, 4));
    saved
      ..pauseExploration()
      ..partner(1)
      ..startExploration()
      ..tick(11)
      ..pauseExploration()
      ..partner(1)
      ..startExploration()
      ..tick(20);
    expect((saved.party.first.xp, saved.party.last.xp - starterXp), (45, 45));
    expect(saved.party.map((m) => m.bond), everyElement(50));
  });

  test('Report counts only actual gains across pauses, caps and restores', () {
    final g = Game(0)
      ..start(1, 2)
      ..tickets = 20
      ..startExploration()
      ..tick(600)
      ..pauseExploration();
    g.points -= 20;
    g.party.first.earn(42);
    final saved = Game.read(g.encode())
      ..startExploration()
      ..tick(1800);
    final done = Game.read(saved.encode());
    final r = done.rewards;
    expect((r.partnerXp, r.points, r.tickets, r.friendship), (4050, 125, 0, 2));
    expect((done.points, done.party.first.xp - starterXp), (105, 4092));
    done.startExploration();
    done.resetExploration();
    done.tick(86400);
    expect(done.hasResult, isTrue);
    expect(done.sessions, 1);
    done.acknowledgeExploration();
    done.party.single.earn(99 * Member.levelCost);
    done.party.single.bond = 255 * 1800;
    done.startExploration();
    done.tick(90000);
    expect(
      (done.rewards.partnerXp, done.rewards.friendship, done.rewards.tickets),
      (0, 0, 0),
    );
  });

  test(
    'Daily eight-hour progression, cap, income and party bonus survive reload',
    () {
      var g = Game(0)
        ..start(0, 0)
        ..adjustFocus(95);
      g.party.add(Member(7, false, 0, List.filled(6, 15)));
      for (int day = 1; day <= 24; day++) {
        for (int i = 0; i < 4; i++) {
          g.startExploration();
          g.tick(g.last + 7200);
          g.acknowledgeExploration();
        }
        g.tick(day * 86400);
        g = Game.read(g.encode());
        expect(g.tickets, 20);
        expect(g.points, (960 + 480 * 3) * day);
        expect(g.sessions, 4 * day);
        expect(g.party.first.bond, 86400 * day);
        expect(g.party.last.bond, 57600 * day);
        expect(g.party.first.level == 100, day >= 15);
        expect(g.party.last.level == 100, day >= 24);
      }
      expect((95 * Member.levelCost / 2.7).ceil(), 429893);
      expect((99 * Member.levelCost / 1.8).ceil(), 671990);
    },
  );
  test('Pause freezes every reward and resume finishes the same timer', () {
    final g = Game(0)
      ..start(1, 2)
      ..startExploration()
      ..tick(1199)
      ..pauseExploration();
    final saved = Game.read(g.encode())..tick(86400);
    expect(saved.exploration, ExplorationState.paused);
    expect((saved.focus, saved.sessions, saved.totalMinutes), (301, 0, 0));
    expect(
      (saved.points, saved.pointTime, saved.tickets, saved.ticketTime),
      (30, 299, 0, 1199),
    );
    expect(
      (saved.party.single.xp - starterXp, saved.party.single.bond),
      (3237, 3597),
    );
    saved.startExploration();
    saved.tick(86401);
    expect((saved.points, saved.tickets, saved.focus), (40, 1, 300));
    saved.tick(86701);
    expect(
      (saved.points, saved.tickets, saved.sessions, saved.totalMinutes),
      (125, 1, 1, 25),
    );
  });

  test(
    'Reset keeps earned rewards and carries partial intervals but no bonus',
    () {
      final g = Game(0)
        ..start(1, 2)
        ..startExploration()
        ..tick(650)
        ..resetExploration()
        ..tick(4000);
      expect(
        (g.focus, g.points, g.pointTime, g.ticketTime),
        (1500, 20, 50, 650),
      );
      expect((g.sessions, g.totalMinutes), (0, 0));
      g.adjustFocus(-15);
      g.startExploration();
      g.tick(4600);
      expect((g.points, g.pointTime, g.tickets, g.ticketTime), (70, 50, 1, 50));
      expect((g.sessions, g.totalMinutes), (1, 10));
    },
  );

  test('Ticket cap discards excess time while other rewards continue', () {
    final g = Game(0)
      ..start(1, 2)
      ..tickets = 19
      ..startExploration()
      ..tick(1500);
    expect((g.tickets, g.ticketTime, g.points), (20, 0, 125));
    g.acknowledgeExploration();
    g.tickets--;
    g.startExploration();
    g.tick(2699);
    expect(g.tickets, 19);
    g.tick(2700);
    expect(g.tickets, 20);
  });
}
