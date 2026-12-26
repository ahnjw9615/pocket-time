part of 'game.dart';

/// Integer rounding at each step matters. The displayed odds and each throw
/// use the same threshold, including the guaranteed-capture case.
class CaptureOdds {
  const CaptureOdds._(this.threshold);
  final int threshold;

  static const ballTenths = [10, 15, 20];
  static int statusTenths(Status status) => switch (status) {
    Status.sleep || Status.freeze => 20,
    Status.healthy => 10,
    _ => 15,
  };

  factory CaptureOdds({
    required int rate,
    required int hp,
    required int maxHp,
    required Status status,
    required int ball,
  }) {
    if (maxHp <= 0 || hp <= 0 || hp > maxHp || rate < 1 || rate > 255) {
      throw ArgumentError('잘못된 포획 대상');
    }
    final adjusted = rate * ballTenths[ball] ~/ 10;
    final value = (3 * maxHp - 2 * hp) * adjusted ~/ (3 * maxHp);
    final x = max(1, value * statusTenths(status) ~/ 10);
    if (x >= 255) return const CaptureOdds._(65536);
    final root = sqrt(sqrt(16711680 ~/ x).floor()).floor();
    return CaptureOdds._(1048560 ~/ root);
  }

  double get probability => pow(threshold / 65536, 4).toDouble();
  String get percent {
    if (threshold == 65536) return '100%';
    final percent = probability * 100;
    // Do not promise a guaranteed catch at a threshold of 65535.
    return '${percent.toStringAsFixed(percent >= 99.95 ? 2 : 1)}%';
  }

  // Preserve how far this one throw got. A guaranteed capture consumes no RNG.
  int checksPassed(Random rng) {
    if (threshold == 65536) return 4;
    for (int i = 0; i < 4; i++) {
      if (rng.nextInt(65536) >= threshold) return i;
    }
    return 4;
  }

  bool succeeds(Random rng) => checksPassed(rng) == 4;
}

enum HeldItem {
  muscleBand('힘의머리띠', '물리 기술 위력 +10%', 500),
  wiseGlasses('박식안경', '특수 기술 위력 +10%', 500),
  leftovers('먹다남은음식', '매 턴 HP 1/16 회복', 750);

  const HeldItem(this._label, this._effect, this.price);
  final String _label, _effect;
  String get label => term(_label);
  String get effect => tr(_effect);
  final int price;
  bool boosts(MoveKind kind) =>
      this == muscleBand && kind == MoveKind.physical ||
      this == wiseGlasses && kind == MoveKind.special;
}

enum Shelf {
  balls('볼'),
  evolution('진화 도구'),
  machines('기술머신'),
  gear('지닌 도구');

  const Shelf(this._label);
  final String _label;
  String get label => tr(_label);
}

class ShopItem {
  const ShopItem._(
    this.shelf,
    this.id,
    this.name,
    this.price,
    this.description,
  );
  final Shelf shelf;
  final int id, price;
  final String name, description;
  HeldItem get gear => HeldItem.values[id];

  int count(Game g) => switch (shelf) {
    Shelf.balls => g.balls[id],
    Shelf.evolution => g.stock(id),
    Shelf.machines => g.machineCount(id),
    Shelf.gear => g.inBag(gear),
  };

  bool compatible(Member m) => switch (shelf) {
    Shelf.balls || Shelf.gear => true,
    Shelf.evolution => m.routes.any(
      (r) => r.item == id && (r.female == null || r.female == m.female),
    ),
    Shelf.machines => machineUsers[id]!.contains(m.id),
  };
}

// Build each language's shop once. Changing language must also refresh the
// compatibility lists, which include species and move names.
final _shops = <AppLanguage, Map<Shelf, List<ShopItem>>>{};
Map<Shelf, List<ShopItem>> get shopCatalog =>
    _shops.putIfAbsent(language, _buildShop);

Map<Shelf, List<ShopItem>> _buildShop() => {
  Shelf.balls: [
    for (final (i, name) in ballNames.indexed)
      ShopItem._(
        Shelf.balls,
        i,
        name,
        prices[i],
        tr('포획 수치 ×{0}', [CaptureOdds.ballTenths[i] / 10]),
      ),
  ],
  Shelf.evolution: [
    for (final e in evolutionItems.entries)
      ShopItem._(
        Shelf.evolution,
        e.key,
        term(e.value.name),
        e.value.price,
        [
          for (final species in evolutions.entries)
            if (species.value.any((r) => r.item == e.key))
              speciesName(species.key),
        ].join(' · '),
      ),
  ],
  Shelf.machines: [
    for (final e in {
      206: tr('상대 HP를 최소 1 남김'),
      86: tr('상대에게 마비 부여'),
      182: tr('이번 턴 공격 차단'),
    }.entries)
      ShopItem._(Shelf.machines, e.key, moveDex[e.key]!.name, 250, e.value),
  ],
  Shelf.gear: [
    for (final item in HeldItem.values)
      ShopItem._(Shelf.gear, item.index, item.label, item.price, item.effect),
  ],
};

extension Inventory on Game {
  int machineCount(int id) => _machines[id] ?? 0;
  int inBag(HeldItem item) => _bag[item] ?? 0;

  bool purchase(ShopItem item, int quantity) {
    // Check first, including before multiplying quantities supplied by the UI.
    if (quantity <= 0 || quantity > points ~/ item.price) return false;
    final amount = item.count(this) + quantity;
    switch (item.shelf) {
      case Shelf.balls:
        balls[item.id] = amount;
      case Shelf.evolution:
        evolutionStock[item.id] = amount;
      case Shelf.machines:
        _machines[item.id] = amount;
      case Shelf.gear:
        _bag[item.gear] = amount;
    }
    points -= item.price * quantity;
    return true;
  }

  bool buy(int index, {int quantity = 1}) =>
      index >= 0 &&
      index < ballNames.length &&
      purchase(shopCatalog[Shelf.balls]![index], quantity);

  bool buyEvolutionItem(int id, {int quantity = 1}) {
    final item = shopCatalog[Shelf.evolution]!
        .where((e) => e.id == id)
        .firstOrNull;
    return item != null && purchase(item, quantity);
  }

  bool canTeach(Member m, int id) =>
      enemy == null &&
      party.contains(m) &&
      machineCount(id) > 0 &&
      machineUsers[id]?.contains(m.id) == true &&
      !m.moves.unlocked(id);

  bool teach(Member m, int id, {int? replace}) {
    if (!canTeach(m, id) || !m.moves._learnMachine(id, replace)) return false;
    _machines[id] = machineCount(id) - 1;
    return true;
  }

  /// Returning a replaced item and removing its replacement is one transaction.
  bool equip(Member m, HeldItem? next) {
    if (enemy != null ||
        !party.contains(m) ||
        m.held == next ||
        next != null && inBag(next) == 0) {
      return false;
    }
    if (m.held case final old?) _bag[old] = inBag(old) + 1;
    if (next != null) _bag[next] = inBag(next) - 1;
    m._held = next;
    return true;
  }
}
