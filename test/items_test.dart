import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pocket_time/game.dart';
import 'package:pocket_time/main.dart';
import 'package:pocket_time/storage.dart';
import 'package:sqlite3/sqlite3.dart' show sqlite3;

import 'battle_fixture.dart';

ShopItem machine(int id) =>
    shopCatalog[Shelf.machines]!.singleWhere((item) => item.id == id);
ShopItem gear(HeldItem item) => shopCatalog[Shelf.gear]![item.index];

class Checks implements Random {
  Checks(this.values);
  final List<int> values;
  int count = 0;
  @override
  int nextInt(int max) {
    expect(max, 65536);
    return values[count++];
  }

  @override
  bool nextBool() => throw UnsupportedError('bool');
  @override
  double nextDouble() => throw UnsupportedError('double');
}

void main() {
  test(
    'The nine capture examples in PLAN use the same four checks as a throw',
    () {
      for (final (hp, status, percent, thresholds) in [
        (100, Status.healthy, ['6.2%', '9.3%', '12.3%'], [32767, 36157, 38835]),
        (
          25,
          Status.healthy,
          ['16.8%', '23.4%', '33.7%'],
          [41942, 45589, 49931],
        ),
        (25, Status.sleep, ['33.7%', '50.3%', '62.4%'], [49931, 55187, 58253]),
      ]) {
        for (int i = 0; i < 3; i++) {
          final odds = CaptureOdds(
            rate: 45,
            hp: hp,
            maxHp: 100,
            status: status,
            ball: i,
          );
          final limit = thresholds[i];
          expect(odds.threshold, limit);
          expect(odds.percent, percent[i]);
          expect(odds.succeeds(Checks(List.filled(4, limit - 1))), isTrue);
          expect(odds.checksPassed(Checks(List.filled(4, limit - 1))), 4);
          for (int n = 0; n < 4; n++) {
            expect(odds.checksPassed(Checks([...List.filled(n, 0), limit])), n);
            final r = Checks([...List.filled(n, 0), limit]);
            expect(odds.succeeds(r), isFalse);
            expect(r.count, n + 1);
          }
        }
      }
    },
  );

  test(
    'All 493 species, every persistent status and both capture extremes',
    () {
      expect(captureRates.length, 494);
      expect(captureRates.skip(1), everyElement(inInclusiveRange(1, 255)));
      expect(
        [
          for (final i in [382, 383, 384, 483, 484]) captureRates[i],
        ],
        [5, 5, 3, 30, 30],
      );
      final g = Game(0)..party.add(battler(1, [33]));
      for (int i = 1; i <= speciesCount; i++) {
        final foe = battler(i, [10]);
        g.enemy = foe;
        final full = g.chance(0);
        foe.damage = foe.maxHp - 1;
        expect(g.chance(0), greaterThanOrEqualTo(full));
        expect(g.chance(1), greaterThanOrEqualTo(g.chance(0)));
        expect(g.chance(2), greaterThanOrEqualTo(g.chance(1)));
        expect(g.chance(2), inInclusiveRange(0.0, 1.0));
      }
      final m = battler(158, [10]);
      g.enemy = m;
      expect(g.capture(0).percent, '6.2%');
      for (final status in [
        Status.paralysis,
        Status.burn,
        Status.poison,
        Status.toxic,
      ]) {
        m.status = status;
        expect(g.capture(0).percent, '9.3%');
      }
      for (final status in [Status.freeze, Status.sleep]) {
        m.status = status;
        expect(g.capture(0).percent, '12.3%');
      }
      final near = CaptureOdds(
        rate: 255,
        hp: 1,
        maxHp: 100,
        status: Status.healthy,
        ball: 0,
      );
      expect(near.percent, '99.99%');
      expect(near.succeeds(Checks([65535])), isFalse);
      final sure = CaptureOdds(
        rate: 255,
        hp: 1,
        maxHp: 100,
        status: Status.healthy,
        ball: 2,
      );
      expect(sure.percent, '100%');
      expect(sure.succeeds(Checks([])), isTrue);
    },
  );

  test('Throwing after a shop visit or reload preserves the roll, ticket and opponent', () {
    final g = Game(5, random: Random(4))
      ..start(1, 2)
      ..tickets = 2
      ..free = false
      ..points = 200
      ..encounter();
    final original = g.enemy!;
    final seed = g.field.seed;
    final before = g.encode();
    for (final i in [-1, 2, 3]) {
      g.toss(i);
    }
    expect(g.encode(), before);
    expect(g.buy(2, quantity: 2), isTrue);
    expect(g.turn, 1);
    expect(g.enemy, same(original));
    expect(g.field.seed, seed);
    final copy = Game.read(g.encode());
    copy.toss(2);
    g.toss(2);
    expect(copy.encode(), g.encode());
    expect(g.balls[2], 1);
    expect(g.tickets, 1);
    expect(Game.read(g.encode()).encode(), g.encode());
  });

  test('An ended battle cannot cost a ball or advance the turn', () {
    final m = battler(25, [84]);
    final target = battler(10, [33]);
    final g = Game(0)
      ..party.add(m)
      ..enemy = target;
    for (final fainted in [target, m]) {
      fainted.damage = fainted.maxHp;
      final before = g.encode();
      g.toss(0);
      expect(g.encode(), before);
      fainted.damage = 0;
    }
  });

  test('Guaranteed capture keeps status and spends just one ball', () {
    final target = battler(10, [33])
      ..status = Status.sleep
      ..sleepTurns = 2;
    target.damage = target.maxHp - 1;
    final g = Game(0)
      ..party.add(battler(25, [84]))
      ..enemy = target;
    expect(g.chance(0), 1);
    g.toss(0);
    g.toss(0);
    expect(g.balls[0], 4);
    expect(g.enemy, isNull);
    expect(g.caught, {10});
    final caught = Game.read(g.encode()).party.last;
    expect(caught.hp, 1);
    expect(caught.status, Status.sleep);
    expect(caught.sleepTurns, 2);
  });

  test(
    'All four shelves reject invalid orders and save quantities atomically',
    () {
      final g = Game(0);
      expect(shopCatalog.values.map((list) => list.length), [3, 24, 3, 3]);
      for (final item in shopCatalog.values.expand((list) => list)) {
        g.points = item.price * 3;
        final count = item.count(g);
        final before = g.encode();
        for (final n in [-1, 0, 4, 0x7fffffffffffffff]) {
          expect(g.purchase(item, n), isFalse);
          expect(g.encode(), before);
        }
        expect(g.purchase(item, 3), isTrue);
        expect(g.points, 0);
        expect(item.count(Game.read(g.encode())), count + 3);
      }
      g.points = 1000;
      expect(g.buy(-1), isFalse);
      expect(g.buy(3), isFalse);
      expect(g.buyEvolutionItem(999), isFalse);
      expect(g.buyEvolutionItem(-1, quantity: 2), isTrue);
      expect(g.points, 250);
    },
  );

  test(
    'Machine compatibility comes from Platinum, an empty slot costs one copy',
    () {
      expect(machineUsers[206]!.length, 32);
      expect(machineUsers[86]!.length, 133);
      expect(machineUsers[182]!.length, 475);
      final m = Member(158, false, 0, List.filled(6, 10));
      final g = Game(0)
        ..party.add(m)
        ..points = 1000;
      for (final id in [206, 86, 182]) {
        g.purchase(machine(id), 1);
      }
      expect(g.teach(m, 206), isFalse);
      expect(g.teach(m, 86), isFalse);
      expect(g.teach(m, 182, replace: 0), isFalse);
      expect(g.teach(m, 182), isTrue);
      expect(m.moves[2].id, 182);
      expect(m.moves.pp(182), moveDex[182]!.maxPp);
      expect(g.machineCount(182), 0);
      expect(g.machineCount(206), 1);
      g.purchase(machine(182), 1);
      expect(g.teach(m, 182), isFalse);
      expect(g.machineCount(182), 1);
      m.earn(16 * Member.levelCost);
      expect(g.evolve(m), isFalse);
      m.earn(Member.levelCost);
      expect(g.evolve(m), isTrue);
      expect(m.moves.knows(182), isTrue);
      expect(Game.read(g.encode()).party.first.moves.fromMachine(182), isTrue);
    },
  );

  test('Teaching over a full set, swapping back and leveling preserve PP', () {
    final m = battler(25, [10, 45, 84, 98]);
    final g = Game(0)
      ..party.add(m)
      ..points = 500
      ..purchase(machine(182), 2);
    g.enemy = battler(143, [110]);
    expect(g.teach(m, 182, replace: 0), isFalse);
    g.attack(0);
    g.run();
    final left = m.moves.pp(10);
    expect(left, moveDex[10]!.maxPp - 1);
    for (final slot in [null, -1, 4]) {
      expect(g.teach(m, 182, replace: slot), isFalse);
    }
    expect(g.teach(m, 182, replace: 0), isTrue);
    expect(m.moves[0].id, 182);
    expect(m.moves.pp(10), left);
    expect(g.replaceMove(m, 0, 10), isTrue);
    expect(g.teach(m, 182, replace: 1), isFalse);
    expect(g.machineCount(182), 1);
    final copy = Game.read(g.encode());
    expect(copy.party.first.moves.pp(10), left);
    expect(copy.replaceMove(copy.party.first, 0, 182), isTrue);
  });

  test('Equipment conserves copies across replacement, storage, evolution and battle', () {
    final a = battler(1, [10]), b = battler(7, [55]);
    final g = Game(0)
      ..party.addAll([a, b])
      ..box.add(battler(4, [10]))
      ..points = 1500;
    for (final item in [HeldItem.muscleBand, HeldItem.wiseGlasses]) {
      g.purchase(gear(item), 1);
    }
    expect(g.equip(g.box.first, HeldItem.muscleBand), isFalse);
    expect(g.equip(a, HeldItem.muscleBand), isTrue);
    expect(g.equip(b, HeldItem.muscleBand), isFalse);
    expect(g.equip(a, HeldItem.wiseGlasses), isTrue);
    expect(g.inBag(HeldItem.muscleBand), 1);
    expect(g.equip(b, HeldItem.muscleBand), isTrue);
    expect(g.evolve(a), isTrue);
    expect(a.held, HeldItem.wiseGlasses);
    g.swap(1, 0);
    final copy = Game.read(g.encode());
    expect(copy.box.first.held, HeldItem.muscleBand);
    copy.encounter(trainer: true);
    final before = copy.encode();
    expect(copy.equip(copy.party.first, null), isFalse);
    expect(copy.encode(), before);
    copy.run();
    expect(copy.equip(copy.party.first, null), isTrue);
    expect(copy.inBag(HeldItem.wiseGlasses), 1);
    expect(copy.party.first.held, isNull);
  });

  test('Held damage modifiers apply only to matching attacks, including gym battles', () {
    int hit(int id, HeldItem? held) {
      final m = battler(6, [id], level: 60);
      final g = Game(0)
        ..party.add(m)
        ..points = 1000;
      if (held != null) {
        g.purchase(gear(held), 1);
        g.equip(m, held);
      }
      final foe = battler(143, [110], level: 60);
      g.enemy = foe;
      g.gym = true;
      g.attack(0);
      return foe.damage;
    }

    for (final (id, match, other) in [
      (10, HeldItem.muscleBand, HeldItem.wiseGlasses),
      (53, HeldItem.wiseGlasses, HeldItem.muscleBand),
    ]) {
      expect(hit(id, match), greaterThan(hit(id, null)));
      expect(hit(id, other), hit(id, null));
    }
    expect(hit(82, HeldItem.wiseGlasses), 40);
    expect(hit(69, HeldItem.muscleBand), 60);
  });

  test('Leftovers heal at end of turn only, respecting Heal Block, Klutz and the HP cap', () {
    for (final (species, slot, block) in [
      (7, 0, false),
      (7, 0, true),
      (427, 1, false),
    ]) {
      final m = battler(species, [150], slot: slot)..damage = 20;
      final g = Game(0)
        ..party.add(m)
        ..points = 750
        ..purchase(gear(HeldItem.leftovers), 1)
        ..equip(m, HeldItem.leftovers);
      if (species == 427) expect(m.ability, Ability.klutz);
      g.enemy = battler(143, [110]);
      if (block) g.field.player.active[Effect.healBlock] = 2;
      g.startExploration();
      g.tick(10);
      expect(m.damage, 20);
      final next = Game.read(g.encode())..attack(0);
      final enabled = species == 7 && !block;
      expect(next.party.first.damage, enabled ? 20 - m.maxHp ~/ 16 : 20);
      if (enabled) {
        next.party.first.damage = 1;
        next.attack(0);
        expect(next.party.first.damage, 0);
      }
    }
  });

  test(
    'An in-progress version 5 save migrates with empty bags and all turn state',
    () {
      final g = Game(0)
        ..party.add(battler(25, [91]))
        ..enemy = battler(143, [10])
        ..points = 500
        ..attack(0);
      final old = jsonDecode(g.encode())
        ..['version'] = 5
        ..remove('machines')
        ..remove('bag');
      old['party'].first.remove('held');
      old['enemy'].remove('held');
      final next = Game.read(jsonEncode(old));
      expect(next.encode(), g.encode());
      expect(next.party.first.held, isNull);
      expect(next.machineCount(86), 0);
      expect(next.inBag(HeldItem.leftovers), 0);
      next.continueTurn();
      g.continueTurn();
      expect(next.encode(), g.encode());
    },
  );

  Future<void> mount(WidgetTester tester, Game g) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(430, 670);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final lib = Library(sqlite3.openInMemory());
    addTearDown(lib.db.dispose);
    await tester.pumpWidget(PocketTime(lib, g));
    await tester.pumpAndSettle();
  }

  Future<void> tap(
    WidgetTester tester,
    String label, {
    bool last = false,
  }) async {
    final f = find.text(label);
    await tester.tap(last ? f.last : f.first);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: label);
  }

  testWidgets(
    'Shop preview, cancellation, maximum quantity and evolution stock at 430x670',
    (tester) async {
      final g = Game(nowSeconds())
        ..party.add(battler(25, [84]))
        ..points = 775;
      await mount(tester, g);
      Future<void> press(String s) => tap(tester, s);
      await press('상점');
      await press('25 pt');
      await press('+10');
      await press('-1');
      expect(find.text('10개'), findsOneWidget);
      await press('최대');
      expect(find.text('31개'), findsOneWidget);
      await press('취소');
      expect(g.points, 775);
      expect(g.balls.first, 5);
      await press('진화 도구');
      await press('250 pt');
      expect(find.text('피카츄 → 라이츄'), findsOneWidget);
      await press('+1');
      expect(find.text('500 pt'), findsOneWidget);
      await press('구매 확정');
      expect(g.stock(83), 2);
      expect(g.points, 275);
      await press('진화');
      await press('피카츄');
      expect(find.text('라이츄'), findsOneWidget);
      await press('취소');
      expect(g.stock(83), 2);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('Teaching and equipping only consume stock at confirmation', (
    tester,
  ) async {
    final m = battler(25, [10, 84, 98, 45]);
    final g = Game(nowSeconds())
      ..party.add(m)
      ..points = 1000;
    await mount(tester, g);
    Future<void> press(String s) => tap(tester, s);
    await press('상점');
    await press('기술머신');
    await tap(tester, '250 pt', last: true);
    await press('구매 확정');
    await press('학습');
    await press('피카츄');
    await press('할퀴기');
    await press('취소');
    expect(g.machineCount(182), 1);
    expect(m.moves[0].id, 10);
    await press('피카츄');
    await press('할퀴기');
    await press('학습 확정');
    expect(g.machineCount(182), 0);
    expect(m.moves[0].id, 182);
    await press('지닌 도구');
    await press('750 pt');
    await press('구매 확정');
    await press('장착');
    await press('피카츄');
    expect(m.held, HeldItem.leftovers);
    await press('파티');
    await press('피카츄');
    await press('지닌 도구');
    await press('해제');
    expect(m.held, isNull);
    expect(g.inBag(HeldItem.leftovers), 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'Selecting a ball and restocking cost no turn. Throwing commits exactly once',
    (tester) async {
      final g = Game(nowSeconds())
        ..party.add(battler(158, [10]))
        ..points = 100;
      final foe = battler(10, [33])..status = Status.paralysis;
      foe.damage = foe.maxHp - 1;
      g.enemy = foe;
      await mount(tester, g);
      Future<void> press(String s) => tap(tester, s);
      await press('볼 던지기');
      await press('몬스터볼');
      expect(g.turn, 1);
      expect(g.balls.first, 5);
      await press('상점');
      await press('100 pt');
      await press('구매 확정');
      await press('배틀 이어가기');
      await press('하이퍼볼');
      expect(g.turn, 1);
      expect(g.enemy, same(foe));
      expect(g.balls.last, 1);
      expect(find.text('포획 100%'), findsWidgets);
      await press('던지기');
      expect(g.balls.last, 0);
      expect(g.party.last, same(foe));
      expect(g.enemy, isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
