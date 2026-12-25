// Run from the project root with fvm dart run tools/balance.dart.
import 'dart:io';
import 'dart:math';

import 'package:pocket_time/game.dart';

const trials = 100;

double score(Member m, Move move, Member foe, double factor, int accuracy) {
  final stat = move.kind == MoveKind.physical ? Stat.attack : Stat.spAttack;
  final power =
      move.powerFor(m, foe) * m.stat(stat) * (move.sameType(m) ? 1.5 : 1);
  return power * factor * accuracy / (move.charge || move.recharge ? 2 : 1);
}

void playTurn(Game game) {
  if (game.lockedTurn) return game.continueTurn();
  if (game.needsStruggle) return game.useStruggle();
  final m = game.party[game.active];
  var best = -1.0;
  var choice = -1;
  for (final (slot, move) in m.moves.equipped.indexed) {
    if (!move.damaging || !game.canUse(move)) continue;
    final value = score(
      m,
      move,
      game.enemy!,
      game.matchup(move),
      game.hitChance(move),
    );
    if (value > best) {
      best = value;
      choice = slot;
    }
  }
  if (choice < 0) throw StateError('No usable attack');
  game.attack(choice);
}

List<int> pool(Gym gym) => {
  for (final area in habitats[gym.region].take(gym.stage + 1)) ...area.species,
  for (final region in habitats) ...region.first.species,
}.where((id) => rankOf(id) == 0).toList();

/// Compare a random legal party with a counter picked separately for each
/// announced rival. Only use the four starting moves at the simulated level.
List<int> counters(Gym gym, int level) {
  final available = pool(gym);
  final chosen = <int>[];
  for (final rival in gym.team) {
    final foe = rival.create();
    var best = -1.0;
    var pick = available.first;
    for (final id in available) {
      final m = Member(
        id,
        false,
        (level - 1) * Member.levelCost,
        List.filled(6, 15),
      );
      for (final move in m.moves.equipped) {
        if (!move.damaging ||
            move.requiresItem ||
            move.retaliation ||
            move.knockout) {
          continue;
        }
        final value = score(
          m,
          move,
          foe,
          move.effectiveness(m, foe),
          move.accuracy == 0 ? 100 : move.accuracy,
        );
        if (value > best) {
          pick = id;
          best = value;
        }
      }
    }
    available.remove(pick);
    chosen.add(pick);
  }
  return chosen;
}

({int wins, int median}) simulate(Gym gym, int level, {List<int>? plan}) {
  var wins = 0;
  final turns = <int>[];
  for (int attempt = 0; attempt < trials; attempt++) {
    final seed = 1000 * gym.id + attempt;
    final game = Game(0, random: Random(seed))
      ..region = gym.region
      ..badges[gym.region] = gym.stage;
    final ids = plan ?? (pool(gym)..shuffle(Random(seed + 32100)));
    for (final id in ids.take(gym.capacity)) {
      game.party.add(Member.roll(id, game.rng, level: level, wild: false));
    }
    if (!game.enterGym(gym, List.generate(gym.capacity, (i) => i))) {
      throw StateError(gym.name);
    }
    int count = 0;
    while (game.enemy != null && count < 250) {
      playTurn(game);
      count++;
    }
    if (game.enemy != null) {
      throw StateError('${gym.name} exceeded 250 turns at $seed');
    }
    if (game.gymResult!.outcome == GymOutcome.victory) wins++;
    turns.add(count);
  }
  turns.sort();
  return (wins: wins, median: turns[turns.length ~/ 2]);
}

void main() {
  final report = StringBuffer('''# 32개 체육관 모의전

`fvm dart run tools/balance.dart`로 재생성한다. 관장마다 조건별 $trials회, 총 ${gyms.length * trials * 3}회다. 한 칸은 승리 횟수와 턴 수 중앙값이다.

- 상대는 실제 관장전의 팀, 기술, 지닌 도구와 행동 규칙을 따른다. 양쪽 모두 최대 HP와 PP로 시작한다.
- 우리 팀은 해당 체육관까지 열린 현지 구역과 네 지방 첫 구역의 일반종에서 정원만큼 중복 없이 뽑는다. 개인값과 성격은 난수로 정한다. 노력치는 0이고 장비와 기술머신은 쓰지 않는다.
- 무작위 편성은 종을 균등 추첨한다. 대비 편성은 상대 출전 순으로 위력, 공격 능력치, 자속, 명중률, 타입 상성을 평가해 한 종씩 고른다. 마지막 열은 상한에서 고른 예시다.
- 내 팀은 레벨별 기본 기술 중 예상 공격 점수가 가장 높은 기술을 고른다. 직접 교체와 변화기 사용은 생략한다. 조건 간에 같은 난수 시드를 사용한다.
- 전투 성능을 비교하는 실험이다. 실제 유저 승률이나 해당 종을 수집하는 데 걸리는 시간은 측정하지 않는다.

| 지방 | 관장 | 최고 레벨 | 무작위 동레벨 | 대비 동레벨 | 대비 상한(+5) | 상한 편성 |
| --- | --- | ---: | ---: | ---: | ---: | --- |
''');
  int randomWins = 0, pickedWins = 0, cappedWins = 0;
  String result(({int wins, int median}) r) => '${r.wins}승 · ${r.median}턴';
  for (final gym in gyms) {
    final random = simulate(gym, gym.level);
    final picked = simulate(gym, gym.level, plan: counters(gym, gym.level));
    final team = counters(gym, gym.cap);
    final capped = simulate(gym, gym.cap, plan: team);
    randomWins += random.wins;
    pickedWins += picked.wins;
    cappedWins += capped.wins;
    report.writeln(
      '| ${regions[gym.region]} | ${gym.name} | ${gym.level} | ${result(random)} | ${result(picked)} | ${result(capped)} | ${team.map(speciesName).join(' · ')} |',
    );
  }
  report.writeln(
    '\n조건별 ${trials * gyms.length}전 중 무작위 동레벨 $randomWins승, 대비 동레벨 $pickedWins승, 대비 상한 $cappedWins승을 기록했다.',
  );
  report.writeln('''

## 첫 30분

각 스타팅으로 $trials번씩 첫 무료 조우를 시작한다. 첫 행동부터 몬스터볼을 던지고, 잡거나 기절하거나 5개를 다 쓰면 멈춘다. 전투가 남으면 도주한다. 첫 조우 이후 기본 25분 탐험을 한 번 시작하고 5분간 쉰다. 상점과 센터는 쓰지 않는다.

| 지방 | 파트너 | 포획 성공 | 전멸 | 평균 투구 수 | 30분 후 평균 포인트 | 조우권 |
| --- | --- | ---: | ---: | ---: | ---: | ---: |''');
  for (int region = 0; region < 4; region++) {
    for (int choice = 0; choice < 3; choice++) {
      int wins = 0, wipes = 0, throws = 0, points = 0;
      for (int i = 0; i < trials; i++) {
        final game = Game(0, random: Random(i))
          ..start(region, choice)
          ..encounter();
        while (game.enemy != null && game.balls[0] > 0 && !game.wiped) {
          if (game.lockedTurn) {
            game.continueTurn();
          } else {
            game.toss(0);
          }
        }
        if (game.enemy != null) game.run();
        if (game.party.length > 1) wins++;
        if (game.wiped) wipes++;
        throws += 5 - game.balls[0];
        game.startExploration();
        game.tick(1800);
        if (game.tickets != 1 ||
            game.ticketTime != 300 ||
            game.free ||
            game.sessions != 1 ||
            game.exploring ||
            game.points != 125) {
          throw StateError('Unexpected first exploration rewards');
        }
        points += game.points;
      }
      final name = speciesName(boundaries[region] + choice * 3);
      report.writeln(
        '| ${regions[region]} | $name | $wins | $wipes | ${(throws / trials).toStringAsFixed(2)} | ${points / trials} | 1 |',
      );
    }
  }
  File('docs/BALANCE.md').writeAsStringSync(report.toString());
  stdout.writeln('wins: $randomWins / $pickedWins / $cappedWins');
}
