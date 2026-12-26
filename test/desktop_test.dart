import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data' show Uint32List;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_time/ai_usage.dart';
import 'package:pocket_time/desktop.dart';
import 'package:pocket_time/game.dart';
import 'package:pocket_time/main.dart';
import 'package:pocket_time/sprite.dart';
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

  Future<void> native(String method, Object? value) async {
    final message = channel.codec.encodeMethodCall(MethodCall(method, value));
    await messenger.handlePlatformMessage(channel.name, message, null);
  }

  PartnerFrame fakeFrame(int id, {int headInset = 0}) =>
      (pixels: Uint8List.fromList([id]), headInset: headInset);

  Future<void> open(WidgetTester tester) async {
    final desktop = DesktopPartner(
      lib,
      render: (look) async => fakeFrame(look.id),
    );
    await tester.pumpWidget(PocketTime(lib, game, desktop: desktop));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'Start hides, hover reads the clock, reopening stays locked until pause',
    (tester) async {
      final bubbles = <PartnerBubble>[];
      final desktop = DesktopPartner(
        lib,
        render: (look) async => fakeFrame(look.id, headInset: 48),
        renderBubble: (bubble) async {
          bubbles.add(bubble);
          return Uint8List(4);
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
      calls.clear();
      await native('hover', 4);
      await tester.pump(const Duration(milliseconds: 499));
      expect(bubbles, isEmpty);
      await native('hover', null);
      await tester.pump(const Duration(milliseconds: 5));
      expect(calls, isEmpty);
      await native('hover', 4);
      await tester.pump(const Duration(milliseconds: 499));
      expect(bubbles, isEmpty);
      await tester.pump(const Duration(milliseconds: 1));
      expect(bubbles.single, (remaining: 1500, ai: null, below: false));
      expect(calls.single.arguments, containsPair('headInset', 48));
      expect(find.text('예상 AI 보너스'), findsNothing);
      game.last = nowSeconds() - 3;
      await tester.pump(const Duration(seconds: 1));
      expect(bubbles.last.remaining, game.focus);
      await native('hover', null);
      expect(desktop.hovering, isFalse);
      expect(calls.last.arguments, isNull);
      expect(calls.map((c) => c.method), everyElement('bubble'));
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
      final bubbles = <PartnerBubble>[];
      final desktop = DesktopPartner(
        lib,
        render: (look) async => fakeFrame(look.id, headInset: 48),
        renderBubble: (bubble) async {
          bubbles.add(bubble);
          return Uint8List(4);
        },
      );
      await tester.pumpWidget(PocketTime(lib, game, desktop: desktop));
      await native('window', false);
      await native('hover', 23);
      await tester.pump(const Duration(milliseconds: 500));
      Future<void> waitFor(String rate) async {
        for (var i = 0; i < 100 && bubbles.last.ai?.bonus != rate; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump();
        }
        expect(bubbles.last.ai?.bonus, rate);
      }

      await waitFor('AI EXP +30%');
      expect(bubbles.last.ai?.tokens, '7,500 토큰');
      expect(bubbles.last.below, isTrue);
      await native('hover', null);
      expect(desktop.hovering, isFalse);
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
      await native('hover', 24);
      await tester.pump(const Duration(milliseconds: 500));
      expect(bubbles.last.below, isFalse);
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
      expect(desktop.hovering, isFalse);
      expect(find.text('예상 AI 보너스'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('Late bubble frames cannot reappear after exit or pause', (
    tester,
  ) async {
    final pending = <Completer<Uint8List>>[];
    final desktop = DesktopPartner(
      lib,
      render: (look) async => fakeFrame(look.id),
      renderBubble: (bubble) {
        pending.add(Completer<Uint8List>());
        return pending.last.future;
      },
    );
    void sync() => desktop.sync(game, reduced: false);
    desktop.listen(
      window: (_) {},
      action: (_) {},
      onSaveError: () {},
      onHover: sync,
    );
    game.startExploration();
    sync();
    await tester.pump();
    calls.clear();
    await native('hover', 38);
    await tester.pump(const Duration(milliseconds: 500));
    await native('hover', null);
    await native('hover', 100);
    await tester.pump(const Duration(milliseconds: 500));
    pending.first.complete(Uint8List(4));
    await tester.pump();
    expect(calls.single.arguments, isNull);
    game.pauseExploration();
    sync();
    pending.last.complete(Uint8List(4));
    await tester.pump();
    expect(
      calls.where((c) => c.method == 'bubble' && c.arguments != null),
      isEmpty,
    );
    expect(desktop.hovering, isFalse);
    game.startExploration();
    sync();
    await native('hover', 200);
    desktop.change('visibility');
    await tester.pump(const Duration(seconds: 1));
    expect(pending, hasLength(2));
    desktop.dispose();
  });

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
      final pending = <Completer<PartnerFrame>>[];
      final snapshots = <PartnerLook>[];
      final desktop = DesktopPartner(
        lib,
        render: (look) {
          snapshots.add(look);
          pending.add(Completer<PartnerFrame>());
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
      pending.last.complete(fakeFrame(7));
      pending.first.complete(fakeFrame(1));
      await Future<void>.delayed(Duration.zero);
      expect(calls.last.arguments, [7]);
      desktop.sync(Game(nowSeconds()), reduced: false);
      for (final item in pending.where((item) => !item.isCompleted)) {
        item.complete(fakeFrame(4));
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

  test(
    'Bubble has transparent corners and a tail pointing at the partner',
    () async {
      for (final below in [true, false]) {
        for (final ai in [null, (tokens: '7,500 토큰', bonus: 'AI EXP +30%')]) {
          final frame = await renderPartnerBubble((
            remaining: 1110,
            ai: ai,
            below: below,
          ));
          final h = ai == null ? 76 : 144;
          expect(frame, hasLength(336 * h * 4));
          int alpha(int x, int y) => frame[4 * (336 * y + x) + 3];
          expect(alpha(0, 0), 0);
          expect(alpha(335, h - 1), 0);
          expect(alpha(168, below ? 7 : h - 8), 255);
          expect(alpha(136, below ? 7 : h - 8), 0);
          expect(alpha(136, below ? h - 8 : 7), 255);
        }
      }
    },
  );

  Future<PartnerFrame> frame(
    int id, {
    int form = 0,
    bool exploring = false,
    bool finished = false,
    bool shiny = false,
    Uint8List? custom,
  }) => renderPartner((
    id: id,
    form: form,
    shiny: shiny,
    exploring: exploring,
    finished: finished,
    custom: custom,
  ));

  test('Every bundled form fits at 4x, including shiny and completed frames', () async {
    var count = 0;
    for (var id = 1; id <= speciesCount; id++) {
      for (var form = 0; form < forms(id).length; form++) {
        final path = assetPath(id, form);
        final sprite = await Sprite.load(path);
        for (final shiny in [false, true]) {
          final image = shiny ? sprite.shinyImage : sprite.image;
          final src = Uint32List.sublistView(
            (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!,
          );
          final actual = await frame(
            id,
            form: form,
            shiny: shiny,
            exploring: !shiny,
            finished: shiny,
          );
          final pixels = Uint32List.sublistView(actual.pixels);
          expect(pixels, hasLength(336 * 304));
          // Four logical pixels per dot, with two backing samples per axis.
          final width = image.width * 8, height = image.height * 8;
          final left = (336 - width) ~/ 2;
          final top = (shiny ? 300 : 246) - height;
          expect(left, greaterThanOrEqualTo(8), reason: path);
          expect(top, greaterThanOrEqualTo(shiny ? 60 : 6), reason: path);
          expect(actual.headInset, 120 - image.height * 4, reason: path);
          for (int y = 0; y < height; y++) {
            final sourceRow = (y ~/ 8) * image.width;
            final destRow = (top + y) * 336 + left;
            for (int x = 0; x < width; x++) {
              if (src[sourceRow + x ~/ 8] != pixels[destRow + x]) {
                fail(
                  '$path shiny=$shiny at ($x, $y) was clipped, resampled or covered',
                );
              }
            }
          }
        }
        count++;
      }
    }
    expect(count, 579);
  }, timeout: const Timeout(Duration(minutes: 2)));

  test(
    'Oversized user art fits inside the sprite area without cropping',
    () async {
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawColor(const Color(0xff00ff00), BlendMode.src);
      final picture = recorder.endRecording();
      final image = await picture.toImage(80, 40);
      final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
      image.dispose();
      picture.dispose();
      final custom = await frame(158, custom: Uint8List.sublistView(bytes));
      expect(custom.headInset, 40);
      int alpha(int x, int y) => custom.pixels[4 * (336 * y + x) + 3];
      expect(alpha(7, 86), 0);
      expect(alpha(8, 86), 255);
      expect(alpha(327, 245), 255);
      expect(alpha(328, 245), 0);
      expect(alpha(8, 246), 0);
    },
  );

  test(
    'Shiny desktop partners only change color and keep the same hit area',
    () async {
      for (final id in [155, 158, 159, 160]) {
        final normal = await frame(id);
        final shiny = await frame(id, shiny: true);
        expect(shiny.headInset, normal.headInset);
        var changed = false;
        for (var i = 0; i < normal.pixels.length; i += 4) {
          if (normal.pixels[i + 3] != shiny.pixels[i + 3]) {
            fail('Shiny $id changed the silhouette at pixel ${i ~/ 4}');
          }
          changed |=
              normal.pixels[i] != shiny.pixels[i] ||
              normal.pixels[i + 1] != shiny.pixels[i + 1] ||
              normal.pixels[i + 2] != shiny.pixels[i + 2];
        }
        expect(changed, isTrue, reason: 'Expected shiny colors for $id');
      }
    },
  );

  test('Rendered surface has transparent margins and only labels active exploration', () async {
    final walking = (await frame(155, exploring: true)).pixels;
    final paused = (await frame(155)).pixels;
    final finished = await frame(155, finished: true);
    expect(walking, hasLength(336 * 304 * 4));
    int alpha(Uint8List pixels, int x, int y) => pixels[4 * (y * 336 + x) + 3];
    expect(alpha(walking, 0, 0), 0);
    expect(alpha(walking, 168, 276), greaterThan(200));
    expect(alpha(paused, 168, 276), 0);
    expect(alpha(finished.pixels, 168, 28 + 2 * finished.headInset), 255);
    expect(alpha(paused, 168, 3), 0);
    expect(paused.take(336 * 246 * 4).where((a) => a > 0), isNotEmpty);
    expect(paused.skip(336 * 246 * 4).every((a) => a == 0), isTrue);
  });
}
