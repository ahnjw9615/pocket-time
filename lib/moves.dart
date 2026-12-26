part of 'game.dart';

enum MoveKind {
  physical('물리'),
  special('특수'),
  status('변화');

  const MoveKind(this._label);
  final String _label;
  String get label => tr(_label);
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

class Move {
  const Move(
    this.id,
    this._name,
    this.type,
    this.kind,
    this.power,
    this.maxPp, {
    this.accuracy = 0,
    this.priority = 0,
    this.ailment = 0,
    this.chance = 0,
    this.flinch = 0,
    this.critical = 0,
    this.drain = 0,
    this.healing = 0,
    this.hits = 0,
    this.statChance = 0,
    this.changes = const {},
    this.targetsSelf = false,
    this.boostsUser = false,
    this.contact = false,
    this.charge = false,
    this.recharge = false,
    this.punch = false,
    this.sound = false,
    this.thaws = false,
  });
  final int id, power, maxPp;
  final String _name, type;
  String get name => term(_name);
  final MoveKind kind;
  final int accuracy,
      priority,
      ailment,
      chance,
      flinch,
      critical,
      drain,
      healing,
      hits,
      statChance;
  final Map<Stage, int> changes;
  final bool targetsSelf,
      boostsUser,
      contact,
      charge,
      recharge,
      punch,
      sound,
      thaws;
  bool get damaging => kind != MoveKind.status;
  bool get knockout => const {12, 32, 90, 329}.contains(id);
  bool get retaliation => const {68, 117, 243, 368}.contains(id);
  bool get protective => const {182, 197, 203}.contains(id);
  bool get requiresItem => const {271, 278, 363, 373, 374, 415}.contains(id);
  Weather? get weather => const {
    201: Weather.sand,
    240: Weather.rain,
    241: Weather.sun,
    258: Weather.hail,
  }[id];
  Effect? get fieldEffect => const {
    54: Effect.mist,
    113: Effect.screen,
    115: Effect.reflect,
    191: Effect.spikes,
    219: Effect.safeguard,
    273: Effect.wish,
    300: Effect.mud,
    346: Effect.water,
    356: Effect.gravity,
    366: Effect.tailwind,
    381: Effect.lucky,
    390: Effect.toxicSpikes,
    433: Effect.room,
    446: Effect.rocks,
  }[id];
  String get summary {
    if (weather != null) return weather!.label;
    if (fieldEffect != null) return tr('필드');
    if (protective) return tr('방어');
    if (healing > 0 || id == 156) return tr('회복');
    if (requiresItem) return tr('도구 필요');
    if (ailment > 0 && ailment <= 5) {
      return id == 92 ? tr('맹독') : Status.values[ailment].label;
    }
    if (changes.isNotEmpty) {
      return '${changes.keys.first.label}${changes.values.first > 0 ? "↑" : "↓"}';
    }
    return switch (id) {
      150 => tr('효과 없음'),
      73 => tr('흡수'),
      116 => tr('급소↑'),
      215 || 287 || 312 => tr('치료'),
      114 => tr('초기화'),
      _ => ailment == 6 ? tr('혼란') : tr('변화'),
    };
  }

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
    67 || 447 => switch (battleSpecies[target?.id ?? user.id].weight) {
      < 100 => 20,
      < 250 => 40,
      < 500 => 60,
      < 1000 => 80,
      < 2000 => 100,
      _ => 120,
    },
    376 => switch (user.moves.pp(id)) {
      <= 1 => 200,
      2 => 80,
      3 => 60,
      4 => 50,
      _ => 40,
    },
    217 => 80,
    222 => 70,
    255 => 100,
    _ => damaging ? max(1, power) : power,
  };

  String detail(Member user, [Member? target]) {
    if (!damaging) {
      if (changes.isNotEmpty) {
        return changes.entries
            .map((e) => '${e.key.label} ${e.value > 0 ? "+" : ""}${e.value}')
            .join(' · ');
      }
      if (weather != null) return tr('{0} 5턴', [weather!.label]);
      if (fieldEffect != null) return fieldEffect!.label;
      if (healing > 0) return tr('최대 HP의 {0}% 회복', [healing]);
      return switch (id) {
        73 => tr('매 턴 상대 HP 흡수'),
        156 => tr('잠들고 HP 전부 회복'),
        182 || 197 => tr('이번 턴 공격 차단'),
        203 => tr('이번 턴 HP 1로 버팀'),
        281 => tr('다음 턴이 끝나면 잠듦'),
        _ => summary,
      };
    }
    if (knockout) return tr('일격기');
    if (retaliation) return tr('받은 피해에 비례');
    if (requiresItem) return tr('도구 필요');
    return switch (id) {
      49 => tr('고정 피해 20'),
      82 => tr('고정 피해 40'),
      69 || 101 => tr('고정 피해 {0}', [user.level]),
      149 => tr('레벨에 비례한 무작위 피해'),
      162 => tr('상대 HP의 절반 피해'),
      283 => tr('상대 HP를 내 HP까지 낮춤'),
      206 => tr('위력 {0} · HP 1 남김', [power]),
      217 || 222 || 255 || 376 || 386 => tr('조건에 따라 위력 변화'),
      67 || 360 || 378 || 447 || 462 when target == null => tr('상대에 따라 위력 변화'),
      _ => tr('위력 {0}', [powerFor(user, target)]),
    };
  }
}

/// The PP pool belongs to the learned move, including while it is unequipped.
class MoveSet {
  final _slots = <int>[];
  final _pp = <int, int>{};
  final _taught = <int>{};
  bool fromMachine(int id) => _taught.contains(id);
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

  bool _learnMachine(int id, int? replace) {
    if (unlocked(id)) return false;
    if (length < 4) {
      if (replace != null) return false;
      _slots.add(id);
    } else {
      if (replace == null || replace < 0 || replace >= length) return false;
      _slots[replace] = id;
    }
    _pp[id] = moveDex[id]!.maxPp;
    _taught.add(id);
    return true;
  }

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
    if (_taught.isNotEmpty) 'taught': _taught.toList(),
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
    _taught.addAll(List<int>.from(data['taught'] ?? const []));
    if (_taught.any((id) => !unlocked(id) || !machineUsers.containsKey(id)) ||
        _slots.isEmpty ||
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
