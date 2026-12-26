part of 'game.dart';

extension Battle on Game {
  Move? get forcedMove => moveDex[field.player.pending];
  bool get resting => field.player.active.has(Effect.recharge);
  bool get lockedTurn => forcedMove != null || resting;
  bool get canSwitch =>
      enemy != null &&
      !lockedTurn &&
      _Turn(this).mine.canLeave &&
      combatTeam.where((m) => m.hp > 0).length > 1;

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
        !combatSlots.contains(slot) ||
        party[slot].hp == 0) {
      return;
    }
    _Turn(this).resolve(slot: slot);
  }

  void _rewardOpponent() {
    final m = party[active];
    for (final (slot, member) in party.indexed) {
      if (!gym || _gymParticipants.contains(slot)) member.train(enemy!.id);
    }
    _battleExperience(m);
    if (!gym) {
      finish(
        tr('승리! {0} 경험치 +360{1}', [
          m.name,
          m.moves.hasNew ? tr(' · 새 기술!') : "",
        ]),
      );
    }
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
    useGymItem();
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
    game._recorder?.finishAction();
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
    if (game.gym && foe.alive) game._gymParticipants.add(slot);
    note(tr('{0} 출전!', [mine.m.name]));
    mine.onEntry();
    game._recorder?.capture(true, BattleStepKind.entry);
  }

  void replaceFoe(int index, {bool pass = false}) {
    game._recorder?.finishAction();
    final battle = game._match!;
    final next = battle._bench.removeAt(index);
    if (foe.ability == Ability.naturalCure) foe.m.cure();
    if (foe.alive) {
      battle._bench.add((
        index: battle._activeIndex,
        member: foe.m,
        participants: {...game._gymParticipants},
      ));
    }
    final stages = pass ? field.opponent.stages.toList() : null;
    final doll = field.opponent.substitute;
    field.opponent.withdraw();
    if (stages != null) {
      field.opponent.stages.setAll(0, stages);
      field.opponent.substitute = doll;
    }
    for (final e in [Effect.bound, Effect.trapped, Effect.infatuation]) {
      field.player.active[e] = 0;
    }
    battle._activeIndex = next.index;
    game.enemy = next.member;
    game._gymParticipants
      ..clear()
      ..addAll(next.participants);
    if (mine.alive) game._gymParticipants.add(game.active);
    game.register(foe.m);
    note(tr('관장 · {0} 출전!', [foe.m.name]));
    foe.onEntry();
    game._recorder?.capture(false, BattleStepKind.entry);
    useGymItem();
  }

  void useGymItem({bool end = false}) {
    final match = game._match;
    final item = match?.item;
    if (match == null || item == null || !foe.alive) return;
    final m = foe.m;
    final side = field.opponent;
    switch (item) {
      case GymItem.oran:
      case GymItem.sitrus:
        final emerald = match.leader.region == 2;
        if (m.hp * 2 > m.maxHp || (emerald && !end)) return;
        final amount = item == GymItem.oran
            ? 10
            : emerald
            ? 30
            : m.maxHp ~/ 4;
        if (foe.heal(amount) == 0) return;
      case GymItem.chesto:
        if (m.status != Status.sleep) return;
        m.cure();
      case GymItem.lum:
        if (m.status == Status.healthy && !foe.has(Effect.confusion)) return;
        m.cure();
        side.active[Effect.confusion] = 0;
      case GymItem.herb:
        if (!side.stages.any((s) => s < 0)) return;
        for (int i = 0; i < side.stages.length; i++) {
          side.stages[i] = max(0, side.stages[i]);
        }
    }
    match._spent.add(match._activeIndex);
    log(tr('{0} · {1} 사용', [m.name, item.label]));
    game._recorder?.capture(false, BattleStepKind.item);
  }

  // Later leaders can pivot once in response to an attack already revealed.
  // Neither this decision nor move selection reads the player's new choice.
  int chooseReserve() {
    final match = game._match;
    final last = moveDex[field.player.lastMove];
    if (match == null ||
        match.leader.stage < 5 ||
        match._switched ||
        field.opponent.pending != 0 ||
        foe.has(Effect.recharge) ||
        !foe.canLeave ||
        last == null ||
        !last.damaging ||
        mine.factor(last) <= 1) {
      return -1;
    }
    final type = mine.element(last);
    return match._bench.indexWhere(
      (r) => typeEffectiveness(type, r.member.id) < 1,
    );
  }

  // Commit one whole turn. The opponent has no access to the selected move
  // or the incoming party slot when making its choice.
  void resolve({Move? move, int? slot, bool missedBall = false}) {
    field.log.clear();
    final reserve = chooseReserve();
    if (reserve < 0) foe.chosen = foe.choose();
    mine.chosen = move;
    if (reserve >= 0) {
      game._match!._switched = true;
      replaceFoe(reserve);
      foe.acted = true;
      if (slot != null) {
        replace(slot);
      } else if (foe.alive) {
        mine.act();
      }
    } else if (slot != null || missedBall) {
      if (slot != null) replace(slot);
      if (missedBall) {
        note(tr('볼에서 나왔어!'));
        game._recorder?.capture(true, BattleStepKind.ball);
      }
      mine.acted = true;
      if (mine.alive) foe.act();
    } else {
      final leader = first(mine, foe) ? mine : foe;
      leader.act();
      if (!escaped &&
          leader.alive &&
          leader.other.alive &&
          !leader.other.acted) {
        leader.other.act();
      }
    }
    if (escaped) {
      game.finish(tr('배틀에서 벗어났어.'));
      return;
    }
    if ((foe.alive || game._match?._bench.isNotEmpty == true) && !game.wiped) {
      if (mine.alive) {
        mine.endTurn();
        game._recorder?.capture(true, BattleStepKind.residual);
      } else {
        field.player.team.tick();
      }
      if (foe.alive) {
        foe.endTurn();
        game._recorder?.capture(false, BattleStepKind.residual);
        useGymItem(end: true);
      } else {
        field.opponent.team.tick();
      }
    }
    field.global.tick();
    if (field.weatherTurns > 0 && --field.weatherTurns == 0) {
      log(tr('{0} 끝', [field.weather.label]));
      field.weather = Weather.clear;
    }
    game.turn++;
    field.seed = random.nextInt(1 << 30);
    // Entry hazards can knock out successive replacements. Filling either
    // vacancy never starts another turn or lets the new member attack.
    while (!mine.alive || !foe.alive) {
      if (game.wiped) {
        // The lobby derives the need for healing from the current party.
        game.finish(game.gym ? tr('관장전 패배') : '');
        return;
      }
      if (!foe.alive) {
        game._rewardOpponent();
        if (!game.gym) return;
        if (game._match?._bench.isNotEmpty != true) {
          game.finish(tr('관장전 승리!'));
          return;
        }
        replaceFoe(0);
      }
      if (!mine.alive) {
        replace(game.combatSlots.firstWhere((i) => game.party[i].hp > 0));
      }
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
    final match = game._match;
    final suggested = match?.current?.opening;
    if (suggested != null && side.turns == 0) {
      final opening = moveDex[suggested]!;
      if (canUse(opening) &&
          factor(opening) > 0 &&
          (opening.weather == null || turn.weather != opening.weather) &&
          (opening.ailment < 1 ||
              opening.ailment > 5 ||
              opening.damaging ||
              other.canInflict(Status.values[opening.ailment]))) {
        return opening;
      }
    }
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
    if (move.id == 226 &&
        game._match?._bench.isNotEmpty == true &&
        side.stages.any((s) => s > 0)) {
      return 80;
    }
    if (move.changes.isNotEmpty && side.turns < 2) return 21;
    if (move.protective && other.m.status.poisoned && side.chain == 0) {
      return 55;
    }
    if (move.fieldEffect != null && side.turns == 0) return 24;
    if (move.ailment == 6 && !other.has(Effect.confusion)) return 31;
    return 0;
  }

  void act() {
    game._recorder?.acting = player;
    _execute();
    game._recorder?.finishAction();
    turn.useGymItem();
  }

  void _execute() {
    acted = true;
    final move = chosen;
    final releasing = side.pending != 0;
    side.pending = 0;
    if (move == null || has(Effect.recharge)) {
      turn.note(tr('{0} 반동', [m.name]));
      return;
    }
    if (!ready(move)) {
      side.rampage = 0;
      return;
    }
    if (!releasing && move != struggle) {
      if (!canUse(move) || !m.moves._spend(move.id)) {
        turn.note(tr('{0} 사용 불가', [move.name]));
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
    game._recorder?.move = move;
    turn.log('${player ? tr('내') : tr('상대')} ${m.name} · ${move.name}');
    if (move.charge &&
        !releasing &&
        !(move.id == 76 && turn.weather == Weather.sun)) {
      side.pending = move.id;
      if (move.id == 130) change(Stage.defense, 1, self: true);
      turn.note(tr('{0} 준비', [move.name]));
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
      turn.note(tr('참기 준비'));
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
      turn.note(tr('{0} 차단', [move.name]));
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
      turn.note(tr('{0} 실패', [move.name]));
      return;
    }
    if (id == 364 || id == 467) other.protect = false;
    if (id == 120 || id == 153) {
      if (ability == Ability.damp || other.ability == Ability.damp) {
        turn.note(tr('습기 · 실패'));
        return;
      }
    }
    if (!turn.roll(accuracy(move))) {
      turn.note(tr('{0} 빗나감', [move.name]));
      if (id == 26 || id == 136) hurt(max(1, m.maxHp ~/ 2), indirect: true);
    } else if (id == 248 || id == 353) {
      if (other.side.team.has(Effect.delayed)) {
        turn.note(tr('{0} 실패', [move.name]));
      } else {
        other.side.team[Effect.delayed] = 3;
        other.side.delayedDamage = damage(
          move,
          power(move),
          false,
          85 + turn.random.nextInt(16),
        );
        turn.note(tr('{0} 예고', [move.name]));
      }
    } else if (factor(move) == 0) {
      other.absorb(element(move));
      turn.note(tr('{0} 무효', [move.name]));
    } else if (move.damaging) {
      strike(move);
    } else if (!move.targetsSelf && other.side.substitute > 0) {
      turn.note(tr('대타가 막았어'));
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
