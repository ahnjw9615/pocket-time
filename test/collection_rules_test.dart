import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pocket_time/game.dart';
import 'package:pocket_time/main.dart';
import 'package:pocket_time/storage.dart';
import 'package:sqlite3/sqlite3.dart' show sqlite3;

Member add(
  Game g,
  int id, {
  bool shiny = false,
  bool box = false,
  int level = 14,
}) {
  final m = Member(
    id,
    shiny,
    (level - 1) * Member.levelCost,
    List.filled(6, 21),
  );
  (box ? g.box : g.party).add(m);
  g.register(m, owned: true);
  return m;
}

Game fresh() => Game(nowSeconds(), random: Random(7))..start(0, 0);

void main() {
  test('Generation totals count species once and holdings per individual', () {
    final g = fresh();
    add(g, 1, shiny: true, box: true);
    add(g, 151);
    add(g, 152, box: true);
    add(g, 251, box: true);
    add(g, 252, box: true);
    add(g, 386, box: true);
    add(g, 387, box: true);
    add(g, 493, box: true);
    g.register(Member(158, true, 0, List.filled(6, 5)));
    for (final (i, total) in [151, 100, 135, 107].indexed) {
      final section = DexPage(g, generation: i + 1);
      expect(section.total, total);
      expect(section.collected, 2);
      expect(section.progress, 2 / total);
      expect(section.discovered, i == 1 ? 3 : 2);
      expect(section.held, i == 0 ? 3 : 2);
      expect(section.shinyCount, i == 0 ? 1 : 0);
      expect(section.search(DexFilter.present, ''), [
        boundaries[i],
        boundaries[i + 1] - 1,
      ]);
      expect(section.search(DexFilter.unregistered, ''), hasLength(total - 2));
    }
    final regular = DexPage(g);
    expect(regular.counts[1], 2);
    expect(regular.held, 9);
    expect(regular.collected, 8);
    expect(regular.search(DexFilter.all, '#158'), [158]);
    expect(regular.search(DexFilter.unregistered, '리아코'), [158]);
    expect(regular.search(DexFilter.all, '피카츄'), isEmpty);
    final shiny = DexPage(g, shiny: true);
    expect(shiny.held, 1);
    expect(shiny.discovered, 2);
    expect(shiny.search(DexFilter.registered, ''), [1]);
    expect(shiny.search(DexFilter.absent, '치코리타'), isEmpty);
    expect(shiny.search(DexFilter.absent, '152'), [152]);
  });

  test('All 493 have game-specific sources, including non-wild species', () {
    final all = List.generate(speciesCount, (i) => sourcesFor(i + 1));
    expect(all, everyElement(isNotEmpty));
    final sources = all.expand((row) => row);
    expect(sources.where((s) => s.kind == SourceKind.wild), hasLength(360));
    expect(sources.where((s) => s.kind == SourceKind.research), hasLength(22));
    expect(sources.where((s) => s.kind == SourceKind.special), hasLength(35));
    for (final (i, list) in all.indexed) {
      final id = i + 1;
      for (final s in list) {
        switch (s.kind) {
          case SourceKind.wild:
            expect(s.habitat!.species, contains(id));
          case SourceKind.legendary:
            expect(s.habitat!.legends, contains(id));
          case SourceKind.research:
            final g = fresh()..region = s.region!;
            g.badges[g.region] = s.badges - 1;
            expect(g.researchPool, isNot(contains(id)));
            g.badges[g.region]++;
            expect(g.researchPool, contains(id));
          case SourceKind.special:
            expect(s.region, regionOf(id));
            expect(s.badges, 8);
            expect(rankOf(id), isPositive);
          case SourceKind.evolution:
            expect(evolutions[s.from], contains(s.route));
            expect(s.route!.target, id);
          case SourceKind.shedinja:
            expect(id, 292);
            expect(s.from, 290);
        }
      }
    }
    expect(sourcesFor(1).single.badges, 2);
    expect(sourcesFor(137).single.badges, 4);
    expect(sourcesFor(144).map((e) => e.kind), [
      SourceKind.legendary,
      SourceKind.special,
    ]);
  });

  test('Unregistered differs from unheld after evolving and releasing the last shiny', () {
    final g = fresh();
    final p = add(g, 4, shiny: true, level: 36);
    final serial = p.serial;
    expect(g.evolve(p), isTrue);
    expect(g.evolve(p), isTrue);
    expect(p.serial, serial);
    expect(g.release(p), isTrue);
    final copy = Game.read(g.encode());
    for (final shiny in [false, true]) {
      final dex = DexPage(copy, shiny: shiny);
      for (final id in [4, 5, 6]) {
        expect(dex.seen, contains(id));
        expect(dex.registered, contains(id));
        expect(dex.counts[id], 0);
        expect(dex.search(DexFilter.absent, number(id)), [id]);
        expect(dex.search(DexFilter.unregistered, number(id)), isEmpty);
      }
    }
    expect(add(copy, 4).serial, greaterThan(serial));
  });

  test(
    'Numberless saves preserve slot identity, duplicates and the active battle',
    () {
      final g = fresh();
      add(g, 1);
      add(g, 1, box: true);
      g.enterGym(gyms.first, [1, 0]);
      final data = jsonDecode(g.encode()) as Map;
      data.remove('nextSerial');
      for (final member in [...data['party'], ...data['box']]) {
        member.remove('serial');
      }
      final restored = Game.read(jsonEncode(data));
      expect(restored.companions.map((m) => m.serial), [1, 2, 3]);
      expect(restored.match!.slots, [1, 0]);
      expect(restored.active, 1);
      expect(restored.peers(restored.party.first).map((m) => m.serial), [2, 3]);
      expect(restored.release(restored.party.last), isFalse);
      expect(restored.release(restored.box.first), isFalse);
      restored.run();
      restored.swap(1, 0);
      expect(restored.deposit(restored.party.last), isTrue);
      final copy = Game.read(restored.encode());
      expect(copy.box.map((m) => m.serial), [2, 3]);
      expect(copy.withdraw(copy.box.last), isTrue);
      expect(copy.party.last.serial, 3);
      expect(copy.release(copy.box.single), isTrue);
      expect(copy.party.map((m) => m.serial), [1, 3]);
      final invalid = jsonDecode(copy.encode());
      invalid['party'][1]['serial'] = 1;
      expect(() => Game.read(jsonEncode(invalid)), throwsFormatException);
    },
  );

  test('Party limits, partner protection, foreign objects and combat guard all mutations', () {
    final g = fresh();
    final p = g.party.first;
    for (int id = 2; id <= 6; id++) {
      add(g, id);
    }
    final stored = add(g, 7, box: true);
    final stranger = Member.roll(1, Random(1));
    final before = g.encode();
    expect(g.deposit(p), isFalse);
    expect(g.release(p), isFalse);
    expect(g.release(stranger), isFalse);
    expect(g.withdraw(stored), isFalse);
    expect(g.encode(), before);
    g.encounter();
    final battle = g.encode();
    expect(g.deposit(g.party.last), isFalse);
    expect(g.release(g.party.last), isFalse);
    expect(g.release(stored), isFalse);
    expect(g.withdraw(stored), isFalse);
    g.swap(0, 0);
    expect(g.encode(), battle);
    g.run();
    g.partner(1);
    expect(g.release(p), isTrue);
    expect(g.withdraw(stored), isTrue);
    expect(g.party, hasLength(6));
  });

  test('Failed release rolls back the exact slot and held item, successful release returns it once', () {
    final g = fresh()..points = 750;
    final p = add(g, 151, shiny: true);
    g.badges[0] = 8;
    g.completed.add(p.id);
    final item = HeldItem.leftovers;
    g.purchase(shopCatalog[Shelf.gear]![item.index], 1);
    g.equip(p, item);
    g.deposit(p);
    add(g, 151, box: true);
    final before = g.encode();
    expect(
      () => g.release(p, persist: () => throw StateError('save')),
      throwsStateError,
    );
    expect(g.encode(), before);
    expect(g.box.first, same(p));
    expect(p.held, item);
    expect(g.release(p), isTrue);
    expect(g.release(p), isFalse);
    final copy = Game.read(g.encode());
    expect(copy.inBag(item), 1);
    expect(copy.completed, contains(151));
    expect(copy.canChallenge(151), isFalse);
    expect(copy.caughtShiny, contains(151));
    expect(copy.box.single.shiny, isFalse);
  });

  Future<void> showApp(WidgetTester t, Game g, Library lib) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(430, 670);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(lib.db.dispose);
    await t.pumpWidget(PocketTime(lib, g));
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, String text) async {
    await t.tap(find.text(text).first);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull, reason: text);
  }

  testWidgets(
    'Generation and filters retain search, hints do not register or start encounters',
    (t) async {
      final lib = Library(sqlite3.openInMemory());
      final g = fresh();
      g.badges[0] = 1;
      await showApp(t, g, lib);
      await tap(t, '도감');
      await tap(t, '2세대');
      expect(find.text('0 / 100'), findsOneWidget);
      await tap(t, '미등록');
      await t.enterText(find.byType(TextField), '025');
      await t.pumpAndSettle();
      expect(find.text('#025'), findsNothing);
      await tap(t, '1세대');
      await tap(t, '#025');
      expect(find.text('관동 · 상록숲'), findsOneWidget);
      expect(find.textContaining('피카츄'), findsNothing);
      await tap(t, '이동');
      expect(g.habitat.name, '상록숲');
      expect(g.enemy, isNull);
      expect(g.free, isTrue);
      expect(g.seen, {1});
      await tap(t, '돌아가기');
      expect(find.text('#025'), findsOneWidget);
      await tap(t, '미보유');
      await tap(t, '☆ 이로치');
      expect(find.text('0 / 151'), findsOneWidget);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Follow hidden evolution routes and return to the correct species',
    (t) async {
      final lib = Library(sqlite3.openInMemory());
      final g = fresh();
      await showApp(t, g, lib);
      await tap(t, '도감');
      await tap(t, '#003');
      expect(find.text('#002 진화'), findsOneWidget);
      expect(find.textContaining('이상해꽃'), findsNothing);
      await tap(t, '이전 단계');
      expect(find.text('이상해씨 진화'), findsOneWidget);
      await tap(t, '이전 단계');
      expect(find.text('관동 연구소'), findsOneWidget);
      await tap(t, '돌아가기');
      expect(find.text('#002  미발견'), findsOneWidget);
      await tap(t, '돌아가기');
      expect(find.text('#003  미발견'), findsOneWidget);
      await tap(t, '돌아가기');
      expect(find.text('전국도감'), findsOneWidget);
      expect(g.seen, {1});
      await t.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'A filtered box edits the selected member even when its grid index changes',
    (t) async {
      final lib = Library(sqlite3.openInMemory());
      final g = fresh();
      final one = add(g, 7, box: true);
      final two = add(g, 25, box: true);
      final partner = g.party.first;
      await showApp(t, g, lib);
      await tap(t, '파티');
      await tap(t, '보관함  ›');
      await t.enterText(find.byType(TextField), '개체 003');
      await t.pumpAndSettle();
      expect(find.text('꼬부기'), findsNothing);
      await tap(t, '피카츄');
      await tap(t, '교체 · 이상해씨');
      expect(g.party.single, same(two));
      expect(g.box, [one, partner]);
      expect(Game.read(lib.saved!).party.single.serial, two.serial);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Compare, cycle, cancel and release a specific stored individual safely',
    (t) async {
      final lib = Library(sqlite3.openInMemory());
      final g = fresh();
      final second = add(g, 1, shiny: true, box: true);
      final third = add(g, 1, box: true);
      await showApp(t, g, lib);
      await tap(t, '파티');
      await tap(t, '이상해씨');
      await tap(t, '개체 비교');
      expect(find.textContaining('개체 002'), findsOneWidget);
      await tap(t, '다음 ▶');
      expect(find.textContaining('개체 003'), findsOneWidget);
      await tap(t, '돌아가기');
      await tap(t, '파티로');
      await tap(t, '보관함  ›');
      await tap(t, '개체 002');
      await tap(t, '방생');
      expect(find.textContaining('마지막 이로치'), findsOneWidget);
      await tap(t, '취소');
      expect(g.box, [second, third]);
      await tap(t, '방생');
      await tap(t, '방생 확정');
      expect(g.box, [third]);
      final saved = Game.read(lib.saved!);
      expect(saved.box.single.serial, third.serial);
      expect(saved.caughtShiny, {1});
      await tap(t, '개체 003');
      await tap(t, '파티에 추가');
      expect(g.party.last, same(third));
      expect(g.box, isEmpty);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
}
