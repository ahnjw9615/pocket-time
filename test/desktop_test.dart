import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_time/ai_usage.dart';
import 'package:pocket_time/desktop.dart';
import 'package:pocket_time/game.dart';
import 'package:pocket_time/main.dart';
import 'package:pocket_time/storage.dart';
import 'package:sqlite3/sqlite3.dart' show sqlite3;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = DesktopPartner.channel;
  const window = MethodChannel('pocket_time/window');
  late List<MethodCall> windowCalls;
  late Library lib;
  late Game game;
  late List<MethodCall> calls;

  setUp(() {
    lib = Library(sqlite3.openInMemory());
    game = Game(nowSeconds())..start(1, 2);
    calls = [];
    windowCalls = [];
    messenger.setMockMethodCallHandler(window, (call) async {
      windowCalls.add(call);
      return null;
    });
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    messenger.setMockMethodCallHandler(window, null);
    lib.db.dispose();
  });

  Future<void> native(String method, Object value) async {
    final message = channel.codec.encodeMethodCall(MethodCall(method, value));
    await messenger.handlePlatformMessage(channel.name, message, null);
  }

  Future<void> open(WidgetTester tester) async {
    final desktop = DesktopPartner(
      lib,
      render: (look) async => Uint8List.fromList([look.id]),
    );
    await tester.pumpWidget(PocketTime(lib, game, desktop: desktop));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'Start hides, hover reads the clock, reopening stays locked until pause',
    (tester) async {
      final looks = <PartnerLook>[];
      final desktop = DesktopPartner(
        lib,
        render: (look) async {
          looks.add(look);
          return Uint8List.fromList([look.id]);
        },
      );
      game.last = nowSeconds() + 60;
      await tester.pumpWidget(PocketTime(lib, game, desktop: desktop));
      await tester.pumpAndSettle();
      await tester.tap(find.text('탐험 시작'));
      await tester.pumpAndSettle();
      expect(windowCalls.map((c) => c.method), ['close', 'compact']);
      expect(windowCalls.last.arguments, [328, 392]);
      expect(Game.read(lib.saved!).exploring, isTrue);
      await native('window', false);
      await native('hover', true);
      expect(looks.last.remaining, 1500);
      expect(looks.last.ai, isNull);
      expect(find.text('예상 AI 보너스'), findsNothing);
      game.last = nowSeconds() - 3;
      await tester.pump(const Duration(seconds: 1));
      expect(looks.last.remaining, game.focus);
      await native('hover', false);
      expect(looks.last.remaining, isNull);
      await native('window', true);
      await tester.pumpAndSettle();
      expect(find.text('상점'), findsNothing);
      await tester.tap(find.text('계속 탐험'));
      await tester.pumpAndSettle();
      expect(game.exploring, isTrue);
      expect(windowCalls.last.method, 'close');
      await native('window', false);
      await native('window', true);
      await tester.pumpAndSettle();
      await tester.tap(find.text('일시 정지하고 열기'));
      await tester.pumpAndSettle();
      expect(windowCalls.last.arguments, [0, 0]);
      expect(Game.read(lib.saved!).exploration, ExplorationState.paused);
      expect(find.text('상점'), findsOneWidget);
      await tester.tap(find.text('탐험 재개'));
      await tester.pumpAndSettle();
      expect(windowCalls.where((c) => c.method == 'close'), hasLength(3));
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Hidden timer refreshes hover and the compact panel shares the same preview',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(328, 392);
      final dir = Directory.systemTemp.createTempSync('pt_hover');
      addTearDown(() => dir.deleteSync(recursive: true));
      lib.setAiFolder(AiTool.codex, dir.path);
      lib.setAiFolder(AiTool.claude, dir.path);
      final now = nowSeconds();
      final stamp = DateTime.fromMillisecondsSinceEpoch(
        (now - 20) * 1000,
        isUtc: true,
      ).toIso8601String();
      String event(int amount) => jsonEncode({
        'timestamp': stamp,
        'type': 'event_msg',
        'payload': {
          'type': 'token_count',
          'info': {
            'last_token_usage': {'input_tokens': amount, 'output_tokens': 0},
          },
        },
      });
      final log = File('${dir.path}/rollout-test.jsonl');
      log.writeAsStringSync('${event(5000)}\n');
      File('${dir.path}/test.jsonl').writeAsStringSync(
        jsonEncode({
          'timestamp': stamp,
          'type': 'assistant',
          'message': {
            'id': 'abc',
            'usage': {'input_tokens': 2500, 'output_tokens': 0},
          },
        }),
      );
      game
        ..last = now - 390
        ..startExploration();
      final looks = <PartnerLook>[];
      final desktop = DesktopPartner(
        lib,
        render: (look) async {
          looks.add(look);
          return Uint8List.fromList([look.id]);
        },
      );
      await tester.pumpWidget(PocketTime(lib, game, desktop: desktop));
      await native('window', false);
      await native('hover', true);
      Future<void> waitFor(String rate) async {
        for (var i = 0; i < 100 && looks.last.ai?.bonus != rate; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump();
        }
        expect(looks.last.ai?.bonus, rate);
      }

      await waitFor('AI EXP +30%');
      expect(looks.last.ai?.tokens, '7,500 토큰');
      await native('hover', false);
      expect(looks.last.ai, isNull);
      await native('window', true);
      await tester.pumpAndSettle();
      expect(find.text('+30%'), findsOneWidget);
      expect(find.text('7,500 토큰'), findsOneWidget);
      expect(
        find.textContaining('Codex  5,000  ·  Claude Code  2,500'),
        findsOneWidget,
      );
      expect(find.text('+40%까지 2,500토큰 남음'), findsOneWidget);
      expect(game.rewards.aiUsage, isNull);
      await native('window', false);
      await native('hover', true);
      final start = game.last;
      for (final (seconds, amount, rate) in [
        (10, 2500, '+40%'),
        (20, 20000, 'MAX +50%'),
      ]) {
        log.writeAsStringSync('${event(amount)}\n', mode: FileMode.append);
        game.tick(start + seconds);
        await native('window', false);
        await waitFor('AI EXP $rate');
        await native('window', true);
        await tester.pumpAndSettle();
        expect(find.text(rate), findsOneWidget);
        expect(
          find.text(
            seconds == 10 ? '+50%까지 20,000토큰 남음' : '최대 보너스 달성 · 탐험 완료 시 지급',
          ),
          findsOneWidget,
        );
        expect(game.rewards.aiUsage, isNull);
      }
      expect(game.rewards.growth.values.single.aiXp, 0);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('일시 정지하고 열기'));
      await tester.pumpAndSettle();
      expect(game.exploring, isFalse);
      expect(looks.last.ai, isNull);
      expect(find.text('예상 AI 보너스'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Result survives restart, failed write and retry without paying twice',
    (tester) async {
      final now = nowSeconds();
      game = Game(now - 1900)
        ..start(1, 2)
        ..startExploration();
      await open(tester);
      expect(game.points, 125);
      expect(Game.read(lib.saved!).hasResult, isTrue);
      await tester.pumpWidget(const SizedBox.shrink());
      game = Game.read(lib.saved!);
      await open(tester);
      expect(find.text('+4,050'), findsOneWidget);
      expect(find.text('+125pt'), findsOneWidget);
      expect(find.text('+1장'), findsOneWidget);
      expect(find.text('+2'), findsOneWidget);
      lib.db.execute('PRAGMA query_only = ON');
      await tester.tap(find.text('결과 확인'));
      await tester.pumpAndSettle();
      expect(find.text('결과 확인'), findsOneWidget);
      expect(find.textContaining('저장 실패'), findsOneWidget);
      lib.db.execute('PRAGMA query_only = OFF');
      await tester.tap(find.text('결과 확인'));
      await tester.pumpAndSettle();
      final restored = Game.read(lib.saved!);
      expect(
        (
          restored.points,
          restored.tickets,
          restored.sessions,
          restored.hasResult,
        ),
        (125, 1, 1, false),
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Hidden timer settles once and marks the result without showing a window',
    (tester) async {
      game.startExploration();
      await open(tester);
      await native('window', false);
      game.last = nowSeconds() - 1200;
      game.pointTime = game.ticketTime = 0;
      game.focus = 60;
      final xp = game.party.first.xp;
      await tester.pump(const Duration(seconds: 1));
      expect(game.sessions, 1);
      expect(Game.read(lib.saved!).exploring, isFalse);
      expect(calls.map((c) => c.method), [
        'configure',
        'image',
        'configure',
        'image',
      ]);
      expect(calls[2].arguments, containsPair('walking', false));
      for (int i = 0; i < 3; i++) {
        await native('window', true);
        await native('window', false);
      }
      await native('window', true);
      await tester.pumpAndSettle();
      final saved = Game.read(lib.saved!);
      expect(saved.sessions, 1);
      expect(saved.points, 75);
      expect((saved.tickets, saved.ticketTime), (0, 60));
      expect(saved.party.first.xp - xp, 162);
      expect(calls.map((c) => c.method), [
        'configure',
        'image',
        'configure',
        'image',
      ]);
      expect(find.text('탐험 완료!'), findsOneWidget);
      expect(find.text('결과 확인'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Tray and settings share pin, visibility, position and explicit quit',
    (tester) async {
      await open(tester);
      await tester.tap(find.byTooltip('설정 열기'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('바탕화면 파트너'));
      await tester.pumpAndSettle();
      await native('position', [-430, 200]);
      await native('action', 'pin');
      await tester.pumpAndSettle();
      expect(find.text('고정 해제'), findsOneWidget);
      await tester.tap(find.text('크게'));
      await tester.pumpAndSettle();
      expect(calls.last.arguments, containsPair('scale', 125));
      await tester.tap(find.text('파트너 숨기기'));
      await tester.pumpAndSettle();
      expect(find.text('파트너 표시'), findsOneWidget);
      expect(calls.last.arguments, containsPair('visible', false));
      expect(calls.last.arguments, containsPair('pinned', true));
      await tester.pumpWidget(const SizedBox.shrink());
      await open(tester);
      final restored = calls[calls.length - 2].arguments;
      expect(restored, containsPair('x', -430));
      expect(restored, containsPair('y', 200));
      expect(restored, containsPair('visible', false));
      expect(restored, containsPair('pinned', true));
      expect(restored, containsPair('scale', 125));
      await native('action', 'reset');
      expect(DesktopPartner(lib).position, isNull);
      await native('action', 'quit');
      expect(calls.last.method, 'quit');
      expect(Game.read(lib.saved!).party.single.id, game.party.single.id);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('Quit fails safely when SQLite cannot persist the game', (
    tester,
  ) async {
    await open(tester);
    lib.db.execute('PRAGMA query_only = ON');
    await native('action', 'quit');
    await tester.pump();
    expect(calls.last.method, 'show');
    expect(find.text('저장 실패'), findsOneWidget);
    lib.db.execute('PRAGMA query_only = OFF');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test(
    'Switch, custom art, shiny, pause and reset invalidate stale decodes',
    () async {
      final pending = <Completer<Uint8List>>[];
      final snapshots = <PartnerLook>[];
      final desktop = DesktopPartner(
        lib,
        render: (look) {
          snapshots.add(look);
          pending.add(Completer<Uint8List>());
          return pending.last.future;
        },
      );
      addTearDown(desktop.dispose);
      void sync() => desktop.sync(game, reduced: false);
      game.startExploration();
      sync();
      game.tick(game.last + 300);
      sync();
      expect(pending, hasLength(1));
      game.party.add(Member(6, true, 0, List.filled(6, 1)));
      game.partner(1);
      sync();
      expect(snapshots.last.shiny, isTrue);
      expect(snapshots.last.id, 6);
      lib.chooseVariant(6, 1);
      sync();
      expect(snapshots.last.form, 1);
      lib.db.execute("INSERT INTO images VALUES (6,'shiny',?)", [
        Uint8List.fromList([3]),
      ]);
      lib.keys.add((6, Pose.shiny));
      sync();
      expect(snapshots.last.custom, [3]);
      game.pauseExploration();
      sync();
      expect(snapshots.last.exploring, isFalse);
      pending.last.complete(Uint8List.fromList([7]));
      pending.first.complete(Uint8List.fromList([1]));
      await Future<void>.delayed(Duration.zero);
      expect(calls.last.arguments, [7]);
      desktop.sync(Game(nowSeconds()), reduced: false);
      for (final item in pending.where((item) => !item.isCompleted)) {
        item.complete(Uint8List.fromList([4]));
      }
      await Future<void>.delayed(Duration.zero);
      expect(calls.map((c) => c.method), [
        'configure',
        'configure',
        'image',
        'image',
      ]);
      expect(calls.last.arguments, isNull);
    },
  );

  test('Rendered surface has transparent margins and only labels active exploration', () async {
    Future<Uint8List> frame(
      bool exploring, {
      bool finished = false,
      int? remaining,
    }) => renderPartner((
      id: 158,
      form: 0,
      shiny: false,
      exploring: exploring,
      finished: finished,
      remaining: remaining,
      ai: null,
      custom: null,
    ));
    final walking = await frame(true);
    final paused = await frame(false);
    final finished = await frame(false, finished: true);
    final hovered = await frame(true, remaining: 134);
    expect(
      hovered.skip(224 * 186 * 4),
      isNot(orderedEquals(walking.skip(224 * 186 * 4))),
    );
    expect(walking, hasLength(224 * 240 * 4));
    int alpha(Uint8List pixels, int x, int y) => pixels[4 * (y * 224 + x) + 3];
    expect(alpha(walking, 0, 0), 0);
    expect(alpha(walking, 112, 212), greaterThan(200));
    expect(alpha(paused, 112, 212), 0);
    expect(alpha(finished, 112, 28), 255);
    expect(alpha(paused, 112, 3), 0);
    expect(paused.take(224 * 182 * 4).where((a) => a > 0), isNotEmpty);
    expect(paused.skip(224 * 186 * 4).every((a) => a == 0), isTrue);
  });
}
