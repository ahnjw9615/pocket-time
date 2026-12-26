part of 'game.dart';

extension _Effects on _Actor {
  void onEntry() {
    if (side.team.has(Effect.rocks)) {
      hurt(
        max(1, (m.maxHp * typeEffectiveness('바위', m.id) / 8).floor()),
        indirect: true,
      );
    }
    if (grounded) {
      if (side.team.has(Effect.spikes)) {
        hurt(max(1, m.maxHp ~/ 8), indirect: true);
      }
      if (isType('독')) {
        side.team[Effect.toxicSpikes] = 0;
      } else if (side.team.has(Effect.toxicSpikes)) {
        inflict(Status.poison);
      }
    }
    if (!alive) return;
    if (ability == Ability.trace) side.copied = other.ability;
    if (ability == Ability.anticipation &&
        other.m.moves.equipped.any(
          (move) => move.knockout || move.damaging && other.factor(move) > 1,
        )) {
      turn.log(tr('{0} 위험예지 · 위험한 기술 감지', [m.name]));
    }
    if (ability == Ability.forewarn) {
      int weight(Move move) => move.knockout
          ? 160
          : move.retaliation
          ? 120
          : move.powerFor(other.m, m);
      final strongest = other.m.moves.equipped.reduce(
        (a, b) => weight(a) >= weight(b) ? a : b,
      );
      turn.log(tr('{0} 예지몽 · {1}', [m.name, strongest.name]));
    }
    final weather = const {
      Ability.drizzle: Weather.rain,
      Ability.drought: Weather.sun,
      Ability.sandStream: Weather.sand,
      Ability.snowWarning: Weather.hail,
    }[ability];
    if (weather != null) {
      field.weather = weather;
      field.weatherTurns = -1;
      turn.log('${ability!.displayName} · ${weather.label}');
    }
    if (ability == Ability.intimidate) {
      turn.log(tr('{0} 위협', [m.name]));
      other.change(Stage.attack, -1);
    }
    if (ability == Ability.download) {
      change(
        other.stat(Stat.defense) < other.stat(Stat.spDefense)
            ? Stage.attack
            : Stage.spAttack,
        1,
        self: true,
      );
    }
  }

  void absorb(String type) {
    if (type == '전기' && ability == Ability.voltAbsorb ||
        type == '물' &&
            (ability == Ability.waterAbsorb || ability == Ability.drySkin)) {
      turn.log('${ability!.displayName} +${heal(max(1, m.maxHp ~/ 4))}');
    }
    if (type == '불꽃' && ability == Ability.flashFire) {
      side.active[Effect.fire] = -1;
    }
    if (type == '전기' && ability == Ability.motorDrive) {
      change(Stage.speed, 1, self: true);
    }
  }

  bool canInflict(Status status) {
    if (!alive ||
        m.status != Status.healthy ||
        side.team.has(Effect.safeguard) ||
        ability == Ability.leafGuard && turn.weather == Weather.sun) {
      return false;
    }
    return switch (status) {
      Status.paralysis => ability != Ability.limber,
      Status.sleep =>
        ability != Ability.insomnia && ability != Ability.vitalSpirit,
      Status.freeze =>
        !isType('얼음') &&
            ability != Ability.magmaArmor &&
            turn.weather != Weather.sun,
      Status.burn => !isType('불꽃') && ability != Ability.waterVeil,
      Status.poison || Status.toxic =>
        !isType('독') && !isType('강철') && ability != Ability.immunity,
      _ => false,
    };
  }

  bool inflict(Status status, {bool reflect = true}) {
    if (!canInflict(status)) return false;
    m.status = status;
    if (status == Status.sleep) m.sleepTurns = 1 + turn.random.nextInt(4);
    side.toxic = 1;
    turn.log('${m.name} · ${status.label}');
    if (reflect &&
        ability == Ability.synchronize &&
        (status.poisoned ||
            status == Status.paralysis ||
            status == Status.burn)) {
      other.inflict(status, reflect: false);
    }
    return true;
  }

  bool change(Stage stat, int delta, {bool self = false}) {
    if (!self &&
        delta < 0 &&
        (side.team.has(Effect.mist) ||
            !other.ignores &&
                (ability == Ability.clearBody ||
                    ability == Ability.whiteSmoke ||
                    ability == Ability.keenEye && stat == Stage.accuracy ||
                    ability == Ability.hyperCutter && stat == Stage.attack))) {
      return false;
    }
    final old = side.stages[stat.index];
    final next = (old + delta).clamp(-6, 6);
    if (next == old) return false;
    side.stages[stat.index] = next;
    turn.log('${m.name} ${stat.label} ${next > old ? "+" : ""}${next - old}');
    return true;
  }

  bool ready(Move move) {
    String? reason;
    if (ability == Ability.truant && side.turns.isOdd) reason = tr('게으름');
    if (flinch && ability != Ability.innerFocus) {
      reason = tr('풀죽음');
      if (ability == Ability.steadfast) change(Stage.speed, 1, self: true);
    }
    if (m.status == Status.sleep) {
      if (m.sleepTurns <= 0) {
        m.cure();
        side.active[Effect.nightmare] = 0;
        turn.log(tr('{0} 기상', [m.name]));
      } else {
        m.sleepTurns = max(
          0,
          m.sleepTurns - (ability == Ability.earlyBird ? 2 : 1),
        );
        if (move.id != 173 && move.id != 214) reason = tr('잠듦');
      }
    }
    if (m.status == Status.freeze) {
      if (move.thaws || turn.roll(20)) {
        m.cure();
        turn.log(tr('{0} 해동', [m.name]));
      } else {
        reason = Status.freeze.label;
      }
    }
    if (reason == null && has(Effect.confusion) && turn.roll(50)) {
      final n =
          (2 * m.level ~/ 5 + 2) *
              40 *
              stat(Stat.attack) ~/
              stat(Stat.defense) ~/
              50 +
          2;
      reason = tr('혼란 −{0}', [hurt(n)]);
    }
    if (reason == null && has(Effect.infatuation) && turn.roll(50)) {
      reason = tr('헤롱헤롱');
    }
    if (reason == null && m.status == Status.paralysis && turn.roll(25)) {
      reason = tr('마비');
    }
    if (reason != null) turn.note('${m.name} $reason');
    return reason == null;
  }

  bool confuse() {
    if (ability == Ability.ownTempo ||
        has(Effect.confusion) ||
        side.team.has(Effect.safeguard)) {
      return false;
    }
    side.active[Effect.confusion] = 2 + turn.random.nextInt(4);
    turn.log(tr('{0} 혼란', [m.name]));
    return true;
  }

  void secondary(Move move) {
    final twice = ability == Ability.sereneGrace ? 2 : 1;
    final blocked = defender == Ability.shieldDust;
    if (!blocked && move.chance > 0 && turn.roll(move.chance * twice)) {
      if (move.id == 161) {
        other.inflict(
          [Status.burn, Status.freeze, Status.paralysis][turn.random.nextInt(
            3,
          )],
        );
      } else if (move.ailment >= 1 && move.ailment <= 5) {
        other.inflict(
          move.id == 305 ? Status.toxic : Status.values[move.ailment],
        );
      } else if (move.ailment == 6) {
        other.confuse();
      } else if (move.ailment == 8) {
        other.side.active[Effect.bound] = 2 + turn.random.nextInt(4);
      }
    }
    if (!blocked && !other.acted && turn.roll(move.flinch * twice)) {
      other.flinch = true;
    }
    if ((!blocked || move.boostsUser) && turn.roll(move.statChance * twice)) {
      for (final e in move.changes.entries) {
        (move.boostsUser ? this : other).change(
          e.key,
          e.value,
          self: move.boostsUser,
        );
      }
    }
  }

  void contact() {
    switch (other.ability) {
      case Ability.roughSkin:
        hurt(max(1, m.maxHp ~/ 8), indirect: true);
      case Ability.aftermath:
        if (!other.alive && ability != Ability.damp) {
          hurt(max(1, m.maxHp ~/ 4), indirect: true);
        }
      case Ability.static:
        if (turn.roll(30)) inflict(Status.paralysis);
      case Ability.poisonPoint:
        if (turn.roll(30)) inflict(Status.poison);
      case Ability.flameBody:
        if (turn.roll(30)) inflict(Status.burn);
      case Ability.effectSpore:
        if (turn.roll(30)) {
          inflict(
            [Status.sleep, Status.poison, Status.paralysis][turn.random.nextInt(
              3,
            )],
          );
        }
      case Ability.cuteCharm:
        if (canAttract && turn.roll(30)) side.active[Effect.infatuation] = -1;
      default:
        break;
    }
  }

  bool get canAttract =>
      ability != Ability.oblivious &&
      m.female != null &&
      other.m.female != null &&
      m.female != other.m.female;
  void endTurn() {
    final a = side.active, team = side.team;
    final rain = turn.weather == Weather.rain;
    void lose(String reason, int divisor) {
      if (!alive) return;
      final n = hurt(max(1, m.maxHp ~/ divisor), indirect: true);
      if (n != 0) turn.log('${m.name} $reason −$n');
    }

    if (turn.weather == Weather.sand &&
        !isType('바위') &&
        !isType('강철') &&
        !isType('땅') &&
        ability != Ability.sandVeil) {
      lose(tr('모래바람'), 16);
    }
    if (turn.weather == Weather.hail &&
        !isType('얼음') &&
        ability != Ability.snowCloak &&
        ability != Ability.iceBody) {
      lose(tr('싸라기눈'), 16);
    }
    if (turn.weather == Weather.sun &&
        (ability == Ability.solarPower || ability == Ability.drySkin)) {
      lose(ability!.displayName, 8);
    }
    if (rain && ability == Ability.rainDish ||
        turn.weather == Weather.hail && ability == Ability.iceBody) {
      heal(max(1, m.maxHp ~/ 16));
    }
    if (rain && ability == Ability.drySkin) heal(max(1, m.maxHp ~/ 8));
    if (rain && ability == Ability.hydration ||
        ability == Ability.shedSkin && turn.random.nextInt(3) == 0) {
      m.cure();
    }
    if (team[Effect.wish] == 1) heal(max(1, m.maxHp ~/ 2));
    if (team[Effect.delayed] == 1) {
      turn.note(tr('{0} 예고 공격 −{1}', [m.name, hurt(side.delayedDamage)]));
      side.delayedDamage = 0;
    }
    if (has(Effect.ingrain)) heal(max(1, m.maxHp ~/ 16));
    if (has(Effect.aquaRing)) heal(max(1, m.maxHp ~/ 16));
    if (held == HeldItem.leftovers) {
      final amount = heal(max(1, m.maxHp ~/ 16));
      if (amount > 0) turn.log(tr('{0} 먹다남은음식 +{1}', [m.name, amount]));
    }
    if (has(Effect.seed)) {
      final n = hurt(max(1, m.maxHp ~/ 8), indirect: true);
      if (ability == Ability.liquidOoze) {
        other.hurt(n, indirect: true);
      } else {
        other.heal(n);
      }
      turn.log(tr('씨뿌리기 −{0}', [n]));
    }
    if (m.status.poisoned && ability == Ability.poisonHeal) {
      heal(max(1, m.maxHp ~/ 8));
    } else if (m.status == Status.toxic) {
      final n = hurt(max(1, m.maxHp * side.toxic ~/ 16), indirect: true);
      side.toxic = min(15, side.toxic + 1);
      turn.log(tr('{0} 맹독 −{1}', [m.name, n]));
    } else if (m.status == Status.poison || m.status == Status.burn) {
      lose(
        m.status.label,
        ability == Ability.heatproof && m.status == Status.burn ? 16 : 8,
      );
    }
    if (has(Effect.curse)) lose(tr('저주'), 4);
    if (has(Effect.bound)) lose(tr('조이기'), 16);
    if (m.status == Status.sleep) {
      if (has(Effect.nightmare)) lose(tr('악몽'), 4);
      if (other.ability == Ability.badDreams) lose(tr('나이트메어'), 8);
    }
    if (a[Effect.yawn] == 1) inflict(Status.sleep);
    if (a[Effect.perish] == 1) hurt(m.hp);
    if (alive && ability == Ability.speedBoost) {
      change(Stage.speed, 1, self: true);
    }
    side.turns++;
    a.tick();
    team.tick();
  }
}

extension _Support on _Actor {
  void consumeStock() {
    if (side.stock > 0) {
      change(Stage.defense, -side.stock, self: true);
      change(Stage.spDefense, -side.stock, self: true);
      side.stock = 0;
    }
  }

  bool switchNext({bool pass = false}) {
    if (!player) {
      if (game._match?._bench.isNotEmpty != true) return false;
      turn.replaceFoe(0, pass: pass);
      acted = true;
      return true;
    }
    final next = game.combatSlots
        .where((i) => i != game.active && game.party[i].hp > 0)
        .firstOrNull;
    if (next == null) return false;
    turn.replace(next, pass: pass);
    acted = true;
    return true;
  }

  void support(Move move, {required bool called}) {
    final id = move.id;
    bool success = true;
    final a = side.active, b = other.side.active;
    if (move.weather != null) {
      field.weather = move.weather!;
      field.weatherTurns = 5;
    } else if (move.fieldEffect != null) {
      final e = move.fieldEffect!;
      if (const {Effect.spikes, Effect.toxicSpikes, Effect.rocks}.contains(e)) {
        other.side.team[e] = -1;
      } else if (const {
        Effect.room,
        Effect.gravity,
        Effect.water,
        Effect.mud,
      }.contains(e)) {
        field.global[e] = e == Effect.room && field.global.has(e) ? 0 : 5;
      } else {
        side.team[e] = switch (e) {
          Effect.tailwind => 3,
          Effect.wish => 2,
          _ => 5,
        };
      }
    } else if (move.protective) {
      success = turn.random.nextInt(1 << side.chain) == 0;
      if (id == 203) {
        endure = success;
      } else {
        protect = success;
      }
    } else if (move.healing > 0) {
      final hp = m.maxHp;
      final amount = switch (id) {
        234 || 235 || 236 =>
          turn.weather == Weather.clear
              ? hp ~/ 2
              : turn.weather == Weather.sun
              ? hp * 2 ~/ 3
              : hp ~/ 4,
        256 => switch (side.stock) {
          0 => 0,
          1 => hp ~/ 4,
          2 => hp ~/ 2,
          _ => hp,
        },
        _ => hp * move.healing ~/ 100,
      };
      final restored = heal(amount);
      if (id == 256) consumeStock();
      turn.note('${move.name} +$restored');
      return;
    } else if (move.ailment >= 1 && move.ailment <= 5) {
      success = other.inflict(
        id == 92 ? Status.toxic : Status.values[move.ailment],
      );
    } else if (move.changes.isNotEmpty) {
      if (id == 254 && side.stock >= 3) {
        turn.note(tr('비축 실패'));
        return;
      }
      success = false;
      for (final e in move.changes.entries) {
        if ((move.targetsSelf ? this : other).change(
          e.key,
          e.value,
          self: move.targetsSelf,
        )) {
          success = true;
        }
      }
      if (id == 254) {
        side.stock++;
        success = true;
      }
      if (id == 111) a[Effect.curled] = -1;
      if (id == 268) a[Effect.charge] = 2;
      if (id == 262) hurt(m.hp);
      if (move.ailment == 6 && other.confuse()) success = true;
    } else if (move.ailment == 6) {
      success = other.confuse();
    } else {
      switch (id) {
        case 18 || 46:
          success =
              other.ability != Ability.suctionCups &&
              !other.has(Effect.ingrain);
          if (success && !game.gym) {
            turn.escaped = true;
          } else if (success) {
            success = other.switchNext();
          }
        case 50:
          success = other.side.lastMove != 0;
          if (success) {
            b[Effect.disable] = 4;
            other.side.disabled = other.side.lastMove;
          }
        case 73:
          success = !other.isType('풀') && !other.has(Effect.seed);
          if (success) b[Effect.seed] = -1;
        case 100:
          success = !game.gym && canLeave;
          turn.escaped = success;
        case 114:
          for (final s in [side, other.side]) {
            s.stages.fillRange(0, s.stages.length, 0);
          }
        case 116:
          a[Effect.focus] = -1;
        case 156:
          success =
              m.damage > 0 &&
              ability != Ability.insomnia &&
              ability != Ability.vitalSpirit;
          if (success) {
            heal(m.maxHp);
            m.status = Status.sleep;
            m.sleepTurns = 2;
          }
        case 160:
          side.type = m.moves[0].typeFor(m);
        case 164:
          final price = max(1, m.maxHp ~/ 4);
          success = m.hp > price && side.substitute == 0;
          if (success) side.substitute = hurt(price);
        case 169 || 212 || 335:
          b[Effect.trapped] = -1;
        case 170 || 199:
          a[Effect.lock] = 2;
        case 171:
          success = other.m.status == Status.sleep;
          if (success) b[Effect.nightmare] = -1;
        case 174:
          if (isType('고스트')) {
            hurt(max(1, m.maxHp ~/ 2));
            b[Effect.curse] = -1;
          } else {
            change(Stage.speed, -1, self: true);
            change(Stage.attack, 1, self: true);
            change(Stage.defense, 1, self: true);
          }
        case 176:
          final last = moveDex[other.side.lastMove];
          final type = last == null
              ? null
              : typeChart[last.type]?.entries
                    .where((e) => e.value < 1)
                    .firstOrNull
                    ?.key;
          success = type != null;
          if (success) side.type = type;
        case 180:
          final last = other.side.lastMove;
          success = other.m.moves.knows(last);
          if (success) {
            other.m.moves._pp[last] = max(0, other.m.moves.pp(last) - 4);
          }
        case 187:
          final cost = max(1, m.maxHp ~/ 2);
          success = m.hp > cost && change(Stage.attack, 12, self: true);
          if (success) hurt(cost);
        case 193 || 316:
          b[Effect.foresight] = -1;
        case 194:
          a[Effect.destiny] = -1;
        case 195:
          if (ability != Ability.soundproof) a[Effect.perish] = 4;
          if (other.ability != Ability.soundproof) b[Effect.perish] = 4;
        case 213:
          success = other.canAttract;
          if (success) b[Effect.infatuation] = -1;
        case 215 || 312:
          for (final p in player ? game.combatTeam : game.opposingTeam) {
            p.cure();
          }
        case 220:
          final avg = (m.hp + other.m.hp) ~/ 2;
          m.damage = max(0, m.maxHp - avg);
          other.m.damage = max(0, other.m.maxHp - avg);
        case 226:
          success = switchNext(pass: true);
        case 227:
          success = other.side.lastMove != 0;
          if (success) b[Effect.encore] = 3;
        case 244:
          side.stages.setAll(0, other.side.stages);
        case 259:
          b[Effect.torment] = -1;
        case 269:
          b[Effect.taunt] = 3;
        case 272:
          side.copied = other.ability;
        case 275:
          a[Effect.ingrain] = -1;
        case 277:
          reflected = true;
        case 281:
          success = other.canInflict(Status.sleep);
          if (success) b[Effect.yawn] = 2;
        case 286:
          a[Effect.imprison] = -1;
        case 287:
          m.cure();
        case 288:
          a[Effect.grudge] = -1;
        case 289:
          snatch = true;
        case 293:
          side.type = weatherType ?? '노말';
        case 357:
          b[Effect.miracle] = -1;
        case 361 || 461:
          if (player && game.combatTeam.any((p) => p != m && p.hp > 0)) {
            hurt(m.hp);
            switchNext();
            m.cure();
            heal(m.maxHp);
            if (id == 461) m.moves._heal();
          } else {
            success = false;
          }
        case 367:
          final stages = Stage.values.where((s) => stage(s) < 6).toList();
          success =
              stages.isNotEmpty &&
              change(stages[turn.random.nextInt(stages.length)], 2, self: true);
        case 375:
          success = other.inflict(m.status, reflect: false);
          if (success) m.cure();
        case 377:
          b[Effect.healBlock] = 5;
        case 379:
          a[Effect.powerTrick] = has(Effect.powerTrick) ? 0 : -1;
        case 380:
          b[Effect.suppression] = -1;
        case 384 || 385 || 391:
          for (final s in Stage.values) {
            if (id == 384 && s != Stage.attack && s != Stage.spAttack ||
                id == 385 && s != Stage.defense && s != Stage.spDefense) {
              continue;
            }
            final n = side.stages[s.index];
            side.stages[s.index] = other.side.stages[s.index];
            other.side.stages[s.index] = n;
          }
        case 388:
          other.side.copied = Ability.insomnia;
          if (other.m.status == Status.sleep) other.m.cure();
        case 392:
          a[Effect.aquaRing] = -1;
        case 393:
          a[Effect.magnetRise] = 5;
        case 144:
          side.type = other.types.join(' · ');
          side.copied = other.ability;
          side.stages.setAll(0, other.side.stages);
        case 102 || 118 || 119 || 166 || 214 || 267 || 274 || 382 || 383:
          if (called) {
            success = false;
            break;
          }
          final candidates = switch (id) {
            118 => moveDex.values.where(
              (v) => v.damaging && !v.requiresItem && !v.charge,
            ),
            214 => m.moves.equipped.where((v) => v.id != id && v.id != 156),
            267 => [moveDex[89]!],
            274 =>
              game.combatTeam
                  .where((p) => p != m && player)
                  .expand((p) => p.moves.equipped),
            382 => [
              if (!other.acted && other.chosen?.damaging == true) other.chosen!,
            ],
            _ => [if (other.side.lastMove != 0) moveDex[other.side.lastMove]!],
          };
          final list = candidates
              .where((v) => v.id != id && v.id != 117)
              .toList();
          if (list.isNotEmpty) {
            perform(list[turn.random.nextInt(list.length)], called: true);
            return;
          }
          success = false;
        case 150:
          turn.note(tr('튀어오르기 · 효과 없음'));
          return;
        default:
          success = false;
      }
    }
    turn.note(success ? move.name : tr('{0} 실패', [move.name]));
  }
}
