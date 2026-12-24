part of 'game.dart';

enum MoveKind {
  physical('물리'),
  special('특수'),
  status('변화');

  const MoveKind(this.label);
  final String label;
}

final moveDex = Map<int, Move>.unmodifiable({
  for (final move in _moveList) move.id: move,
});
final struggle = moveDex[165]!;

double typeEffectiveness(String type, int target) {
  final row = typeChart[type]!;
  return catalog[target].types
      .split(' · ')
      .fold<double>(1, (factor, defense) => factor * (row[defense] ?? 1));
}

enum Support { recover, protect, soften, splash }

class Move {
  const Move(this.id, this.name, this.type, this.kind, this.power, this.maxPp);
  final int id, power, maxPp;
  final String name, type;
  final MoveKind kind;
  bool get damaging => kind != MoveKind.status;

  // One-turn support until the full status/field system in phase 5.
  Support? get support => damaging
      ? null
      : switch (id) {
          105 ||
          135 ||
          156 ||
          208 ||
          234 ||
          235 ||
          236 ||
          256 ||
          303 ||
          355 ||
          456 => Support.recover,
          182 || 197 => Support.protect,
          150 => Support.splash,
          _ => Support.soften,
        };

  // Hidden Power reads the low two IV bits in HP/Atk/Def/Spe/SpA/SpD order.
  int _ivBits(Member user, int bit) {
    var sum = 0;
    for (final (index, stat) in const [0, 1, 2, 5, 3, 4].indexed) {
      sum |= ((user.iv[stat] >> bit) & 1) << index;
    }
    return sum;
  }

  String typeFor(Member user) {
    if (id == 165) return '무속성';
    if (id != 237) return type;
    const elements = [
      '격투',
      '비행',
      '독',
      '땅',
      '바위',
      '벌레',
      '고스트',
      '강철',
      '불꽃',
      '물',
      '풀',
      '전기',
      '에스퍼',
      '얼음',
      '드래곤',
      '악',
    ];
    return elements[_ivBits(user, 0) * 15 ~/ 63];
  }

  int? fixedDamage(Member user, Member target) => switch (id) {
    49 => 20,
    82 => 40,
    69 || 101 => user.level,
    162 => max(1, target.hp ~/ 2),
    283 => max(0, target.hp - user.hp),
    _ => null,
  };

  bool sameType(Member user) =>
      damaging && catalog[user.id].types.split(' · ').contains(typeFor(user));

  double effectiveness(Member user, Member target) {
    if (!damaging || id == 165) return 1;
    final multiplier = typeEffectiveness(typeFor(user), target.id);
    if (multiplier == 0) return 0;
    return fixedDamage(user, target) != null ? 1 : multiplier;
  }

  int powerFor(Member user, [Member? target]) => switch (id) {
    237 => 30 + _ivBits(user, 1) * 40 ~/ 63,
    216 => max(1, user.friendship * 2 ~/ 5),
    218 => max(1, (255 - user.friendship) * 2 ~/ 5),
    175 || 179 => switch (48 * user.hp ~/ user.maxHp) {
      <= 1 => 200,
      <= 4 => 150,
      <= 9 => 100,
      <= 16 => 80,
      <= 32 => 40,
      _ => 20,
    },
    284 || 323 => max(1, power * user.hp ~/ user.maxHp),
    360 when target != null => min(
      150,
      1 + 25 * target.stat(Stat.speed) ~/ user.stat(Stat.speed),
    ),
    378 || 462 when target != null => 1 + 120 * target.hp ~/ target.maxHp,
    _ => damaging && power == 0 ? 60 : power,
  };

  String detail(Member user, [Member? target]) => switch (support) {
    Support.recover => '최대 HP의 절반 회복',
    Support.protect => '이번 턴 반격 차단',
    Support.soften => '이번 턴 반격 피해 절반',
    Support.splash => '효과 없음',
    null => switch (id) {
      49 => '고정 피해 20',
      82 => '고정 피해 40',
      69 || 101 => '고정 피해 ${user.level}',
      162 => '상대 HP의 절반 피해',
      283 => '상대 HP를 내 HP까지 낮춤',
      206 => '위력 $power · HP 1 남김',
      360 || 378 || 462 when target == null => '상대에 따라 위력 변화',
      _ => '위력 ${powerFor(user, target)}',
    },
  };
}

/// The PP pool belongs to the learned move, including while it is unequipped.
class MoveSet {
  final _slots = <int>[];
  final _pp = <int, int>{};
  bool hasNew = false;

  MoveSet.atLevel(int species, int level) {
    _unlock(species, level);
    // Wild members start with recent lessons. Keep at least one attack if possible.
    final recent = _pp.keys.toList().reversed;
    _slots.addAll(recent.take(4).toList().reversed);
    if (!equipped.any((move) => move.damaging)) {
      final attack = recent.where((id) => moveDex[id]!.damaging).firstOrNull;
      if (attack != null) _slots[0] = attack;
    }
  }

  void _unlock(int species, int level) {
    for (final (at, id) in learnsets[species]) {
      if (at > level) break;
      _pp.putIfAbsent(id, () => moveDex[id]!.maxPp);
    }
  }

  void _levelUp(int species, int level) {
    final count = _pp.length;
    _unlock(species, level);
    if (count == _pp.length) return;
    hasNew = true;
    _slots.addAll(_pp.keys.skip(count).take(4 - _slots.length));
  }

  Iterable<Move> get equipped => _slots.map((id) => moveDex[id]!);
  Iterable<Move> get reserve =>
      _pp.keys.where((id) => !knows(id)).map((id) => moveDex[id]!);
  int get length => _slots.length;
  Move operator [](int i) => moveDex[_slots[i]]!;
  bool knows(int move) => _slots.contains(move);
  bool unlocked(int move) => _pp.containsKey(move);
  int pp(int move) => _pp[move] ?? 0;
  bool get depleted => _pp.entries.any((e) => e.value < moveDex[e.key]!.maxPp);
  int get remaining => _pp.values.fold(0, (a, b) => a + b);
  int get capacity => _pp.keys.fold(0, (n, id) => n + moveDex[id]!.maxPp);
  bool get needsStruggle =>
      !equipped.any((move) => move.damaging && pp(move.id) > 0);

  bool _replace(int index, int move) {
    if (index < 0 || index >= length || knows(move) || !unlocked(move)) {
      return false;
    }
    _slots[index] = move;
    return true;
  }

  bool _spend(int move) {
    if (!knows(move) || pp(move) <= 0) return false;
    _pp[move] = pp(move) - 1;
    return true;
  }

  void _heal() => _pp.updateAll((id, _) => moveDex[id]!.maxPp);

  Map<String, dynamic> toJson() => {
    'slots': _slots,
    'pp': _pp.map((id, p) => MapEntry('$id', p)),
    'new': hasNew,
  };

  MoveSet.read(Map<String, dynamic> data) {
    _slots.addAll(List<int>.from(data['slots']));
    for (final e in (data['pp'] as Map).entries) {
      final id = int.parse(e.key);
      final move = moveDex[id];
      if (move == null ||
          move == struggle ||
          e.value is! int ||
          e.value < 0 ||
          e.value > move.maxPp) {
        throw const FormatException('잘못된 기술 PP');
      }
      _pp[id] = e.value;
    }
    if (_slots.isEmpty ||
        _slots.length != min(4, _pp.length) ||
        _slots.toSet().length != length ||
        !_slots.every(unlocked)) {
      throw const FormatException('잘못된 기술 구성');
    }
    hasNew = data['new'] == true;
  }

  factory MoveSet.migrate(int species, int level, List<int> old) {
    final result = MoveSet.atLevel(species, level);
    const limits = [35, 25, 15, 5];
    for (final (i, move) in result.equipped.indexed) {
      final limit = limits[i];
      final scaled = move.maxPp * old[i].clamp(0, limit);
      result._pp[move.id] = (scaled + limit - 1) ~/ limit;
    }
    return result;
  }
}
