import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pocket_time/game.dart';
import 'package:pocket_time/main.dart';
import 'package:pocket_time/storage.dart';
import 'package:sqlite3/sqlite3.dart' show sqlite3;

void main() {
  late Library lib;
  late Game game;
  setUp(() {
    final db = sqlite3.openInMemory();
    lib = Library(db)
      ..shellName = 'honey'
      ..chooseVariant(6, 1);
    db.execute("INSERT INTO images VALUES(493, 'front', X'1020')");
    // Keep real-time exploration ticks out of byte-for-byte save comparisons.
    game = Game(nowSeconds() + 60)
      ..start(2, 1)
      ..points = 415
      ..tickets = 9
      ..sessions = 5
      ..startExploration()
      ..pauseExploration()
      ..encounter();
    game.badges[2] = 3;
    game.box.add(Member(6, true, 10, List.filled(6, 8)));
    game.register(game.box.first, owned: true);
    game.retries[150] = nowSeconds() + 100;
    lib.save(game.encode());
  });
  tearDown(() => lib.db.dispose);

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.tap(find.text(text).first);
    await tester.pumpAndSettle();
  }

  Future<void> openReset(WidgetTester tester) async {
    await tester.pumpWidget(PocketTime(lib, game));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('설정 열기'));
    await tester.pumpAndSettle();
    await tap(tester, '데이터 초기화');
    expect(find.text('기록 지우고 새로 시작'), findsOneWidget);
  }

  testWidgets('Opening, cancelling and going back keep the original save', (
    tester,
  ) async {
    final before = lib.saved;
    await openReset(tester);
    expect(lib.saved, before);
    await tap(tester, '취소');
    await tap(tester, '데이터 초기화');
    await tester.tap(find.byTooltip('뒤로'));
    await tester.pumpAndSettle();
    expect(find.text('데이터 초기화'), findsOneWidget);
    expect(lib.saved, before);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'Reset clears battle and collection but keeps all artwork and preferences',
    (tester) async {
      await openReset(tester);
      await tap(tester, '기록 지우고 새로 시작');
      expect(find.text('첫 파트너를 골라 줘'), findsOneWidget);
      final fresh = Game.read(lib.saved!);
      expect(lib.saved, Game(fresh.last).encode());
      expect(lib.shellName, 'honey');
      expect(lib.variant(6), 1);
      expect(
        lib.db.select('SELECT hex(bytes) AS data FROM images').single['data'],
        '1020',
      );
      await tester.tap(find.byTooltip('설정 열기'));
      await tester.pumpAndSettle();
      expect(find.text('진행 기록 없음'), findsOneWidget);
      await tap(tester, '데이터 초기화');
      expect(find.text('기록 지우고 새로 시작'), findsNothing);
      await tap(tester, '홈');
      await tap(tester, '선택');
      final restarted = Game.read(lib.saved!);
      expect(restarted.party.single.id, 1);
      expect(restarted.party.single.level, 5);
      expect(restarted.caught, {1});
      expect(restarted.free, isTrue);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(PocketTime(lib, restarted));
      await tester.pumpAndSettle();
      expect(find.text('탐험 시작'), findsOneWidget);
      expect(restarted.exploring, isFalse);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('Write failure leaves the current battle playable', (
    tester,
  ) async {
    final before = lib.saved;
    await openReset(tester);
    lib.db.execute('PRAGMA query_only = ON');
    await tap(tester, '기록 지우고 새로 시작');
    expect(find.text('저장에 실패해서 기존 기록을 유지했어.'), findsOneWidget);
    expect(lib.saved, before);
    await tap(tester, '취소');
    await tap(tester, '배틀');
    expect(find.text('볼 던지기'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
