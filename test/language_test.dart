import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pocket_time/catalog.dart';
import 'package:pocket_time/desktop.dart';
import 'package:pocket_time/game.dart';
import 'package:pocket_time/i18n.dart';
import 'package:pocket_time/localized_names.dart';
import 'package:pocket_time/main.dart';
import 'package:pocket_time/messages.dart';
import 'package:pocket_time/storage.dart';
import 'package:sqlite3/sqlite3.dart' show sqlite3;

void main() {
  final hangul = RegExp('[가-힣]');
  final placeholder = RegExp(r'\{\d+\}');
  List<String> placeholders(String text) =>
      placeholder.allMatches(text).map((m) => m[0]!).toList()..sort();

  test('All translations retain their arguments and use the target script', () {
    for (final group in [
      localizedNames,
      messages,
      leaderNames,
      badgeNames,
      gymCities,
      gymTips,
    ]) {
      for (final entry in group.entries) {
        for (final text in [entry.value.$1, entry.value.$2]) {
          expect(text, isNotEmpty, reason: entry.key);
          expect(
            placeholders(text),
            placeholders(entry.key),
            reason: entry.key,
          );
          expect(text, isNot(matches(hangul)), reason: entry.key);
        }
      }
    }
    language = AppLanguage.en;
    expect(tr('+{0}%까지 {1}토큰 남음', [40, '2,500']), '2,500 tokens to +40%');
    expect(tr('저장 완료 · {0}', ['{1}.ptbackup']), 'Saved · {1}.ptbackup');
    expect(Status.poison.label, 'Poisoned');
    expect(term('독'), 'Poison');
    expect(Stat.defense.label, 'Defense');
    expect(moveDex[182]!.name, 'Protect');
  });

  test('System preferences use the first supported language and fall back to English', () {
    expect(AppLanguage.resolve(null, ['fr', 'ja', 'ko']), AppLanguage.ja);
    expect(AppLanguage.resolve('ko', ['en']), AppLanguage.ko);
    expect(AppLanguage.resolve('obsolete', ['fr']), AppLanguage.en);
  });

  test('Names, types, shops, gyms and effects use the selected language', () {
    for (final lang in [AppLanguage.en, AppLanguage.ja]) {
      language = lang;
      final names = [
        for (int id = 1; id <= speciesCount; id++) ...[
          speciesName(id),
          ...catalog[id].types.split(' · ').map(term),
        ],
        for (final move in moveDex.values) move.name,
        for (final ability in Ability.values) ability.displayName,
        for (final e in Effect.values) e.label,
        for (final s in Status.values) s.label,
        for (final shelf in shopCatalog.entries) ...[
          shelf.key.label,
          for (final product in shelf.value) ...[
            product.name,
            product.description,
          ],
        ],
        for (final area in habitats.expand((areas) => areas)) area.name,
        for (final gym in gyms) ...[gym.name, gym.city, gym.badge, gym.tactic],
      ];
      expect(names.where(hangul.hasMatch), isEmpty);
      expect(speciesName(159), lang == AppLanguage.en ? 'Croconaw' : 'アリゲイツ');
      expect(
        moveDex[55]!.name,
        lang == AppLanguage.en ? 'Water Gun' : 'みずでっぽう',
      );
      expect(gyms.first.name, lang == AppLanguage.en ? 'Brock' : 'タケシ');
      expect(gyms.first.badge, lang == AppLanguage.en ? 'Boulder' : 'グレー');
      expect(typeEffectiveness('물', 4), 2);
    }
  });

  test('Search handles both kana, names and types without revealing unseen species', () {
    final g = Game(nowSeconds())..start(0, 0);
    final page = DexPage(g);
    for (final query in [
      '이상해씨',
      'bULBasaur',
      'フシギダネ',
      'ふしぎだね',
      'くさ',
      'GRASS',
    ]) {
      expect(page.search(DexFilter.all, query), contains(1), reason: query);
    }
    expect(page.search(DexFilter.all, 'Ivysaur'), isEmpty);
    expect(page.search(DexFilter.all, '#002'), contains(2));
  });

  test(
    'Changing language keeps a mid-battle save and its rule keys intact',
    () {
      final g = Game(nowSeconds(), random: Random(41))
        ..start(0, 0)
        ..encounter();
      final save = g.encode();
      final original = g.matchup(g.party.first.moves[0]);
      for (final lang in AppLanguage.values) {
        language = lang;
        final game = Game.read(save);
        expect(game.encode(), save);
        expect(game.matchup(game.party.first.moves[0]), original);
        final steps = game.recordTurn(() => game.attack(0));
        final details = steps.expand((step) => step.details);
        expect(details, isNotEmpty);
        expect(
          details.where(hangul.hasMatch),
          lang == AppLanguage.ko ? isNotEmpty : isEmpty,
        );
      }
    },
  );

  Future<void> tap(WidgetTester t, String title) async {
    await t.tap(find.text(title).first);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull, reason: title);
  }

  testWidgets(
    'The picker updates UI and native menus, persists locally, and follows system changes',
    (t) async {
      final lib = Library(sqlite3.openInMemory());
      addTearDown(lib.db.dispose);
      final g = Game(nowSeconds());
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final configs = <Map>[];
      messenger.setMockMethodCallHandler(DesktopPartner.channel, (call) async {
        if (call.method == 'configure') configs.add(call.arguments as Map);
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(DesktopPartner.channel, null),
      );
      t.binding.platformDispatcher.localesTestValue = const [
        Locale('en', 'GB'),
      ];
      await t.pumpWidget(PocketTime(lib, g, desktop: DesktopPartner(lib)));
      await t.pumpAndSettle();
      expect(find.text('Bulbasaur'), findsOneWidget);
      expect(configs.last['menu']['quit'], 'Quit');
      await tap(t, 'English');
      await tap(t, '日本語');
      expect(lib.languageCode, 'ja');
      expect(configs.last['menu']['quit'], 'アプリを終了');
      await tap(t, 'ホームへ');
      expect(find.text('フシギダネ'), findsOneWidget);
      await t.pumpWidget(const SizedBox.shrink());
      await t.pumpWidget(PocketTime(lib, g));
      await t.pumpAndSettle();
      expect(find.text('フシギダネ'), findsOneWidget);
      await t.tap(find.byTooltip('設定を開く'));
      await t.pumpAndSettle();
      await tap(t, '日本語');
      await tap(t, 'システム');
      expect(lib.languageCode, isNull);
      expect(find.text('System'), findsOneWidget);
      t.binding.platformDispatcher.localesTestValue = const [Locale('ko')];
      await t.pumpAndSettle();
      expect(find.text('시스템 설정'), findsOneWidget);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );

  for (final lang in [AppLanguage.en, AppLanguage.ja]) {
    testWidgets(
      '${lang.name} fits the console through an expedition and battle',
      (t) async {
        final lib = Library(sqlite3.openInMemory())..languageCode = lang.name;
        addTearDown(lib.db.dispose);
        final g = Game(nowSeconds(), random: Random(4));
        await t.pumpWidget(PocketTime(lib, g));
        await t.pumpAndSettle();
        Future<void> press(String key) async {
          await tap(t, tr(key));
          final extra = t
              .widgetList<Text>(find.byType(Text))
              .map((w) => w.data ?? '')
              .where(hangul.hasMatch);
          expect(extra, isEmpty, reason: key);
        }

        await press('선택');
        await press('탐험 시작');
        await press('일시 정지하고 열기');
        await press('파티');
        await tap(t, speciesName(1));
        await press('기술 관리');
        await press('도감');
        await press('상점');
        await press('센터');
        expect(find.text(tr('설정')), findsNothing);
        await t.tap(find.byTooltip(tr('설정 열기')));
        await t.pumpAndSettle();
        await press('AI 경험치');
        await press('돌아가기');
        await press('백업 · 복원');
        await press('배틀');
        await tap(t, tr('체육관  ·  {0}번째 관장', [1]));
        await press('기술 보기');
        await press('배틀');
        await press('첫 야생 조우  ·  무료');
        await press('볼 던지기');
        await press('돌아가기');
        await press('도망');
        await press('홈');
        await press('탐험 재개');
        g.last = nowSeconds() - g.focus;
        await t.pump(const Duration(seconds: 1));
        await t.pumpAndSettle();
        expect(find.text(tr('탐험 완료!')), findsOneWidget);
        await press('결과 확인');
        await t.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}
