import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_time/game.dart';

void main() {
  test(
    'Daily eight-hour progression, cap, income and party bonus survive reload',
    () {
      var g = Game(0)..start(0, 0);
      g.party.add(Member(7, false, 0, List.filled(6, 15)));
      for (int day = 1; day <= 21; day++) {
        g.tick(day * 86400);
        g = Game.read(g.encode());
        expect(g.tickets, 20);
        expect(g.points, 960 * day);
        expect(g.party.first.bond, 86400 * day);
        expect(g.party.last.bond, 57600 * day);
        expect(g.party.first.level == 100, day >= 14);
        expect(g.party.last.level == 100, day >= 21);
      }
      expect(99 * Member.levelCost / 3, closeTo(112 * 3600, 33));
      expect(99 * Member.levelCost / 2, closeTo(168 * 3600, 50));
    },
  );
  test(
    'First half-hour, pause, session bonus, and ticket cap with no carry',
    () {
      final g = Game(0)
        ..start(1, 2)
        ..focusing = true;
      g.tick(1800);
      expect(
        (g.points, g.tickets, g.sessions, g.totalMinutes),
        (135, 1, 1, 25),
      );
      g.exploring = false;
      g.tick(3600);
      expect((g.points, g.tickets), (135, 1));
      g.exploring = true;
      g.tick(25800);
      expect((g.tickets, g.ticketTime), (20, 0));
      g.tick(27599);
      g.tickets--;
      g.tick(28798);
      expect(g.tickets, 19);
      g.tick(28799);
      expect(g.tickets, 20);
    },
  );
}
