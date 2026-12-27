import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pocket_time/art.dart';
import 'package:pocket_time/game.dart';
import 'package:pocket_time/main.dart';
import 'package:pocket_time/storage.dart';
import 'package:sqlite3/sqlite3.dart' show sqlite3;

void main() {
  testWidgets(
    'Dex shows all silhouettes and unlocks names and colors by discovery',
    (tester) async {
      final db = Library(sqlite3.openInMemory());
      addTearDown(db.db.dispose);
      final g = Game(nowSeconds(), random: Random(7));
      Future<void> tap(String name) async {
        await tester.tap(find.text(name).first);
        await tester.pumpAndSettle();
      }

      Finder shadow(int id) => find.descendant(
        of: find.byType(ColorFiltered),
        matching: find.byWidgetPredicate((w) => w is Portrait && w.id == id),
      );
      int? entries() => tester
          .widget<GridView>(find.byType(GridView))
          .childrenDelegate
          .estimatedChildCount;
      Future<void> search(String query) async {
        await tester.enterText(find.byType(TextField), query);
        await tester.pumpAndSettle();
      }

      await tester.pumpWidget(PocketTime(db, g));
      await tester.pumpAndSettle();
      await tap('도감');
      expect(find.text('0 / 493'), findsOneWidget);
      expect(find.text('발견 0'), findsOneWidget);
      expect(entries(), 493);
      expect(find.text('#001'), findsOneWidget);
      expect(shadow(1), findsOneWidget);
      expect(find.text('이상해씨'), findsNothing);
      await search('493');
      expect(entries(), 1);
      expect(shadow(493), findsOneWidget);
      expect(find.text('아르세우스'), findsNothing);
      await tap('#493');
      expect(find.text('도감 상세'), findsNothing);
      await search('불꽃');
      expect(find.byType(Portrait), findsNothing);
      await tap('파트너 고르기');
      await tap('선택');
      await tap('도감');
      expect(find.text('1 / 493'), findsOneWidget);
      expect(entries(), 493);
      expect(shadow(1), findsNothing);
      expect(shadow(6), findsOneWidget);
      expect(find.text('이상해씨'), findsOneWidget);
      expect(find.text('리자몽'), findsNothing);
      await tap('등록만');
      expect(entries(), 1);
      await tap('전체');
      await search('리자몽');
      expect(find.byType(Portrait), findsNothing);
      final wild = Member(6, true, 0, List.filled(6, 4));
      g.register(wild);
      await tap('도감');
      expect(entries(), 1);
      expect(shadow(6), findsOneWidget);
      await tap('#006');
      expect(find.text('도감 상세'), findsNothing);
      expect(find.text('서식지와 획득 방법'), findsOneWidget);
      await tap('돌아가기');
      await tap('☆ 이로치');
      expect(find.text('0 / 493'), findsOneWidget);
      expect(entries(), 493);
      expect(shadow(1), findsOneWidget);
      expect(shadow(6), findsOneWidget);
      expect(tester.widget<Portrait>(shadow(6)).shiny, isFalse);
      expect(find.text('이상해씨'), findsNothing);
      g.register(wild, owned: true);
      await tap('도감');
      expect(shadow(6), findsNothing);
      expect(shadow(1), findsOneWidget);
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

  test('Exploration minutes, finish date and streak survive pause and offline time', () {
    final start = DateTime(2026, 12, 20, 23, 50).millisecondsSinceEpoch ~/ 1000;
    final g = Game(start)
      ..start(0, 0)
      ..adjustFocus(-100)
      ..startExploration();
    g.adjustFocus(5);
    expect(g.focusMinutes, 5);
    g.tick(start + 120);
    g.pauseExploration();
    g.adjustFocus(10);
    expect(g.focus, 180);
    g.startExploration();
    g.tick(start + 86400);
    expect(g.focusDays, {Game.dayNumber(start): 5});
    expect(g.totalMinutes, 5);
    expect(g.points, 25);
    g.acknowledgeExploration();
    g.startExploration();
    g.tick(start + 86700);
    final restored = Game.read(g.encode());
    expect(restored.streak, 2);
    expect(restored.totalMinutes, 10);
    restored.acknowledgeExploration();
    restored.adjustFocus(150);
    expect(restored.focusMinutes, 120);
    expect(restored.focus, 7200);
  });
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
