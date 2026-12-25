part of 'game.dart';

/// A receipt belongs to an individual, even if it evolves, goes to storage
/// or leaves the team during a break. Only clock ticks add to these spans.
class ExplorationGrowth {
  ExplorationGrowth._(Member m)
    : serial = m.serial,
      species = m.id,
      shiny = m.shiny;

  final int serial;
  int species;
  final bool shiny;
  int friendship = 0;
  final learned = <int>[];
  final _spans = <({int from, int to})>[];

  int get xp => _spans.fold(0, (sum, s) => sum + s.to - s.from);
  int get endXp => _spans.last.to;
  int get startLevel => 1 + _spans.first.from ~/ Member.levelCost;
  int get endLevel => 1 + endXp ~/ Member.levelCost;
  int get levelsGained => _spans.fold(
    0,
    (n, s) => n + s.to ~/ Member.levelCost - s.from ~/ Member.levelCost,
  );

  // A battle during a pause can leave gaps. Skip those points in the bar,
  // and never attribute a level earned in battle to the expedition.
  int xpAt(double progress) {
    var left = (xp * progress).round();
    for (final s in _spans) {
      if (left < s.to - s.from) return s.from + left;
      left -= s.to - s.from;
    }
    return endXp;
  }

  void _credit(Member m, int gain) {
    final before = m.xp;
    final bond = m.friendship;
    final moves = m.moves._pp;
    final count = moves.length;
    m.earn(gain);
    m.bond += gain;
    species = m.id;
    friendship += m.friendship - bond;
    if (moves.length > count) learned.addAll(moves.keys.skip(count));
    if (_spans.isNotEmpty && _spans.last.to == before) {
      _spans.last = (from: _spans.last.from, to: m.xp);
    } else {
      _spans.add((from: before, to: m.xp));
    }
  }

  Map<String, dynamic> toJson() => {
    'serial': serial,
    'species': species,
    'shiny': shiny,
    'friendship': friendship,
    'learned': learned,
    'spans': [
      for (final s in _spans) [s.from, s.to],
    ],
  };

  ExplorationGrowth._read(Map<String, dynamic> data)
    : serial = data['serial'],
      species = data['species'],
      shiny = data['shiny'],
      friendship = data['friendship'] {
    learned.addAll(List<int>.from(data['learned']));
    if (serial < 1 ||
        species < 1 ||
        species > speciesCount ||
        friendship < 0 ||
        friendship > 255 ||
        learned.toSet().length != learned.length ||
        learned.any((id) => !moveDex.containsKey(id))) {
      throw const FormatException('잘못된 탐험 성장 기록');
    }
    for (final pair in data['spans'] as List) {
      if (pair case [final int from, final int to]
          when from >= 0 &&
              to >= from &&
              to <= 99 * Member.levelCost &&
              (_spans.isEmpty || from > _spans.last.to)) {
        _spans.add((from: from, to: to));
      } else {
        throw const FormatException('잘못된 탐험 경험치');
      }
    }
    if (_spans.isEmpty) throw const FormatException('빈 탐험 성장 기록');
  }
}

class ExplorationRewards {
  ExplorationRewards({this.partial = false});

  final growth = <int, ExplorationGrowth>{};
  int points = 0, tickets = 0;
  int? completedDay;
  final bool partial;
  int? _leader;

  // Old v7 saves only recorded the combined partner gains, without identities.
  int earlierXp = 0, earlierFriendship = 0;
  bool get hasEarlier => earlierXp > 0 || earlierFriendship > 0;
  int get partnerXp => growth[_leader]?.xp ?? earlierXp;
  int get friendship => growth[_leader]?.friendship ?? earlierFriendship;

  void _credit(Member m, int gain, {required bool partner}) {
    if (partner) _leader = m.serial;
    growth.putIfAbsent(m.serial, () => ExplorationGrowth._(m))._credit(m, gain);
  }

  ExplorationRewards.read(Map<String, dynamic> data)
    : points = data['points'],
      tickets = data['tickets'],
      partial = data['partial'],
      completedDay = data['completedDay'],
      _leader = data['leader'] {
    final legacy = !data.containsKey('growth');
    earlierXp = legacy ? data['xp'] : data['earlierXp'] ?? 0;
    earlierFriendship = legacy
        ? data['friendship']
        : data['earlierFriendship'] ?? 0;
    if (points < 0 ||
        tickets < 0 ||
        earlierXp < 0 ||
        earlierFriendship < 0 ||
        (data['xp'] as int) < 0 ||
        (data['friendship'] as int) < 0) {
      throw const FormatException('잘못된 탐험 보상');
    }
    if (legacy) return;
    for (final row in data['growth'] as List) {
      final result = ExplorationGrowth._read(row);
      if (growth.containsKey(result.serial)) {
        throw const FormatException('중복된 탐험 개체 번호');
      }
      growth[result.serial] = result;
    }
    if (growth.isNotEmpty && !growth.containsKey(_leader)) {
      throw const FormatException('잘못된 탐험 파트너');
    }
  }

  Map<String, dynamic> toJson() => {
    'xp': partnerXp,
    'friendship': friendship,
    'points': points,
    'tickets': tickets,
    'partial': partial,
    if (completedDay != null) 'completedDay': completedDay,
    if (_leader != null) 'leader': _leader,
    if (hasEarlier) 'earlierXp': earlierXp,
    if (hasEarlier) 'earlierFriendship': earlierFriendship,
    'growth': growth.values.toList(),
  };
}
