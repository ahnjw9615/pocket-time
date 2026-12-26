part of 'game.dart';

extension _Rules on _Actor {
  bool get ignores => ability == Ability.moldBreaker;
  Ability? get defender => ignores ? null : other.ability;
  String? get weatherType => switch (turn.weather) {
    Weather.rain => '물',
    Weather.sun => '불꽃',
    Weather.hail => '얼음',
    Weather.sand => '바위',
    _ => null,
  };
  List<String> get types {
    if (side.type != null) return side.type!.split(' · ');
    if (ability == Ability.forecast &&
        turn.weather != Weather.sand &&
        weatherType != null) {
      return [weatherType!];
    }
    return catalog[m.id].types.split(' · ');
  }

  bool isType(String name) => types.contains(name);
  bool get grounded =>
      field.global.has(Effect.gravity) ||
      has(Effect.ingrain) ||
      (!isType('비행') && !has(Effect.magnetRise) && ability != Ability.levitate);
  String element(Move move) {
    if (move == struggle) return '무속성';
    if (ability == Ability.normalize) return '노말';
    if (move.id == 311 && weatherType != null) return weatherType!;
    return move.typeFor(m);
  }

  double factor(Move move) {
    if (move == struggle) return 1;
    if (move.sound && defender == Ability.soundproof && !move.targetsSelf) {
      return 0;
    }
    if (!move.damaging && move.id != 86) return 1;
    final type = element(move);
    if (type == '땅' &&
        !other.grounded &&
        !(ignores && !other.isType('비행') && !other.has(Effect.magnetRise))) {
      return 0;
    }
    if (type == '불꽃' && defender == Ability.flashFire ||
        type == '물' &&
            (defender == Ability.waterAbsorb || defender == Ability.drySkin) ||
        type == '전기' &&
            (defender == Ability.voltAbsorb ||
                defender == Ability.motorDrive)) {
      return 0;
    }
    double result = 1;
    for (final t in other.types) {
      if (t == '비행' && type == '땅' && other.grounded ||
          t == '고스트' &&
              (type == '노말' || type == '격투') &&
              (ability == Ability.scrappy || other.has(Effect.foresight)) ||
          t == '악' && type == '에스퍼' && other.has(Effect.miracle)) {
        continue;
      }
      result *= typeChart[type]![t] ?? 1;
    }
    if (move.damaging && defender == Ability.wonderGuard && result <= 1) {
      return 0;
    }
    if (result == 0) return 0;
    if (move.fixedDamage(m, other.m) != null ||
        move.retaliation ||
        move.knockout ||
        move.id == 149) {
      return 1;
    }
    return result;
  }

  int stage(Stage s) {
    final value = side.stages[s.index];
    return ability == Ability.simple ? (value * 2).clamp(-6, 6) : value;
  }

  int stat(Stat stat, {bool critical = false, bool ignore = false}) {
    final attack = stat == Stat.attack || stat == Stat.spAttack;
    var n = stage(Stage.values[stat.index - 1]);
    if (ignore || critical && (attack ? n < 0 : n > 0)) n = 0;
    if (has(Effect.powerTrick)) {
      if (stat == Stat.attack) {
        stat = Stat.defense;
      } else if (stat == Stat.defense) {
        stat = Stat.attack;
      }
    }
    var value = m.stat(stat) * (2 + max(0, n)) ~/ (2 + max(0, -n));
    final status = m.status != Status.healthy;
    final sun = turn.weather == Weather.sun;
    if (stat == Stat.speed) {
      if (side.team.has(Effect.tailwind)) value *= 2;
      if (ability == Ability.swiftSwim && turn.weather == Weather.rain ||
          ability == Ability.chlorophyll && sun) {
        value *= 2;
      }
      if (ability == Ability.quickFeet && status) {
        value = value * 3 ~/ 2;
      } else if (m.status == Status.paralysis) {
        value ~/= 4;
      }
    }
    if (stat == Stat.attack) {
      if (ability == Ability.hugePower || ability == Ability.purePower) {
        value *= 2;
      }
      if (ability == Ability.hustle || ability == Ability.guts && status) {
        value = value * 3 ~/ 2;
      }
    }
    if ((stat == Stat.attack || stat == Stat.speed) &&
        ability == Ability.slowStart &&
        side.turns < 5) {
      value ~/= 2;
    }
    if (stat == Stat.spAttack && ability == Ability.solarPower && sun ||
        stat == Stat.defense && ability == Ability.marvelScale && status ||
        stat == Stat.spDefense &&
            turn.weather == Weather.sand &&
            isType('바위') ||
        (stat == Stat.spDefense || stat == Stat.attack) &&
            ability == Ability.flowerGift &&
            sun) {
      value = value * 3 ~/ 2;
    }
    return max(1, value);
  }

  int accuracy(Move move) {
    if (move.targetsSelf) return 100;
    if (move.knockout &&
        (m.level < other.m.level || defender == Ability.sturdy)) {
      return 0;
    }
    if (ability == Ability.noGuard ||
        other.ability == Ability.noGuard ||
        has(Effect.lock)) {
      return 100;
    }
    final id = move.id;
    final invulnerable = switch (other.side.pending) {
      19 || 340 => !const {16, 18, 87, 239, 327}.contains(id),
      91 => id != 89 && id != 222,
      291 => id != 57 && id != 250,
      467 => true,
      _ => false,
    };
    if (invulnerable) return 0;
    if (move.knockout) return min(100, 30 + m.level - other.m.level);
    if (move.accuracy == 0 ||
        id == 87 && turn.weather == Weather.rain ||
        id == 59 && turn.weather == Weather.hail) {
      return 100;
    }
    double value = id == 87 && turn.weather == Weather.sun
        ? 50
        : move.accuracy.toDouble();
    final evade =
        other.has(Effect.foresight) ||
            other.has(Effect.miracle) ||
            ability == Ability.unaware
        ? 0
        : other.stage(Stage.evasion);
    final delta =
        ((defender == Ability.unaware ? 0 : stage(Stage.accuracy)) - evade)
            .clamp(-6, 6);
    value *= (3 + max(0, delta)) / (3 + max(0, -delta));
    if (field.global.has(Effect.gravity)) value *= 5 / 3;
    if (ability == Ability.compoundEyes) value *= 1.3;
    if (ability == Ability.hustle && move.kind == MoveKind.physical) {
      value *= 0.8;
    }
    if (defender == Ability.sandVeil && turn.weather == Weather.sand ||
        defender == Ability.snowCloak && turn.weather == Weather.hail) {
      value *= 0.8;
    }
    if (defender == Ability.tangledFeet && other.has(Effect.confusion)) {
      value /= 2;
    }
    return value.floor().clamp(1, 100);
  }

  bool critical(Move move) {
    if (defender == Ability.battleArmor ||
        defender == Ability.shellArmor ||
        other.side.team.has(Effect.lucky)) {
      return false;
    }
    final level =
        move.critical +
        (has(Effect.focus) ? 2 : 0) +
        (ability == Ability.superLuck ? 1 : 0);
    return turn.random.nextInt(48) < const [3, 6, 12, 16, 24][min(level, 4)];
  }

  int power(Move move) {
    final against = other.side.pending;
    final base = move.powerFor(m, other.m);
    return switch (move.id) {
      16 || 239 when against == 19 || against == 340 => base * 2,
      57 || 250 when against == 291 => base * 2,
      89 || 222 when against == 91 => base * 2,
      76 when turn.weather != Weather.clear && turn.weather != Weather.sun =>
        base ~/ 2,
      205 || 301 =>
        base * (1 << min(4, side.chain % 5)) * (has(Effect.curled) ? 2 : 1),
      210 => base * (1 << min(4, side.chain)),
      255 => max(1, side.stock) * 100,
      263
          when m.status.poisoned ||
              m.status == Status.paralysis ||
              m.status == Status.burn =>
        base * 2,
      279 || 419 when received > 0 => base * 2,
      311 when turn.weather != Weather.clear => base * 2,
      358 when other.m.status == Status.sleep => base * 2,
      362 when other.m.hp * 2 <= other.m.maxHp => base * 2,
      360 => min(150, 1 + 25 * other.stat(Stat.speed) ~/ stat(Stat.speed)),
      371 when other.acted => base * 2,
      372 when other.received > 0 => base * 2,
      386 => min(
        200,
        60 + 20 * other.side.stages.fold<int>(0, (v, n) => v + max(0, n)),
      ),
      _ => base,
    };
  }

  int damage(Move move, int power, bool crit, int roll) {
    final special = move.kind == MoveKind.special;
    final offense = stat(
      special ? Stat.spAttack : Stat.attack,
      critical: crit,
      ignore: defender == Ability.unaware,
    );
    var defense = other.stat(
      special ? Stat.spDefense : Stat.defense,
      critical: crit,
      ignore: ability == Ability.unaware,
    );
    if (move.id == 120 || move.id == 153) defense = max(1, defense ~/ 2);
    final type = element(move);
    final factor = this.factor(move);
    var modifier = 1.0;
    if (ability == Ability.technician && power <= 60) modifier *= 1.5;
    if (ability == Ability.ironFist && move.punch ||
        ability == Ability.reckless && move.drain < 0) {
      modifier *= 1.2;
    }
    if (ability == Ability.rivalry &&
        m.female != null &&
        other.m.female != null) {
      modifier *= m.female == other.m.female ? 1.25 : 0.75;
    }
    if (m.hp * 3 <= m.maxHp &&
        const {
              Ability.blaze: '불꽃',
              Ability.torrent: '물',
              Ability.overgrow: '풀',
              Ability.swarm: '벌레',
            }[ability] ==
            type) {
      modifier *= 1.5;
    }
    if (type == '전기' && has(Effect.charge)) modifier *= 2;
    if (type == '전기' && field.global.has(Effect.mud) ||
        type == '불꽃' && field.global.has(Effect.water)) {
      modifier *= 0.5;
    }
    if (type == '불꽃' && has(Effect.fire)) modifier *= 1.5;
    if (type == '불꽃' && defender == Ability.drySkin) modifier *= 1.25;
    if (type == '불꽃' && defender == Ability.heatproof ||
        (type == '불꽃' || type == '얼음') && defender == Ability.thickFat) {
      modifier *= 0.5;
    }
    if (turn.weather == Weather.sun || turn.weather == Weather.rain) {
      if (type == '불꽃') modifier *= turn.weather == Weather.sun ? 1.5 : 0.5;
      if (type == '물') modifier *= turn.weather == Weather.rain ? 1.5 : 0.5;
    }
    if (!special && m.status == Status.burn && ability != Ability.guts) {
      modifier *= 0.5;
    }
    if (!crit &&
        other.side.team.has(special ? Effect.screen : Effect.reflect)) {
      modifier *= 0.5;
    }
    if (crit) modifier *= ability == Ability.sniper ? 3 : 2;
    if (factor < 1 && ability == Ability.tintedLens) modifier *= 2;
    if (factor > 1 &&
        (defender == Ability.filter || defender == Ability.solidRock)) {
      modifier *= 0.75;
    }
    if (held?.boosts(move.kind) == true && move != struggle) {
      power = power * 11 ~/ 10;
    }
    final base = (2 * m.level ~/ 5 + 2) * power * offense ~/ defense ~/ 50 + 2;
    final rolled = base * roll ~/ 100;
    final stab = isType(type)
        ? (ability == Ability.adaptability ? rolled * 2 : rolled * 3 ~/ 2)
        : rolled;
    return max(1, (stab * factor * modifier).floor());
  }

  void strike(Move move) {
    final id = move.id;
    if (id == 280) {
      other.side.team[Effect.reflect] = 0;
      other.side.team[Effect.screen] = 0;
    }
    final fixed = switch (id) {
      12 || 32 || 90 || 329 => other.m.hp,
      68 => receivedKind == MoveKind.physical ? received * 2 : 0,
      243 => receivedKind == MoveKind.special ? received * 2 : 0,
      368 => received * 3 ~/ 2,
      117 => side.stored * 2,
      149 => max(1, m.level * (5 + turn.random.nextInt(11)) ~/ 10),
      _ => move.fixedDamage(m, other.m),
    };
    if (fixed == 0) {
      turn.note(tr('{0} 실패', [move.name]));
      return;
    }
    var strength = power(move);
    if (id == 217) {
      final draw = turn.random.nextInt(10);
      if (draw >= 8) {
        turn.note(tr('프레젠트 +{0}', [other.heal(max(1, other.m.maxHp ~/ 4))]));
        return;
      }
      strength = draw < 4
          ? 40
          : draw < 7
          ? 80
          : 120;
    }
    if (id == 222) {
      final draw = turn.random.nextInt(100);
      strength = switch (draw) {
        < 5 => 10,
        < 15 => 30,
        < 35 => 50,
        < 65 => 70,
        < 85 => 90,
        < 95 => 110,
        _ => 150,
      };
    }
    final count = switch (move.hits) {
      5 =>
        ability == Ability.skillLink
            ? 5
            : const [2, 2, 2, 3, 3, 3, 4, 5][turn.random.nextInt(8)],
      6 =>
        player
            ? game.combatTeam
                  .where((p) => p.hp > 0 && p.status == Status.healthy)
                  .length
            : 1,
      _ => max(1, move.hits),
    };
    int total = 0, hits = 0;
    bool anyCrit = false;
    for (int i = 0; i < count && alive && other.alive; i++) {
      if (id == 167 &&
          i > 0 &&
          ability != Ability.skillLink &&
          !turn.roll(accuracy(move))) {
        break;
      }
      final crit = fixed == null && critical(move);
      anyCrit |= crit;
      final n =
          fixed ??
          damage(
            move,
            id == 167 ? strength * (i + 1) : strength,
            crit,
            85 + turn.random.nextInt(16),
          );
      hits++;
      if (other.side.substitute > 0) {
        final loss = min(other.side.substitute, n);
        other.side.substitute -= loss;
        total += loss;
        turn.log(tr('대타 −{0}', [loss]));
        continue;
      }
      final dealt = other.hurt(
        id == 206 || other.endure ? min(other.m.hp - 1, n) : n,
      );
      total += dealt;
      other.received += dealt;
      other.receivedKind = move.kind;
      if (other.side.pending == 117) other.side.stored += dealt;
      if (dealt > 0) {
        if (other.m.status == Status.freeze && element(move) == '불꽃') {
          other.m.cure();
        }
        if (crit && defender == Ability.angerPoint) {
          other.change(Stage.attack, 12, self: true);
        }
        if (other.alive || move.boostsUser) secondary(move);
        if (move.contact) contact();
        if (other.alive &&
            defender == Ability.colorChange &&
            move != struggle) {
          other.side.type = element(move);
        }
      }
    }
    turn.note(
      '${move.name}${hits > 1 ? tr(' {0}회', [hits]) : ""}${anyCrit ? tr(' 급소') : ""} −$total',
    );
    if (move == struggle) hurt(max(1, m.maxHp ~/ 4));
    if (total > 0 && move.drain != 0) {
      final amount = max(1, total * move.drain.abs() ~/ 100);
      if (move.drain > 0 && defender != Ability.liquidOoze) {
        turn.log(tr('흡수 +{0}', [heal(amount)]));
      } else if (move.drain > 0 || ability != Ability.rockHead) {
        turn.log(tr('반동 −{0}', [hurt(amount, indirect: true)]));
      }
    }
    if (!other.alive) {
      if (other.has(Effect.destiny)) hurt(m.hp);
      if (other.has(Effect.grudge) && move != struggle && m.moves.knows(id)) {
        m.moves._pp[id] = 0;
      }
    }
    if (id == 255) consumeStock();
    if (id == 358 && other.m.status == Status.sleep) other.m.cure();
    if (id == 229) {
      for (final e in [Effect.rocks, Effect.spikes, Effect.toxicSpikes]) {
        side.team[e] = 0;
      }
      side.active[Effect.seed] = side.active[Effect.bound] = 0;
    }
    if (element(move) == '전기') side.active[Effect.charge] = 0;
    if (move.recharge) side.active[Effect.recharge] = 2;
    if (id == 369 &&
        alive &&
        other.alive &&
        (player ? game.canSwitch : canLeave)) {
      switchNext();
    }
  }
}
