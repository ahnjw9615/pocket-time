import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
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
  late Library lib;
  late Game game;
  late List<MethodCall> calls;

  setUp(() {
    lib = Library(sqlite3.openInMemory());
    game = Game(nowSeconds())..start(1, 2);
    calls = [];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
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

  testWidgets('Hiding and reopening repeatedly uses one clock and one image', (
    tester,
  ) async {
    await open(tester);
    await native('window', false);
    game.last = nowSeconds() - 1200;
    game.pointTime = game.ticketTime = 0;
    game.focusing = true;
    game.focus = 60;
    final xp = game.party.first.xp;
    final start = game.last;
    await tester.pump(const Duration(seconds: 1));
    expect(game.sessions, 1);
    for (int i = 0; i < 3; i++) {
      await native('window', true);
      await native('window', false);
    }
    await native('window', true);
    await tester.pumpAndSettle();
    final saved = Game.read(lib.saved!);
    expect(saved.sessions, 1);
    expect(saved.points, 40 + 75);
    expect(saved.tickets, 1);
    expect(saved.party.first.xp - xp, (saved.last - start) * 3);
    expect(calls.map((c) => c.method), ['configure', 'image']);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'Tray and settings share pin, visibility, position and explicit quit',
    (tester) async {
      await open(tester);
      await tester.tap(find.text('설정'));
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
      game.exploring = false;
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
      expect(calls.map((c) => c.method), ['configure', 'image', 'image']);
      expect(calls.last.arguments, isNull);
    },
  );

  test('Rendered surface has transparent margins and only labels active exploration', () async {
    Future<Uint8List> frame(bool exploring) => renderPartner((
      id: 158,
      form: 0,
      shiny: false,
      exploring: exploring,
      custom: null,
    ));
    final walking = await frame(true);
    final paused = await frame(false);
    expect(walking, hasLength(224 * 240 * 4));
    int alpha(Uint8List pixels, int x, int y) => pixels[4 * (y * 224 + x) + 3];
    expect(alpha(walking, 0, 0), 0);
    expect(alpha(walking, 112, 212), greaterThan(200));
    expect(alpha(paused, 112, 212), 0);
    expect(paused.take(224 * 182 * 4).where((a) => a > 0), isNotEmpty);
    expect(paused.skip(224 * 186 * 4).every((a) => a == 0), isTrue);
  });
}
