import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pocket_time/art.dart';
import 'package:pocket_time/game.dart';
import 'package:pocket_time/main.dart';
import 'package:pocket_time/storage.dart';
import 'package:sqlite3/sqlite3.dart' show sqlite3;

void main() {
  testWidgets(
    'Dex opens empty, hides unknowns, and separates shiny discoveries',
    (tester) async {
      final db = Library(sqlite3.openInMemory());
      addTearDown(db.db.dispose);
      final g = Game(nowSeconds());
      Future<void> tap(String name) async {
        await tester.tap(find.text(name).first);
        await tester.pumpAndSettle();
      }

      Finder shadows() => find.descendant(
        of: find.byType(GridView),
        matching: find.byType(ColorFiltered),
      );
      await tester.pumpWidget(PocketTime(db, g));
      await tester.pumpAndSettle();
      await tap('도감');
      expect(find.text('0 / 493'), findsOneWidget);
      expect(find.byType(Portrait), findsNothing);
      await tap('파트너 고르기');
      await tap('선택');
      await tap('도감');
      expect(find.text('1 / 493'), findsOneWidget);
      expect(find.byType(Portrait), findsOneWidget);
      expect(find.text('이상해씨'), findsOneWidget);
      expect(find.text('리자몽'), findsNothing);
      await tester.enterText(find.byType(TextField), '리자몽');
      await tester.pumpAndSettle();
      expect(find.byType(Portrait), findsNothing);
      await tester.enterText(find.byType(TextField), '');
      await tester.pumpAndSettle();
      final wild = Member(6, true, 0, List.filled(6, 4));
      g.register(wild);
      await tap('도감');
      expect(shadows(), findsOneWidget);
      await tap('리자몽');
      expect(find.text('도감 상세'), findsNothing);
      await tap('☆ 이로치');
      expect(find.text('0 / 493'), findsOneWidget);
      expect(shadows(), findsOneWidget);
      expect(find.text('이상해씨'), findsNothing);
      g.register(wild, owned: true);
      await tap('도감');
      expect(shadows(), findsNothing);
      expect(find.text('1 / 493'), findsOneWidget);
      await tap('리자몽');
      expect(find.text('도감 상세'), findsOneWidget);
      await tap('도감으로');
      await tap('일반');
      await tap('이상해씨');
      await tap('이로치');
      expect(tester.widget<Portrait>(find.byType(Portrait)).shiny, isFalse);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  test(
    'Focus minutes, finish date and streak survive pause and offline time',
    () {
      final start =
          DateTime(2026, 12, 20, 23, 50).millisecondsSinceEpoch ~/ 1000;
      final g = Game(start)
        ..start(0, 0)
        ..adjustFocus(-100)
        ..focusing = true;
      g.adjustFocus(5);
      expect(g.focusMinutes, 5);
      g.tick(start + 120);
      g.focusing = false;
      g.adjustFocus(10);
      expect(g.focus, 180);
      g.focusing = true;
      g.tick(start + 86400);
      expect(g.focusDays, {Game.dayNumber(start): 5});
      expect(g.totalMinutes, 5);
      expect(g.points, 975);
      g.focusing = true;
      g.tick(start + 86700);
      final restored = Game.read(g.encode());
      expect(restored.streak, 2);
      expect(restored.totalMinutes, 10);
      restored.adjustFocus(150);
      expect(restored.focusMinutes, 120);
      expect(restored.focus, 7200);
    },
  );
  test('Legacy save retains total minutes without fabricating a graph', () {
    final g = Game(0)..sessions = 3;
    final old = jsonDecode(g.encode()) as Map<String, dynamic>;
    for (final key in ['totalMinutes', 'focusMinutes', 'focusDays', 'turn']) {
      old.remove(key);
    }
    final now = Game.read(jsonEncode(old));
    expect(now.totalMinutes, 75);
    expect(now.focusDays, isEmpty);
    expect(now.focusMinutes, 25);
    expect(now.turn, 1);
  });
}
