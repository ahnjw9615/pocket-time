part of 'game.dart';

extension Battle on Game {
  int _damage(Member user, Member target, Move move) {
    final factor = move.effectiveness(user, target);
    if (factor == 0) return 0;
    final fixed = move.fixedDamage(user, target);
    if (fixed != null) return fixed;
    final special = move.kind == MoveKind.special;
    final offense = user.stat(special ? Stat.spAttack : Stat.attack);
    final defense = target.stat(special ? Stat.spDefense : Stat.defense);
    final power = move.powerFor(user, target);
    final base =
        (2 * user.level ~/ 5 + 2) * power * offense ~/ defense ~/ 50 + 2;
    final roll = base * (85 + rng.nextInt(16)) ~/ 100;
    final bonus = move.sameType(user) ? roll * 3 ~/ 2 : roll;
    return max(1, (bonus * factor).floor());
  }

  int _strike(Member user, Member target, Move move, {Support? guard}) {
    var damage = _damage(user, target, move);
    if (guard == Support.protect) damage = 0;
    if (guard == Support.soften && damage > 0) damage = max(1, damage ~/ 2);
    final hit = min(target.hp - (move.id == 206 ? 1 : 0), damage);
    target.damage += hit;
    if (move == struggle) {
      user.damage = min(user.maxHp, user.damage + max(1, user.maxHp ~/ 4));
    }
    return hit;
  }

  void attack(int index) {
    if (enemy == null) return;
    final set = party[active].moves;
    if (index < 0 || index >= set.length) return;
    final move = set[index];
    if (set._spend(move.id)) _use(move);
  }

  void useStruggle() {
    if (enemy != null && party[active].moves.needsStruggle) _use(struggle);
  }

  void _use(Move move) {
    final m = party[active], foe = enemy!;
    final support = move.support;
    if (support != null) {
      if (support == Support.recover) {
        m.damage = max(0, m.damage - max(1, m.maxHp ~/ 2));
      }
      counter(move.name, guard: support);
      return;
    }
    final hit = _strike(m, foe, move);
    if (foe.hp == 0) {
      _win();
    } else if (m.hp == 0) {
      turn++;
      _sendNext();
    } else {
      final outcome = move.effectiveness(m, foe) == 0 ? '무효' : '−$hit';
      counter('${move.name} $outcome');
    }
  }

  // For now the opponent uses its first remaining attack, in slot order.
  void counter(String text, {Support? guard}) {
    turn++;
    final m = party[active], foe = enemy!;
    final set = foe.moves;
    final move =
        set.equipped.where((v) => v.damaging && set.pp(v.id) > 0).firstOrNull ??
        struggle;
    if (move != struggle) set._spend(move.id);
    final hit = _strike(foe, m, move, guard: guard);
    final outcome = move.effectiveness(foe, m) == 0 ? '무효' : '−$hit';
    message = '$text  ·  ${move.name} $outcome';
    if (foe.hp == 0) {
      _win();
    } else if (m.hp == 0) {
      _sendNext();
    }
  }

  void _sendNext() {
    if (wiped) {
      finish('모두 지쳤어. 센터에서 치료해 줘.');
      return;
    }
    active = party.indexWhere((v) => v.hp > 0);
    if (gym) _gymParticipants.add(active);
    message = '${party[active].name} 출전!';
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
