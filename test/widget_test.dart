import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pocket_time/game.dart';
import 'package:pocket_time/main.dart';
import 'package:pocket_time/storage.dart';
import 'package:sqlite3/sqlite3.dart' show sqlite3;

void main() {
  testWidgets('Starter, timer, management, battle and party fit the display', (
    tester,
  ) async {
    final library = Library(sqlite3.openInMemory());
    addTearDown(library.db.dispose);
    final game = Game(nowSeconds(), random: Random(4));
    await tester.pumpWidget(PocketTime(library, game));
    await tester.pumpAndSettle();
    Future<void> tap(String title) async {
      await tester.tap(find.text(title).first);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: title);
    }

    await tap('내 도트 가져오기');
    await tap('이로치');
    await tap('배틀 미리보기');
    await tap('일반');
    await tap('관리로');
    await tap('홈');
    await tap('선택');
    await tap('집중 시작');
    await tap('일시 정지');
    await tap('관동 · 1번도로  ›');
    await tap('성도');
    await tap('돌아가기');
    await tap('첫 조우 무료');
    await tap('첫 야생 조우  ·  무료');
    expect(game.enemy, isNotNull);
    await tap('몸통박치기');
    await tap('볼 던지기');
    await tap('돌아가기');
    await tap('도망');
    await tap('전설 · 환상 조우');
    await tap('돌아가기');
    for (int i = 2; i <= 7; i++) {
      (i > 6 ? game.box : game.party).add(Member.roll(i, Random(i)));
    }
    await tap('파티');
    await tap('이상해씨');
    final starter = game.party.first;
    expect(find.text('성격  ${starter.natureName}'), findsOneWidget);
    for (final title in ['종족값', '개체값', '노력치', '실제']) {
      expect(find.text(title), findsOneWidget);
    }
    for (final stat in Stat.values) {
      final arrow = switch (starter.natureEffect(stat)) {
        1 => '↑',
        -1 => '↓',
        _ => '',
      };
      expect(find.text(stat.label), findsWidgets);
      expect(find.text('${starter.stat(stat)}$arrow'), findsWidgets);
    }
    await tap('파티로');
    await tap('보관함  ›');
    await tap('돌아가기');
    await tap('도감');
    await tap('일반');
    await tap('상점');
    await tap('센터');
    await tap('설정');
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
