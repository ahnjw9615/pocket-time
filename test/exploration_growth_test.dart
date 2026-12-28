import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pocket_time/game.dart';
import 'package:pocket_time/main.dart';
import 'package:pocket_time/storage.dart';
import 'package:sqlite3/sqlite3.dart' show sqlite3;

Member add(Game game, int species, [int xp = 0]) {
  final m = Member(species, false, xp, List.filled(6, 15));
  game.party.add(m);
  game.register(m, owned: true);
  return m;
}

Library library() {
  final lib = Library(sqlite3.openInMemory());
  addTearDown(lib.db.dispose);
  return lib;
}

Game asLegacy(Game game) {
  final data = jsonDecode(game.encode()) as Map<String, dynamic>;
  data.remove('dailyGoal');
  // These saves predate the 10% adjustment. Keep their original XP intact.
  final originalXp = game.party.first.bond;
  data['party'][0]['xp'] += originalXp - game.rewards.partnerXp;
  data['explorationRewards']['xp'] = originalXp;
  (data['explorationRewards'] as Map)
    ..remove('growth')
    ..remove('leader')
    ..remove('completedDay');
  return Game.read(jsonEncode(data));
}

void main() {
  const cost = Member.levelCost;
  test(
    'Partner swap tracks identical species separately through save and backup',
    () async {
      var g = Game(0)
        ..start(1, 2)
        ..setDailyGoal(75);
      final first = g.party.first.serial;
      final second = add(g, 158).serial;
      g
        ..startExploration()
        ..tick(600)
        ..pauseExploration()
        ..partner(1);
      g = Game.read(g.encode())
        ..startExploration()
        ..tick(1500);
      expect(g.hasResult, isTrue);
      expect(g.rewards.growth.keys, [first, second]);
      final a = g.rewards.growth[first]!, b = g.rewards.growth[second]!;
      expect((a.xp, a.friendship), (3240, 2));
      expect((b.xp, b.friendship), (3510, 2));
      expect(g.rewards.partnerXp, b.xp);
      expect(g.dailyGoal, 75);
      final backup = await GameBackup.decode(library().backupBytes(g));
      expect(backup.preview.encode(), g.encode());
      final reopened = Game.read(g.encode())..tick(2000);
      expect(
        (reopened.points, reopened.sessions, reopened.focusedToday),
        (125, 1, 25),
      );
      reopened.acknowledgeExploration();
      expect(reopened.rewards.growth, isEmpty);
      expect(reopened.party.first.xp, b.xp);
    },
  );

  test(
    'A member in storage keeps only their share and a late arrival joins',
    () {
      final g = Game(0)..start(1, 2);
      final previous = add(g, 190);
      g
        ..startExploration()
        ..tick(300)
        ..pauseExploration();
      expect(g.deposit(previous), isTrue);
      final late = add(g, 190);
      g
        ..tick(700)
        ..startExploration()
        ..tick(1900);
      final growth = Game.read(g.encode()).rewards.growth;
      expect(growth[previous.serial]!.xp, 540);
      expect(growth[late.serial]!.xp, 2160);
      expect(growth.length, 3);
    },
  );

  test(
    'Do not attribute a level or move acquired while paused to exploration',
    () {
      final g = Game(0);
      final m = add(g, 159, 20 * cost - 2000);
      g
        ..startExploration()
        ..tick(600)
        ..pauseExploration();
      m.earn(540);
      expect(m.moves.unlocked(423), isTrue);
      g
        ..startExploration()
        ..tick(1500);
      final result = Game.read(g.encode()).rewards.growth[m.serial]!;
      expect((result.xp, result.levelsGained, result.endLevel), (4050, 0, 21));
      expect(result.learned, isEmpty);
      expect(result.xpAt(0), 20 * cost - 2000);
      expect(result.xpAt(.4), 20 * cost + 160);
      expect(result.xpAt(1), m.xp);
    },
  );

  test('Multiple level crossings and caps count only the actual gains', () {
    final g = Game(0);
    final lead = add(g, 158, cost - 100);
    final almost = add(g, 159, 99 * cost - 30)..bond = 255 * 1800;
    final maxed = add(g, 160, 99 * cost);
    g
      ..adjustFocus(95)
      ..startExploration()
      ..tick(7200);
    final rows = Game.read(g.encode()).rewards.growth;
    final first = rows[lead.serial]!;
    expect((first.startLevel, first.levelsGained, first.endLevel), (1, 2, 3));
    expect(first.xp, 19440);
    final second = rows[almost.serial]!;
    expect((second.xp, second.friendship, second.levelsGained), (30, 0, 1));
    expect(rows[maxed.serial]!.xp, 0);
    expect(rows[maxed.serial]!.xpAt(.5), 99 * cost);
  });

  test(
    'Keep previous v7 totals unassigned when resuming an old exploration',
    () {
      final old = Game(0);
      add(old, 158);
      final g = asLegacy(
        old
          ..startExploration()
          ..tick(600)
          ..pauseExploration(),
      );
      expect(g.party.single.level, 1);
      expect(g.dailyGoal, 100);
      g
        ..startExploration()
        ..tick(1500);
      final r = Game.read(g.encode()).rewards;
      expect((r.earlierXp, r.earlierFriendship), (1800, 1));
      expect(
        (r.partnerXp, r.friendship, r.points, r.tickets),
        (2430, 1, 125, 1),
      );
      expect(r.growth.values.single.xp, 2430);
      expect(g.party.single.xp, 4230);
    },
  );

  test('Reject duplicate identities and invalid growth ranges', () {
    final g = Game(0)
      ..start(1, 2)
      ..startExploration()
      ..tick(600);
    final data = jsonDecode(g.encode());
    final rows = data['explorationRewards']['growth'] as List;
    rows.add(rows.first);
    expect(() => Game.read(jsonEncode(data)), throwsFormatException);
    rows.removeLast();
    rows.first['spans'] = [
      [0, 1800],
      [1700, 1900],
    ];
    expect(() => Game.read(jsonEncode(data)), throwsFormatException);
  });

  test(
    'Only completed minutes count on the local completion day, even offline',
    () {
      final t = DateTime(2026, 1, 2, 23, 50).millisecondsSinceEpoch ~/ 1000;
      final g = Game(t)
        ..start(1, 2)
        ..startExploration()
        ..tick(t + 30)
        ..resetExploration();
      expect(g.focusedToday, 0);
      g
        ..startExploration()
        ..tick(t + 2 * 86400);
      final saved = Game.read(g.encode());
      final day = Game.dayNumber(t + 1530);
      expect(saved.rewards.completedDay, day);
      expect(saved.focusDays, {day: 25});
      expect(saved.focusedToday, 0);
      for (final v in [0, 7, 1445]) {
        expect(() => saved.setDailyGoal(v), throwsFormatException);
      }
      expect(saved.dailyGoal, 100);
    },
  );

  test(
    'Evolution hint respects readiness, inventory, branches and final stage',
    () {
      final g = Game(0);
      final lead = add(g, 159, 19 * cost);
      final stone = add(g, 25);
      expect(g.nextEvolutionHint(lead), '장크로다일 진화까지 10레벨');
      expect(g.nextEvolutionHint(stone), contains('라이츄 진화 ·'));
      expect(g.nextEvolutionHint(add(g, 133)), contains('진화 경로'));
      expect(g.nextEvolutionHint(add(g, 160)), isNull);
      g.evolutionStock[83] = 1;
      expect(g.nextEvolutionHint(stone), '라이츄 진화 가능');
      expect(g.stock(83), 1);
      expect(g.evolutionOffer, isNull);
    },
  );

  testWidgets(
    'Result animates actual EXP through a level, then shows each member',
    (tester) async {
      tester.view.physicalSize = const Size(328, 392);
      tester.view.devicePixelRatio = 1;
      final g = Game(nowSeconds());
      final m = add(g, 159, 20 * cost - 1320);
      add(g, 190, 11 * cost);
      g
        ..setDailyGoal(25)
        ..startExploration()
        ..tick(g.last + 1500);
      expect(g.rewards.growth[m.serial]!.learned, [423]);
      await tester.pumpWidget(PocketTime(library(), Game.read(g.encode())));
      double value() => tester
          .widgetList<LinearProgressIndicator>(
            find.byType(LinearProgressIndicator),
          )
          .first
          .value!;
      final before = value();
      await tester.pump(const Duration(milliseconds: 300));
      expect(value(), greaterThan(before));
      await tester.pumpAndSettle();
      expect(value(), closeTo(2730 / cost, .0001));
      expect(find.textContaining('Lv.20 → Lv.21'), findsOneWidget);
      expect(find.text('새 기술  얼음엄니'), findsOneWidget);
      expect(find.text('장크로다일 진화까지 9레벨'), findsOneWidget);
      expect(find.text('목표 달성!'), findsOneWidget);
      await tester.tap(find.text('파티 성장  2'));
      await tester.pumpAndSettle();
      expect(find.text('+4,050'), findsOneWidget);
      expect(find.text('+2,700'), findsOneWidget);
      await tester.tap(find.text('요약 보기'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('결과 확인'));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Legacy totals, new skills and six rows fit with reduced motion',
    (tester) async {
      final dispatcher = tester.binding.platformDispatcher;
      dispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(dispatcher.clearAccessibilityFeaturesTestValue);
      tester.view.physicalSize = const Size(328, 392);
      tester.view.devicePixelRatio = 1;
      final old = Game(nowSeconds());
      add(old, 159, 20 * cost - 3000);
      for (final id in [190, 152, 155, 158, 133]) {
        add(old, id);
      }
      old
        ..startExploration()
        ..tick(old.last + 600)
        ..pauseExploration();
      final g = asLegacy(old);
      g
        ..startExploration()
        ..tick(g.last + 900);
      await tester.pumpWidget(PocketTime(library(), g));
      final xpBar = tester
          .widgetList<LinearProgressIndicator>(
            find.byType(LinearProgressIndicator),
          )
          .first;
      expect(xpBar.value, closeTo(1230 / cost, .0001));
      expect(find.textContaining('이전 파트너 합계'), findsOneWidget);
      expect(find.text('새 기술  얼음엄니'), findsOneWidget);
      expect(find.text('+2,430'), findsOneWidget);
      await tester.tap(find.text('파티 성장  6'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('이브이'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('이브이').hitTestable(), findsOneWidget);
      expect(find.text('결과 확인').hitTestable(), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Older completed results stay readable without made-up party rows',
    (tester) async {
      final g = Game(nowSeconds())
        ..start(1, 2)
        ..startExploration();
      g.tick(g.last + 1500);
      await tester.pumpWidget(PocketTime(library(), asLegacy(g)));
      await tester.pumpAndSettle();
      expect(find.textContaining('이전 파트너 합계  EXP +4,500'), findsOneWidget);
      expect(find.textContaining('파티 성장'), findsNothing);
      expect(find.text('결과 확인').hitTestable(), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Goal edits can be cancelled and retried without changing the paused timer',
    (tester) async {
      final g = Game(nowSeconds())
        ..start(1, 2)
        ..startExploration();
      g
        ..tick(g.last + 300)
        ..pauseExploration();
      final lib = library();
      await tester.pumpWidget(PocketTime(lib, g));
      await tester.pumpAndSettle();
      Future<void> tap(Finder finder) async {
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      final goal = find.byTooltip('하루 집중 목표 변경');
      await tap(goal);
      await tap(find.text('200분'));
      await tap(find.text('취소'));
      expect(g.dailyGoal, 100);
      await tap(goal);
      await tap(find.text('+5분'));
      lib.db.execute('PRAGMA query_only = ON');
      await tap(find.text('목표 저장'));
      expect(g.dailyGoal, 100);
      expect(find.textContaining('저장 실패'), findsWidgets);
      lib.db.execute('PRAGMA query_only = OFF');
      await tap(find.text('목표 저장'));
      expect(find.text('0 / 105분'), findsOneWidget);
      final saved = Game.read(lib.saved!);
      expect((saved.dailyGoal, saved.focus, saved.points), (105, 1200, 10));
      expect(saved.exploration, ExplorationState.paused);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
