part of 'game.dart';

/// These are receipts for changes already applied. Loading a receipt never
/// rolls a ball, grants experience or teaches a move.
sealed class ProgressEvent {
  ProgressEvent(this.member, this.origin);
  final Member member;
  final EvolutionOrigin origin;

  Map<String, dynamic> toJson() => {
    'serial': member.serial,
    'origin': origin.name,
  };

  factory ProgressEvent._read(Map row, Map<int, Member> members) {
    final m = members[row['serial']];
    final origin = EvolutionOrigin.values
        .where((o) => o.name == row['origin'])
        .firstOrNull;
    if (m == null || origin == null) throw const FormatException('잘못된 성장 이벤트');
    switch (row['kind']) {
      case 'catch':
        final ball = row['ball'];
        if (ball is int &&
            ball >= 0 &&
            ball < ballNames.length &&
            origin == EvolutionOrigin.battle) {
          return CatchReport(m, ball, row['first']);
        }
      case 'level':
        final from = row['from'], to = row['to'];
        final before = List<int>.from(row['before']),
            after = List<int>.from(row['after']);
        if (from is int &&
            to is int &&
            from >= 1 &&
            to > from &&
            to <= m.permanentLevel &&
            before.length == Stat.values.length &&
            after.length == Stat.values.length &&
            before.every((v) => v > 0) &&
            after.every((v) => v > 0)) {
          return LevelReport._(m, origin, from, to, before, after);
        }
      case 'move':
        final id = row['move'];
        if (id is int && m.moves.unlocked(id)) {
          return MoveLesson(m, origin, moveDex[id]!);
        }
    }
    throw const FormatException('잘못된 성장 이벤트 기록');
  }
}

class CatchReport extends ProgressEvent {
  CatchReport(Member m, this.ball, this.first)
    : super(m, EvolutionOrigin.battle);
  final int ball;
  final bool first;

  @override
  Map<String, dynamic> toJson() => {
    ...super.toJson(),
    'kind': 'catch',
    'ball': ball,
    'first': first,
  };
}

class LevelReport extends ProgressEvent {
  LevelReport._(
    super.member,
    super.origin,
    this.from,
    this.to,
    this.before,
    this.after,
  );
  final int from, to;
  final List<int> before, after;

  // Compare at equal effort and without the temporary gym level restriction.
  factory LevelReport(Member m, EvolutionOrigin origin, int from, int to) {
    List<int> stats(int level) => [
      for (final stat in Stat.values) m._statAt(stat, level, m.ev),
    ];
    return LevelReport._(m, origin, from, to, stats(from), stats(to));
  }

  @override
  Map<String, dynamic> toJson() => {
    ...super.toJson(),
    'kind': 'level',
    'from': from,
    'to': to,
    'before': before,
    'after': after,
  };
}

class MoveLesson extends ProgressEvent {
  MoveLesson(super.member, super.origin, this.move);
  final Move move;
  bool get equipped => member.moves.knows(move.id);

  @override
  Map<String, dynamic> toJson() => {
    ...super.toJson(),
    'kind': 'move',
    'move': move.id,
  };
}

extension ProgressEvents on Game {
  // In particular, never offer a loadout change between two gym opponents.
  ProgressEvent? get progressEvent =>
      enemy == null && !exploring && !hasResult ? _events.firstOrNull : null;
  int get remainingEvents => _events.length;

  void _lessons(Member m, EvolutionOrigin origin, Iterable<int> ids) {
    for (final id in ids) {
      if (m.moves.unlocked(id)) {
        _events.add(MoveLesson(m, origin, moveDex[id]!));
      }
    }
  }

  void _reportExploration() {
    for (final m in companions) {
      final row = rewards.growth[m.serial];
      if (row == null) continue;
      // Don't include levels earned while the timer was paused.
      for (final span in row._spans) {
        final from = 1 + span.from ~/ Member.levelCost,
            to = 1 + span.to ~/ Member.levelCost;
        if (to > from) {
          _events.add(LevelReport(m, EvolutionOrigin.exploration, from, to));
        }
      }
      _lessons(m, EvolutionOrigin.exploration, row.learned);
    }
  }

  void _battleExperience(Member m) {
    final from = m.permanentLevel;
    final count = m.moves._pp.length;
    m.earn(360);
    if (m.permanentLevel == from) return;
    _identify(m);
    _events.add(LevelReport(m, EvolutionOrigin.battle, from, m.permanentLevel));
    _lessons(m, EvolutionOrigin.battle, m.moves._pp.keys.skip(count));
  }

  // Persist the choice and removal of this exact prompt together. An old
  // callback (e.g. a double click) cannot consume the following prompt.
  bool confirmProgress(
    ProgressEvent event, {
    int? replace,
    void Function()? persist,
  }) {
    if (!identical(progressEvent, event)) return false;
    final oldOffer = _evolutionOffer;
    final slots = event.member.moves._slots;
    int? original;
    if (replace != null) {
      if (event is! MoveLesson || replace < 0 || replace >= slots.length) {
        return false;
      }
      original = slots[replace];
      if (!replaceMove(event.member, replace, event.move.id)) return false;
      _offerEvolution(event.origin);
    }
    _events.removeAt(0);
    try {
      persist?.call();
    } catch (_) {
      _events.insert(0, event);
      if (original != null) slots[replace!] = original;
      _evolutionOffer = oldOffer;
      rethrow;
    }
    return true;
  }
}
