import 'dart:convert';
import 'dart:math';

import 'catalog.dart';

const speciesCount = 493;
const regions = ['관동', '성도', '호연', '신오'];
const areas = ['들판', '숲길', '강가', '동굴', '호수', '협곡', '능선', '유적', '정상'];
const boundaries = [1, 152, 252, 387, 494];
const prices = [25, 60, 100];
const ballNames = ['몬스터볼', '슈퍼볼', '하이퍼볼'];
const moves = ['돌진', '살짝 치기', '별빛탄', '응급 처치'];
const maxPp = [35, 25, 15, 5];
String number(int n) => n.toString().padLeft(3, '0');
String clockText(int seconds) =>
    '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';
int nowSeconds() => DateTime.now().millisecondsSinceEpoch ~/ 1000;

String speciesName(int id) => catalog[id].name;
double battleSize(int id) => catalog[id].size;
int regionOf(int id) => boundaries.indexWhere((n) => n > id) - 1;
int rankOf(int id) => catalog[id].rank;
List<int> specials(int region) => [
  for (var i = boundaries[region]; i < boundaries[region + 1]; i++)
    if (rankOf(i) > 0) i,
];
List<int> pool(int region, int area) => [
  for (
    int i = boundaries[region] + area;
    i < boundaries[region + 1];
    i += areas.length
  )
    if (rankOf(i) == 0) i,
];

class Member {
  Member(this.id, this.shiny, this.xp, this.iv) : pp = [...maxPp];
  factory Member.roll(int id, Random rng, {int level = 1, bool wild = true}) =>
      Member(
        id,
        wild && rng.nextInt(256) == 0,
        (level - 1) * levelCost,
        List.generate(6, (_) => rng.nextInt(32)),
      );
  static const levelCost = 168 * 3600 * 2 ~/ 99;
  int id, xp;
  final bool shiny;
  final List<int> iv;
  List<int> pp;
  int damage = 0, bond = 0, effort = 0;
  int get level => min(100, 1 + xp ~/ levelCost);
  int get maxHp => 32 + level * 3 + iv[0] ~/ 4;
  int get hp => max(0, maxHp - damage);
  bool get hurt =>
      damage > 0 || List.generate(4, (i) => pp[i] != maxPp[i]).any((v) => v);
  void heal() {
    damage = 0;
    pp = [...maxPp];
  }

  String get name => '${shiny ? "☆ " : ""}${speciesName(id)}';
  int? get next => catalog[id].next;
  int get requiredLevel => catalog[id].level;
  Map<String, dynamic> toJson() => {
    'id': id,
    'shiny': shiny,
    'xp': xp,
    'iv': iv,
    'damage': damage,
    'pp': pp,
    'bond': bond,
    'effort': effort,
  };
  Member.read(Map<String, dynamic> m)
    : id = m['id'],
      shiny = m['shiny'],
      xp = m['xp'],
      iv = List<int>.from(m['iv']),
      pp = List<int>.from(m['pp']),
      damage = m['damage'],
      bond = m['bond'],
      effort = m['effort'];
}

class Game {
  Game(this.last, {Random? random}) : rng = random ?? Random();
  final Random rng;
  int last,
      region = 0,
      area = 0,
      points = 0,
      tickets = 0,
      ticketTime = 0,
      pointTime = 0;
  int focus = 1500, sessions = 0, active = 0, turn = 1;
  int focusMinutes = 25, totalMinutes = 0;
  final focusDays = <int, int>{};

  // Use a local calendar date, independent of daylight-saving day lengths.
  static int dayNumber(int time) {
    final d = DateTime.fromMillisecondsSinceEpoch(time * 1000);
    return DateTime.utc(
      d.year,
      d.month,
      d.day,
    ).difference(DateTime.utc(1970)).inDays;
  }

  int get today => dayNumber(last);
  int get streak {
    int day = today;
    if (!focusDays.containsKey(day)) day--;
    int count = 0;
    while (focusDays.containsKey(day - count)) {
      count++;
    }
    return count;
  }

  void resetFocus() {
    focus = focusMinutes * 60;
    focusing = false;
  }

  void adjustFocus(int delta) {
    if (focusing || focus != focusMinutes * 60) return;
    focusMinutes = (focusMinutes + delta).clamp(5, 120);
    resetFocus();
  }

  bool exploring = true,
      focusing = false,
      free = true,
      gym = false,
      special = false;
  String message = '';
  List<int> badges = [0, 0, 0, 0], balls = [5, 0, 0];
  List<Member> party = [], box = [];
  Member? enemy;
  final seen = <int>{},
      caught = <int>{},
      seenShiny = <int>{},
      caughtShiny = <int>{};
  final retries = <int, int>{};
  final fixed = <int, Member>{};
  final completed = <int>{};
  bool get playing => party.isNotEmpty;
  bool get wiped => party.every((m) => m.hp == 0);
  int get fee => wiped && points < 20 ? 0 : 20;
  bool get canHeal =>
      enemy == null && party.any((m) => m.hurt) && points >= fee;
  bool get canMeet => enemy == null && !wiped && (free || tickets > 0);
  void register(Member m, {bool owned = false}) {
    seen.add(m.id);
    if (m.shiny) seenShiny.add(m.id);
    if (owned) {
      caught.add(m.id);
      if (m.shiny) caughtShiny.add(m.id);
    }
  }

  void start(int where, int choice) {
    if (playing) return;
    region = where;
    final m = Member.roll(boundaries[where] + choice * 3, rng, wild: false);
    party.add(m);
    register(m, owned: true);
  }

  void tick(int now) {
    final previous = last;
    final seconds = (now - last).clamp(0, 28800);
    if (now <= last) return;
    last = now;
    if (!playing || !exploring) return;
    pointTime += seconds;
    points += 10 * (pointTime ~/ 300);
    pointTime %= 300;
    ticketTime += seconds;
    tickets = min(20, tickets + ticketTime ~/ 1200);
    ticketTime = tickets == 20 ? 0 : ticketTime % 1200;
    for (int i = 0; i < party.length; i++) {
      final m = party[i], gain = seconds * (i == 0 ? 3 : 2);
      final fainted = m.hp == 0;
      m.xp = min(99 * Member.levelCost, m.xp + gain);
      if (fainted) m.damage = m.maxHp;
      m.bond += gain;
    }
    if (focusing) {
      focus -= seconds;
      if (focus <= 0) {
        sessions++;
        totalMinutes += focusMinutes;
        final day = dayNumber(previous + seconds + focus);
        focusDays[day] = (focusDays[day] ?? 0) + focusMinutes;
        points += focusMinutes * 3;
        resetFocus();
      }
    }
  }

  void buy(int index) {
    if (points < prices[index]) return;
    points -= prices[index];
    balls[index]++;
  }

  void heal() {
    if (!canHeal) return;
    points -= fee;
    for (final m in party) {
      m.heal();
    }
  }

  void partner(int index) {
    if (enemy == null) party.insert(0, party.removeAt(index));
  }

  void swap(int slot, int stored) {
    if (enemy != null) return;
    final old = party[slot];
    party[slot] = box[stored];
    box[stored] = old;
  }

  void evolve(Member m) {
    if (enemy != null ||
        m.next == null ||
        m.level < m.requiredLevel ||
        m.hp == 0) {
      return;
    }
    m.id = m.next!;
    register(m, owned: true);
  }

  int specialCost(int id) => fixed.containsKey(id)
      ? 0
      : rankOf(id) == 2
      ? 5
      : 0;
  bool unlocked(int id) =>
      regionOf(id) == region &&
      rankOf(id) > 0 &&
      badges[region] == 8 &&
      (rankOf(id) == 1 ||
          caught.where((n) => regionOf(n) == region && rankOf(n) == 1).length >=
              3);
  bool canChallenge(int id) =>
      unlocked(id) &&
      !completed.contains(id) &&
      (retries[id] ?? 0) <= last &&
      tickets >= specialCost(id) &&
      !wiped &&
      enemy == null;
  void encounter({bool trainer = false, int? target}) {
    if (enemy != null || wiped) return;
    final list = pool(region, area);
    if (target != null) {
      if (!canChallenge(target)) return;
      tickets -= specialCost(target);
      enemy = fixed.putIfAbsent(
        target,
        () => Member.roll(target, rng, level: rankOf(target) == 1 ? 65 : 80),
      )..heal();
    } else if (trainer) {
      final stage = badges[region];
      if (stage >= 8) return;
      enemy = Member.roll(
        pool(region, stage).last,
        rng,
        level: 3 + stage * 9,
        wild: false,
      );
    } else {
      if (!canMeet) return;
      if (free) {
        free = false;
      } else {
        tickets--;
      }
      final rare = area >= 6 && rng.nextInt(200) == 0;
      final eligible = rare
          ? specials(region).where((id) => rankOf(id) == 1).toList()
          : list;
      final id = eligible[rng.nextInt(eligible.length)];
      enemy = Member.roll(
        id,
        rng,
        level: rare ? 65 : 1 + area * 8 + rng.nextInt(3),
      );
    }
    turn = 1;
    gym = trainer;
    special = target != null;
    active = party.indexWhere((m) => m.hp > 0);
    register(enemy!);
    message = trainer ? '관장에게 도전했어!' : '야생 ${enemy!.name} 등장!';
  }

  void finish(String text, {bool captured = false}) {
    final foe = enemy!;
    if (special) {
      if (captured) {
        completed.add(foe.id);
        fixed.remove(foe.id);
        retries.remove(foe.id);
      } else {
        retries[foe.id] = last + 3600 * (rankOf(foe.id) == 1 ? 24 : 72);
      }
    }
    enemy = null;
    special = gym = false;
    active = 0;
    message = text;
  }

  void run() {
    if (enemy != null) finish('배틀을 종료했어.');
  }

  void counter(String text) {
    turn++;
    final m = party[active];
    final hit = 4 + enemy!.level + rng.nextInt(4);
    m.damage = min(m.maxHp, m.damage + hit);
    message = '$text  ·  HP −$hit';
    if (m.hp == 0) {
      if (wiped) {
        finish('모두 지쳤어. 센터에서 치료해 줘.');
        return;
      }
      active = party.indexWhere((v) => v.hp > 0);
      message = '${party[active].name} 출전!';
    }
  }

  void attack(int index) {
    if (enemy == null) return;
    final m = party[active], foe = enemy!;
    if (m.pp[index] <= 0) {
      if (m.pp.any((p) => p > 0)) return;
      index = 0;
    } else {
      m.pp[index]--;
    }
    if (index == 3) {
      m.damage = max(0, m.damage - m.maxHp ~/ 2);
      counter('체력 회복');
      return;
    }
    final power = [8, 5, 13][index] + m.level + m.iv[1] ~/ 6 + m.effort ~/ 32;
    final hit = min(foe.hp - (index == 1 ? 1 : 0), power + rng.nextInt(5));
    foe.damage += hit;
    if (foe.hp > 0) {
      counter('${moves[index]} $hit 피해');
      return;
    }
    m.effort = min(252, m.effort + 2);
    m.xp = min(99 * Member.levelCost, m.xp + 360);
    if (gym) badges[region]++;
    finish(
      gym
          ? '${regions[region]} 배지 ${badges[region]}개 획득!'
          : '승리! ${m.name} 경험치 +360',
    );
  }

  double chance(int i) {
    final m = enemy!;
    final rate = [0.87, 0.18, 0.12][rankOf(m.id)];
    return min(1.0, rate * (1 - 2 * m.hp / (3 * m.maxHp)) * [1, 1.5, 2][i]);
  }

  void toss(int i) {
    if (enemy == null || gym || balls[i] <= 0) return;
    balls[i]--;
    if (rng.nextDouble() >= chance(i)) {
      counter('볼에서 나왔어!');
      return;
    }
    final m = enemy!;
    register(m, owned: true);
    final full = party.length >= 6;
    (full ? box : party).add(m);
    finish('${m.name} 포획! ${full ? "보관함" : "파티"}에 합류했어.', captured: true);
  }

  String encode() => jsonEncode({
    'version': 1,
    'last': last,
    'region': region,
    'area': area,
    'points': points,
    'tickets': tickets,
    'ticketTime': ticketTime,
    'pointTime': pointTime,
    'focus': focus,
    'sessions': sessions,
    'turn': turn,
    'focusMinutes': focusMinutes,
    'totalMinutes': totalMinutes,
    'focusDays': focusDays.map((k, v) => MapEntry('$k', v)),
    'active': active,
    'exploring': exploring,
    'focusing': focusing,
    'free': free,
    'gym': gym,
    'special': special,
    'message': message,
    'badges': badges,
    'balls': balls,
    'party': party,
    'box': box,
    'enemy': enemy,
    'seen': seen.toList(),
    'caught': caught.toList(),
    'seenShiny': seenShiny.toList(),
    'caughtShiny': caughtShiny.toList(),
    'retries': retries.map((k, v) => MapEntry('$k', v)),
    'fixed': fixed.values.toList(),
    'completed': completed.toList(),
  });
  factory Game.read(String text) {
    final m = jsonDecode(text) as Map<String, dynamic>;
    if (m['version'] != 1) throw const FormatException('지원하지 않는 저장 버전');
    List<int> ints(String key) => List<int>.from(m[key]);
    List<Member> members(String key) =>
        (m[key] as List).map((v) => Member.read(v)).toList();
    final g = Game(m['last'])
      ..region = m['region']
      ..area = m['area']
      ..points = m['points']
      ..tickets = m['tickets']
      ..ticketTime = m['ticketTime']
      ..pointTime = m['pointTime']
      ..focus = m['focus']
      ..sessions = m['sessions']
      ..turn = m['turn'] ?? 1
      ..focusMinutes = m['focusMinutes'] ?? 25
      ..totalMinutes = m['totalMinutes'] ?? (m['sessions'] as int) * 25
      ..active = m['active']
      ..exploring = m['exploring']
      ..focusing = m['focusing']
      ..free = m['free']
      ..gym = m['gym']
      ..special = m['special']
      ..message = m['message']
      ..badges = ints('badges')
      ..balls = ints('balls')
      ..party = members('party')
      ..box = members('box')
      ..enemy = m['enemy'] == null ? null : Member.read(m['enemy'])
      ..seen.addAll(ints('seen'))
      ..caught.addAll(ints('caught'))
      ..seenShiny.addAll(ints('seenShiny'))
      ..caughtShiny.addAll(ints('caughtShiny'))
      ..completed.addAll(ints('completed'));
    for (final e in (m['focusDays'] as Map? ?? {}).entries) {
      g.focusDays[int.parse(e.key)] = e.value;
    }
    for (final e in (m['retries'] as Map).entries) {
      g.retries[int.parse(e.key)] = e.value;
    }
    for (final v in members('fixed')) {
      g.fixed[v.id] = v;
    }
    return g;
  }
}
