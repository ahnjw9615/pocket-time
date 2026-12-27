import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_time/game.dart';
import 'package:pocket_time/i18n.dart';
import 'package:pocket_time/main.dart';
import 'package:pocket_time/storage.dart';
import 'package:sqlite3/sqlite3.dart' show sqlite3;

import 'battle_fixture.dart';

const cost = Member.levelCost;
Member mon(int id, int xp) => Member(id, false, xp, List.filled(6, 15));

Library library() {
  final lib = Library(sqlite3.openInMemory());
  addTearDown(lib.db.dispose);
  return lib;
}

Game captureGame({bool full = false, bool repeat = false}) {
  final m = mon(159, 19 * cost);
  final g = Game(nowSeconds())
    ..party.add(m)
    ..register(m, owned: true)
    ..balls[2] = 2;
  if (full) {
    for (int i = 0; i < 5; i++) {
      final extra = mon(158, 0);
      g.party.add(extra);
      g.register(extra, owned: true);
    }
  }
  final foe = mon(163, 12 * cost)..status = Status.paralysis;
  foe.damage = foe.maxHp - 1;
  g
    ..enemy = foe
    ..field = BattleField(42)
    ..register(foe);
  if (repeat) g.caught.add(foe.id);
  return g;
}

Game levelGame() {
  final m = mon(159, 20 * cost - 1320);
  final g = Game(nowSeconds())
    ..party.add(m)
    ..register(m, owned: true)
    ..startExploration();
  g.tick(g.last + 1500);
  return g;
}

Future<void> tap(WidgetTester tester, String name) async {
  await tester.tap(find.text(name).first);
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

void main() {
  test('A caught member keeps level, identity, first entry and destination in backup', () async {
    for (final full in [false, true]) {
      for (final repeat in [false, true]) {
        final g = captureGame(full: full, repeat: repeat);
        final m = g.enemy!;
        expect(g.chance(2), 1);
        final direct = Game.read(g.encode())..toss(2);
        final step = g.recordTurn(() => g.toss(2)).single;
        expect(step.kind, BattleStepKind.ball);
        expect(
          (step.toss!.ball, step.toss!.shakes, step.toss!.caught),
          (2, 3, true),
        );
        expect(g.encode(), direct.encode());
        expect((g.progressEvent! as CatchReport).member, same(m));
        final copy = (await GameBackup.decode(library().backupBytes(g)))
            .preview;
        final report = copy.progressEvent! as CatchReport;
        expect(report.member, same((full ? copy.box : copy.party).last));
        expect(
          (report.first, report.ball, report.member.level),
          (!repeat, 2, 13),
        );
        expect(copy.confirmProgress(report), isTrue);
        expect(copy.confirmProgress(report), isFalse);
        final saved = Game.read(copy.encode());
        expect(saved.progressEvent, isNull);
        expect(saved.caught, contains(163));
        expect(saved.balls[2], 1);
        expect(saved.companions.where((p) => p.id == 163), hasLength(1));
      }
    }
  });

  test(
    'Breakouts from zero to three shakes preserve enemy response, PP and RNG',
    () {
      final found = <int>{};
      for (int seed = 0; seed < 500 && found.length < 4; seed++) {
        final g = Game(0)
          ..party.add(battler(143, [33]))
          ..enemy = battler(158, [33])
          ..field = BattleField(seed);
        final direct = Game.read(g.encode())..toss(0);
        final steps = g.recordTurn(() => g.toss(0));
        final toss = steps.first.toss!;
        expect(g.encode(), direct.encode());
        if (toss.caught) continue;
        found.add(toss.shakes);
        expect(steps[1].kind, BattleStepKind.action);
        expect(steps[1].player, isFalse);
        expect(steps[1].toss, isNull);
        expect(g.enemy!.moves.pp(33), moveDex[33]!.maxPp - 1);
        expect(g.progressEvent, isNull);
        expect((g.turn, g.balls[0]), (2, 4));
      }
      expect(found, {0, 1, 2, 3});
    },
  );

  test('Stat changes and lesson are recorded once, including a failed save and a stale click', () {
    final g = levelGame();
    final before = g.encode();
    expect(
      () => g.acknowledgeExploration(persist: () => throw StateError('disk')),
      throwsStateError,
    );
    expect(g.encode(), before);
    expect(g.remainingEvents, 0);
    g.acknowledgeExploration();
    final copy = Game.read(g.encode());
    final up = copy.progressEvent! as LevelReport;
    expect((up.from, up.to), (20, 21));
    expect(up.before, Stat.values.map(mon(159, 19 * cost).stat));
    expect(up.after, Stat.values.map(copy.party.single.stat));
    expect(copy.confirmProgress(up), isTrue);
    expect(copy.confirmProgress(up), isFalse);
    final lesson = copy.progressEvent! as MoveLesson;
    expect((lesson.equipped, lesson.move.id), (false, 423));
    final old = copy.encode();
    expect(copy.confirmProgress(lesson, replace: 4), isFalse);
    expect(
      () => copy.confirmProgress(
        lesson,
        replace: 0,
        persist: () => throw StateError('disk'),
      ),
      throwsStateError,
    );
    expect(copy.encode(), old);
    final slots = lesson.member.moves;
    final oldMove = slots[0];
    expect(copy.confirmProgress(lesson, replace: 0), isTrue);
    expect(slots[0].id, 423);
    expect(slots.unlocked(oldMove.id), isTrue);
    expect(slots.pp(oldMove.id), oldMove.maxPp);
    expect(copy.confirmProgress(lesson, replace: 1), isFalse);
    expect(Game.read(copy.encode()).progressEvent, isNull);
    expect((copy.sessions, copy.points, copy.tickets), (1, 125, 1));
  });

  test('Only actual exploration levels are shown after a pause and battle', () {
    final g = Game(0);
    final m = mon(159, 20 * cost - 2000);
    g
      ..party.add(m)
      ..startExploration()
      ..tick(600)
      ..pauseExploration();
    m.earn(540);
    expect(m.permanentLevel, 21);
    g
      ..startExploration()
      ..tick(1500)
      ..acknowledgeExploration();
    expect(g.progressEvent, isNull);
    expect(m.permanentLevel, 21);
  });

  test('A gym freezes the move until it ends, then applies the level and auto-slot once', () {
    final m = mon(158, 5 * cost - 100);
    final g = Game(0)
      ..party.add(m)
      ..register(m, owned: true);
    expect(g.enterGym(gyms.first, [0]), isTrue);
    g
      ..startExploration()
      ..tick(1500)
      ..acknowledgeExploration();
    expect(g.progressEvent, isNull);
    expect(m.moves.unlocked(55), isFalse);
    final saved = Game.read(g.encode())..run();
    final up = saved.progressEvent! as LevelReport;
    expect((up.from, up.to), (5, 6));
    saved.confirmProgress(up);
    final lesson = saved.progressEvent! as MoveLesson;
    expect((lesson.move.id, lesson.equipped), (55, true));
    saved.confirmProgress(lesson);
    expect(saved.remainingEvents, 0);
    expect(saved.party.first.moves.knows(55), isTrue);
  });

  test('Old saves omit events. A dangling serial, unknown lesson or invalid stat list fails', () {
    final g = levelGame()..acknowledgeExploration();
    final data = jsonDecode(g.encode()) as Map<String, dynamic>;
    final entries = data.remove('progressEvents') as List;
    expect(Game.read(jsonEncode(data)).progressEvent, isNull);
    for (final bad in [
      {...entries.first as Map, 'serial': 9999},
      {
        ...entries.first as Map,
        'after': [1, 2],
      },
      {...entries.last as Map, 'move': 9999},
    ]) {
      data['progressEvents'] = [bad];
      expect(() => Game.read(jsonEncode(data)), throwsFormatException);
    }
  });

  testWidgets(
    'Throw is committed before the first frame. Restart goes straight to first registration',
    (tester) async {
      final lib = library();
      final g = captureGame();
      await tester.pumpWidget(PocketTime(lib, g));
      await tester.pumpAndSettle();
      await tap(tester, '볼 던지기');
      await tap(tester, '하이퍼볼');
      await tester.tap(find.text('던지기'));
      await tester.pump();
      expect(find.byKey(const ValueKey('thrown-ball')), findsOneWidget);
      expect(find.text('도감 첫 등록!'), findsNothing);
      expect(g.balls[2], 1);
      await tester.pump(const Duration(milliseconds: 1050));
      expect(find.textContaining('두근'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      final copy = Game.read(lib.saved!);
      await tester.pumpWidget(PocketTime(lib, copy));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('thrown-ball')), findsNothing);
      expect(find.text('도감 첫 등록!'), findsOneWidget);
      expect(find.text('파티 2번째 자리에 합류했어!'), findsOneWidget);
      await tap(tester, '확인');
      final saved = Game.read(lib.saved!);
      expect(saved.progressEvent, isNull);
      expect(
        (saved.balls[2], saved.party.length, saved.party.last.level),
        (1, 2, 13),
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('Reduced motion still shows a repeat catch sent to storage', (
    tester,
  ) async {
    final dispatcher = tester.binding.platformDispatcher;
    dispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
    addTearDown(dispatcher.clearAccessibilityFeaturesTestValue);
    final g = captureGame(full: true, repeat: true);
    await tester.pumpWidget(PocketTime(library(), g));
    await tester.pumpAndSettle();
    await tap(tester, '볼 던지기');
    await tap(tester, '하이퍼볼');
    await tester.tap(find.text('던지기'));
    await tester.pump();
    expect(find.text('건너뛰기'), findsNothing);
    expect(find.text('이미 등록한 포켓몬'), findsOneWidget);
    expect(find.textContaining('보관함으로 보냈어'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final lang in AppLanguage.values) {
    testWidgets(
      'Defer Take Down after the last party level-up in ${lang.name}',
      (tester) async {
        final lib = library()..languageCode = lang.name;
        final owl = mon(164, 26 * cost - 100);
        final equipped = owl.moves.equipped.map((m) => m.id).toList();
        final g = Game(nowSeconds());
        for (final member in [mon(160, 33 * cost), owl]) {
          g.party.add(member);
          g.register(member, owned: true);
        }
        g.startExploration();
        g.tick(g.last + g.focus);
        await tester.pumpWidget(PocketTime(lib, g));
        await tester.pumpAndSettle();
        await tap(tester, tr('결과 확인'));
        await tap(tester, tr('다음'));
        expect((g.progressEvent! as MoveLesson).move.id, 36);
        expect(find.text(tr('나중에')).hitTestable(), findsOneWidget);
        await tap(tester, tr('나중에'));
        expect(find.text(tr('탐험 시작')), findsOneWidget);
        final saved = Game.read(lib.saved!);
        expect(saved.progressEvent, isNull);
        final moves = saved.party.last.moves;
        expect(moves.equipped.map((m) => m.id), equipped);
        expect(moves.unlocked(36), isTrue);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets(
    'Level and move choice survive restart, save retry or defer without spending PP',
    (tester) async {
      for (final defer in [false, true]) {
        final lib = library();
        final g = levelGame();
        await tester.pumpWidget(PocketTime(lib, g));
        await tester.pumpAndSettle();
        await tap(tester, '결과 확인');
        expect(find.text('레벨 업!'), findsOneWidget);
        for (final stat in Stat.values) {
          expect(find.text(stat.label), findsOneWidget);
        }
        await tap(tester, '다음');
        await tester.pumpWidget(const SizedBox.shrink());
        final resumed = Game.read(lib.saved!);
        await tester.pumpWidget(PocketTime(lib, resumed));
        await tester.pumpAndSettle();
        expect(find.text('얼음엄니'), findsOneWidget);
        final moves = resumed.party.single.moves;
        final prev = moves[0];
        if (defer) {
          await tap(tester, '나중에');
        } else {
          await tap(tester, prev.name);
          lib.db.execute('PRAGMA query_only = ON');
          await tap(tester, '교체 확정');
          expect(moves[0].id, prev.id);
          expect(find.textContaining('저장 실패'), findsWidgets);
          lib.db.execute('PRAGMA query_only = OFF');
          await tap(tester, '교체 확정');
        }
        final saved = Game.read(lib.saved!);
        expect(saved.progressEvent, isNull);
        expect(saved.party.single.moves.knows(423), !defer);
        expect(saved.party.single.moves.unlocked(423), isTrue);
        expect(saved.party.single.moves.pp(prev.id), prev.maxPp);
        expect(saved.points, 125);
        await tester.pumpWidget(const SizedBox.shrink());
      }
    },
  );
}
