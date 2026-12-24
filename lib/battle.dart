part of 'game.dart';

extension Battle on Game {
  Move? get forcedMove => moveDex[field.player.pending];
  bool get resting => field.player.active.has(Effect.recharge);
  bool get lockedTurn => forcedMove != null || resting;
  bool get canSwitch =>
      enemy != null &&
      !lockedTurn &&
      _Turn(this).mine.canLeave &&
      party.where((m) => m.hp > 0).length > 1;

  bool canUse(Move move) =>
      enemy != null && !lockedTurn && _Turn(this).mine.canUse(move);
  bool get needsStruggle =>
      !lockedTurn &&
      enemy != null &&
      !party[active].moves.equipped.any((m) => m.damaging && canUse(m));
  double matchup(Move move) => _Turn(this).mine.factor(move);
  String battleType(Move move) => _Turn(this).mine.element(move);
  int hitChance(Move move) => _Turn(this).mine.accuracy(move);
  String battleTypes(bool opponent) {
    final t = _Turn(this);
    return (opponent ? t.foe : t.mine).types.join(' · ');
  }

  int battleSpeed(bool opponent) {
    final t = _Turn(this);
    return (opponent ? t.foe : t.mine).stat(Stat.speed);
  }

  void attack(int index) {
    if (enemy == null) return;
    final set = party[active].moves;
    if (index < 0 || index >= set.length || !canUse(set[index])) return;
    _Turn(this).resolve(move: set[index]);
  }

  void continueTurn() {
    if (enemy != null && lockedTurn) _Turn(this).resolve(move: forcedMove);
  }

  void useStruggle() {
    if (needsStruggle) _Turn(this).resolve(move: struggle);
  }

  void switchTo(int slot) {
    if (!canSwitch ||
        slot == active ||
        slot < 0 ||
        slot >= party.length ||
        party[slot].hp == 0) {
      return;
    }
    _Turn(this).resolve(slot: slot);
  }

  void _win() {
    final m = party[active];
    for (final (slot, member) in party.indexed) {
      if (!gym || _gymParticipants.contains(slot)) member.train(enemy!.id);
    }
    m.earn(360);
    if (gym) badges[region]++;
    finish(
      gym
          ? '${regions[region]} 배지 ${badges[region]}개 획득!'
          : '승리! ${m.name} 경험치 +360${m.moves.hasNew ? " · 새 기술!" : ""}',
    );
  }
}

// Actors live for one decision. Only BattleField and Member survive a save.
class _Actor {
  _Actor(this.turn, this.player);
  final _Turn turn;
  final bool player;
  Game get game => turn.game;
  BattleField get field => game.field;
  BattleSide get side => player ? field.player : field.opponent;
  Member get m => player ? game.party[game.active] : game.enemy!;
  _Actor get other => player ? turn.foe : turn.mine;
  Ability? get ability =>
      has(Effect.suppression) ? null : side.copied ?? m.ability;
  HeldItem? get held => ability == Ability.klutz ? null : m.held;
  bool has(Effect e) => side.active.has(e);
  bool get alive => m.hp > 0;
  bool protect = false,
      endure = false,
      flinch = false,
      acted = false,
      reflected = false,
      snatch = false;
  int received = 0;
  MoveKind? receivedKind;
  Move? chosen;
  int hurt(int amount, {bool indirect = false}) {
    if (indirect && ability == Ability.magicGuard) return 0;
    final n = min(m.hp, max(0, amount));
    m.damage += n;
    return n;
  }

  int heal(int amount) {
    if (!alive || has(Effect.healBlock)) return 0;
    final n = min(m.damage, max(0, amount));
    m.damage -= n;
    return n;
  }

  bool get canLeave =>
      !has(Effect.bound) &&
      !has(Effect.trapped) &&
      !has(Effect.ingrain) &&
      !(other.ability == Ability.shadowTag && ability != Ability.shadowTag) &&
      !(other.ability == Ability.arenaTrap && grounded) &&
      !(other.ability == Ability.magnetPull && isType('강철'));

  bool canUse(Move move) {
    if (!m.moves.knows(move.id) ||
        m.moves.pp(move.id) == 0 ||
        move.requiresItem) {
      return false;
    }
    if (has(Effect.taunt) && !move.damaging ||
        has(Effect.disable) && side.disabled == move.id ||
        has(Effect.torment) && side.lastMove == move.id ||
        has(Effect.encore) && side.lastMove != move.id ||
        has(Effect.healBlock) &&
            (move.healing > 0 || move.id == 156 || move.drain > 0) ||
        other.has(Effect.imprison) && other.m.moves.knows(move.id)) {
      return false;
    }
    return true;
  }
}

class _Turn {
  _Turn(this.game) : random = Random(game.field.seed);
  final Game game;
  final Random random;
  BattleField get field => game.field;
  late final mine = _Actor(this, true), foe = _Actor(this, false);
  final summary = <String>[];
  bool escaped = false;
  void log(String text) => field.log.add(text);
  void note(String text) {
    summary.add(text);
    log(text);
  }

  bool roll(int percent) =>
      percent >= 100 || (percent > 0 && random.nextInt(100) < percent);

  Weather get weather {
    const suppress = {Ability.airLock, Ability.cloudNine};
    return suppress.contains(mine.ability) || suppress.contains(foe.ability)
        ? Weather.clear
        : field.weather;
  }

  void enter() {
    log(game.message);
    final first = mine.stat(Stat.speed) >= foe.stat(Stat.speed) ? mine : foe;
    first.onEntry();
    first.other.onEntry();
  }

  bool first(_Actor a, _Actor b) {
    final pa = a.chosen?.priority ?? 0, pb = b.chosen?.priority ?? 0;
    if (pa != pb) return pa > pb;
    if ((a.ability == Ability.stall) != (b.ability == Ability.stall)) {
      return b.ability == Ability.stall;
    }
    final sa = a.stat(Stat.speed), sb = b.stat(Stat.speed);
    if (sa == sb) return random.nextBool();
    return field.global.has(Effect.room) ? sa < sb : sa > sb;
  }

  void replace(int slot, {bool pass = false}) {
    if (mine.ability == Ability.naturalCure) mine.m.cure();
    final stages = field.player.stages.toList();
    final doll = field.player.substitute;
    field.player.withdraw();
    if (pass) {
      field.player.stages.setAll(0, stages);
      field.player.substitute = doll;
    }
    for (final e in [Effect.bound, Effect.trapped, Effect.infatuation]) {
      field.opponent.active[e] = 0;
    }
    game.active = slot;
    if (game.gym) game._gymParticipants.add(slot);
    note('${mine.m.name} 출전!');
    mine.onEntry();
  }

  // Commit one whole turn. The opponent has no access to the selected move
  // or the incoming party slot when making its choice.
  void resolve({Move? move, int? slot, bool missedBall = false}) {
    field.log.clear();
    foe.chosen = foe.choose();
    mine.chosen = move;
    if (slot != null || missedBall) {
      if (slot != null) replace(slot);
      if (missedBall) note('볼에서 나왔어!');
      mine.acted = true;
      if (mine.alive) foe.act();
    } else {
      final leader = first(mine, foe) ? mine : foe;
      leader.act();
      if (!escaped && leader.alive && leader.other.alive) leader.other.act();
    }
    if (escaped) {
      game.finish('배틀에서 벗어났어.');
      return;
    }
    if (foe.alive && !game.wiped) {
      if (mine.alive) {
        mine.endTurn();
      } else {
        field.player.team.tick();
      }
      if (foe.alive) foe.endTurn();
    }
    field.global.tick();
    if (field.weatherTurns > 0 && --field.weatherTurns == 0) {
      log('${field.weather.label} 끝');
      field.weather = Weather.clear;
    }
    game.turn++;
    field.seed = random.nextInt(1 << 30);
    if (!foe.alive && !game.wiped) {
      game._win();
      return;
    }
    while (!mine.alive) {
      if (game.wiped) {
        game.finish('모두 지쳤어. 센터에서 치료해 줘.');
        return;
      }
      replace(game.party.indexWhere((m) => m.hp > 0));
    }
    game.message = summary.join('  ·  ');
  }
}

extension _Action on _Actor {
  // Prefer useful attacks. Healing and control compete when they benefit
  // the current matchup, and equal scores are broken by the battle RNG.
  Move? choose() {
    if (has(Effect.recharge)) return null;
    if (side.pending != 0) return moveDex[side.pending];
    Move best = struggle;
    double score = 0;
    for (final move in m.moves.equipped.where(canUse)) {
      final value = _score(move);
      if (value > score ||
          value > 0 && value == score && turn.random.nextBool()) {
        score = value;
        best = move;
      }
    }
    if (best == struggle) {
      return m.moves.equipped
              .where((v) => v.damaging && canUse(v))
              .firstOrNull ??
          struggle;
    }
    return best;
  }

  double _score(Move move) {
    if (move.id == 150 ||
        (move.id == 252 && side.turns > 0) ||
        (move.id == 138 && other.m.status != Status.sleep)) {
      return 0;
    }
    if (m.status == Status.sleep && (move.id == 173 || move.id == 214)) {
      return 1000;
    }
    if (move.damaging) {
      if (factor(move) == 0) return 0;
      final base = move.fixedDamage(m, other.m);
      final estimate =
          base ??
          (move.knockout
              ? other.m.hp
              : move.retaliation
              ? max(1, m.maxHp ~/ 4)
              : damage(move, power(move), false, 93));
      final hits = move.hits == 5 ? 3 : max(1, move.hits);
      final total = estimate * hits;
      final knockout = total >= other.m.hp;
      return ((knockout ? 130 : 0) +
              (knockout && move.priority > 0 ? 60 : 0) +
              100 * min(total, other.m.hp) / other.m.hp) *
          accuracy(move) /
          100 /
          (move.charge ? 1.7 : 1);
    }
    if (move.healing > 0 || move.id == 156) return m.hp * 2 <= m.maxHp ? 85 : 0;
    if (move.ailment >= 1 &&
        move.ailment <= 5 &&
        other.canInflict(Status.values[move.ailment]) &&
        factor(move) > 0) {
      return (move.ailment == 2 ? 65 : 38) * accuracy(move) / 100;
    }
    if (move.id == 73 && !other.has(Effect.seed) && !other.isType('풀')) {
      return 40;
    }
    if (move.weather != null && move.weather != turn.weather) return 28;
    if (move.changes.isNotEmpty && side.turns < 2) return 21;
    if (move.protective && other.m.status.poisoned && side.chain == 0) {
      return 55;
    }
    if (move.fieldEffect != null && side.turns == 0) return 24;
    if (move.ailment == 6 && !other.has(Effect.confusion)) return 31;
    return 0;
  }

  void act() {
    acted = true;
    final move = chosen;
    final releasing = side.pending != 0;
    side.pending = 0;
    if (move == null || has(Effect.recharge)) {
      turn.note('${m.name} 반동');
      return;
    }
    if (!ready(move)) {
      side.rampage = 0;
      return;
    }
    if (!releasing && move != struggle) {
      if (!canUse(move) || !m.moves._spend(move.id)) {
        turn.note('${move.name} 사용 불가');
        return;
      }
      if (other.ability == Ability.pressure && !move.targetsSelf) {
        m.moves._spend(move.id);
      }
    }
    for (final e in [Effect.destiny, Effect.grudge]) {
      side.active[e] = 0;
    }
    final previous = side.lastMove;
    side.used.add(move.id);
    side.chain =
        previous == move.id ||
            (move.protective && moveDex[previous]?.protective == true)
        ? min(8, side.chain + 1)
        : 0;
    side.lastMove = move.id;
    turn.log('${player ? "내" : "상대"} ${m.name} · ${move.name}');
    if (move.charge &&
        !releasing &&
        !(move.id == 76 && turn.weather == Weather.sun)) {
      side.pending = move.id;
      if (move.id == 130) change(Stage.defense, 1, self: true);
      turn.note('${move.name} 준비');
      return;
    }
    if (move.id == 117 && (!releasing || side.bide > 1)) {
      if (!releasing) {
        side.bide = 2;
        side.stored = 0;
      } else {
        side.bide--;
      }
      side.pending = 117;
      turn.note('참기 준비');
      return;
    }
    perform(move);
    if (alive && const {37, 80, 200}.contains(move.id)) {
      if (!releasing) side.rampage = 2 + turn.random.nextInt(2);
      if (--side.rampage > 0) {
        side.pending = move.id;
      } else {
        confuse();
      }
    }
  }

  void perform(Move move, {bool called = false}) {
    final id = move.id;
    if (!move.targetsSelf && other.protect && id != 364 && id != 467) {
      turn.note('${move.name} 차단');
      return;
    }
    if (id == 252 && side.turns != 0 ||
        id == 389 && (other.acted || other.chosen?.damaging != true) ||
        id == 264 && received > 0 ||
        id == 364 && !other.protect ||
        id == 138 && other.m.status != Status.sleep ||
        (id == 173 || id == 214) && m.status != Status.sleep ||
        id == 255 && side.stock == 0 ||
        id == 387 &&
            (m.moves.length < 2 ||
                m.moves.equipped.any((v) => !side.used.contains(v.id))) ||
        move.requiresItem) {
      turn.note('${move.name} 실패');
      return;
    }
    if (id == 364 || id == 467) other.protect = false;
    if (id == 120 || id == 153) {
      if (ability == Ability.damp || other.ability == Ability.damp) {
        turn.note('습기 · 실패');
        return;
      }
    }
    if (!turn.roll(accuracy(move))) {
      turn.note('${move.name} 빗나감');
      if (id == 26 || id == 136) hurt(max(1, m.maxHp ~/ 2), indirect: true);
    } else if (id == 248 || id == 353) {
      if (other.side.team.has(Effect.delayed)) {
        turn.note('${move.name} 실패');
      } else {
        other.side.team[Effect.delayed] = 3;
        other.side.delayedDamage = damage(
          move,
          power(move),
          false,
          85 + turn.random.nextInt(16),
        );
        turn.note('${move.name} 예고');
      }
    } else if (factor(move) == 0) {
      other.absorb(element(move));
      turn.note('${move.name} 무효');
    } else if (move.damaging) {
      strike(move);
    } else if (!move.targetsSelf && other.side.substitute > 0) {
      turn.note('대타가 막았어');
    } else if (!called &&
        ((!move.targetsSelf && other.reflected) ||
            (move.targetsSelf && other.snatch))) {
      other.perform(move, called: true);
    } else {
      support(move, called: called);
    }
    if (id == 120 || id == 153) hurt(m.hp);
  }
}
