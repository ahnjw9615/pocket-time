part of 'game.dart';

enum Status {
  healthy('정상'),
  paralysis('마비'),
  sleep('잠듦'),
  freeze('얼음'),
  burn('화상'),
  poison('독'),
  toxic('맹독');

  const Status(this._label);
  final String _label;
  String get label => tr(_label);
  bool get poisoned => this == poison || this == toxic;
}

enum Stage {
  attack('공격'),
  defense('방어'),
  spAttack('특공'),
  spDefense('특방'),
  speed('스피드'),
  accuracy('명중'),
  evasion('회피');

  const Stage(this._label);
  final String _label;
  String get label => tr(_label);
}

enum Weather {
  clear('맑음'),
  rain('비'),
  sun('쾌청'),
  sand('모래바람'),
  hail('싸라기눈');

  const Weather(this._label);
  final String _label;
  String get label => tr(_label);
}

enum Effect {
  reflect('리플렉터'),
  screen('빛의장막'),
  safeguard('신비의부적'),
  mist('흰안개'),
  tailwind('순풍'),
  lucky('주술'),
  wish('희망사항'),
  delayed('예고 공격'),
  spikes('압정'),
  toxicSpikes('독압정'),
  rocks('스텔스록'),
  room('트릭룸'),
  gravity('중력'),
  mud('흙놀이'),
  water('물놀이'),
  confusion('혼란'),
  infatuation('헤롱헤롱'),
  seed('씨뿌리기'),
  bound('조이기'),
  trapped('교체 불가'),
  yawn('졸음'),
  nightmare('악몽'),
  curse('저주'),
  perish('멸망의노래'),
  ingrain('뿌리박기'),
  aquaRing('아쿠아링'),
  magnetRise('전자부유'),
  focus('기충전'),
  charge('충전'),
  fire('타오르는불꽃'),
  foresight('꿰뚫어보기'),
  miracle('미라클아이'),
  taunt('도발'),
  torment('트집'),
  disable('사슬묶기'),
  encore('앵콜'),
  lock('록온'),
  healBlock('회복봉인'),
  recharge('반동'),
  suppression('위액'),
  destiny('길동무'),
  powerTrick('파워트릭'),
  grudge('원념'),
  imprison('봉인'),
  curled('웅크리기');

  const Effect(this._label);
  final String _label;
  String get label => tr(_label);
}

// Timed effects count the current turn. -1 means until withdrawal or battle end.
class Effects {
  final _values = <Effect, int>{};
  bool has(Effect e) => _values.containsKey(e);
  int operator [](Effect e) => _values[e] ?? 0;
  void operator []=(Effect e, int turns) {
    if (turns == 0) {
      _values.remove(e);
    } else {
      _values[e] = turns;
    }
  }

  void tick() {
    _values.updateAll((_, n) => n > 0 ? n - 1 : n);
    _values.removeWhere((_, n) => n == 0);
  }

  Iterable<String> get labels => _values.entries.map(
    (e) => e.value < 0 ? e.key.label : tr('{0} {1}턴', [e.key.label, e.value]),
  );
  Map<String, int> toJson() => {
    for (final e in _values.entries) e.key.name: e.value,
  };
  void read(Map data) {
    for (final e in data.entries) {
      this[Effect.values.byName(e.key)] = e.value;
    }
  }
}

class BattleSide {
  final team = Effects();
  int delayedDamage = 0;
  Effects active = Effects();
  final stages = List<int>.filled(Stage.values.length, 0);
  int turns = 0,
      toxic = 1,
      lastMove = 0,
      chain = 0,
      pending = 0,
      disabled = 0,
      stock = 0,
      substitute = 0,
      stored = 0,
      bide = 0;
  int rampage = 0;
  final used = <int>{};
  Ability? copied;
  String? type;

  void withdraw() {
    stages.fillRange(0, stages.length, 0);
    active = Effects();
    rampage = 0;
    used.clear();
    turns = lastMove = chain = pending = disabled = stock = substitute =
        stored = bide = 0;
    toxic = 1;
    copied = null;
    type = null;
  }

  Iterable<String> get labels sync* {
    for (final stat in Stage.values) {
      final n = stages[stat.index];
      if (n != 0) yield '${stat.label} ${n > 0 ? "+" : ""}$n';
    }
    if (pending != 0) yield tr('{0} 준비', [moveDex[pending]!.name]);
    if (substitute > 0) yield tr('대타 HP {0}', [substitute]);
    if (stock > 0) yield tr('비축 {0}', [stock]);
    yield* active.labels;
    yield* team.labels;
  }

  Map<String, dynamic> toJson() => {
    'team': team,
    'delayedDamage': delayedDamage,
    'rampage': rampage,
    'used': used.toList(),
    'active': active,
    'stages': stages,
    'turns': turns,
    'toxic': toxic,
    'last': lastMove,
    'chain': chain,
    'pending': pending,
    'disabled': disabled,
    'stock': stock,
    'substitute': substitute,
    'stored': stored,
    'bide': bide,
    'copied': copied?.name,
    'type': type,
  };
  void read(Map data) {
    team.read(data['team']);
    delayedDamage = data['delayedDamage'];
    rampage = data['rampage'];
    used.addAll(List<int>.from(data['used']));
    active.read(data['active']);
    final values = List<int>.from(data['stages']);
    if (values.length != stages.length || values.any((n) => n.abs() > 6)) {
      throw const FormatException('잘못된 배틀 능력 변화');
    }
    stages.setAll(0, values);
    turns = data['turns'];
    toxic = data['toxic'];
    lastMove = data['last'];
    chain = data['chain'];
    pending = data['pending'];
    disabled = data['disabled'];
    stock = data['stock'];
    substitute = data['substitute'];
    stored = data['stored'];
    bide = data['bide'];
    if (data['copied'] != null) copied = Ability.values.byName(data['copied']);
    type = data['type'];
    if (pending != 0 && !moveDex.containsKey(pending)) {
      throw const FormatException('알 수 없는 준비 기술');
    }
  }
}

class BattleField {
  BattleField(this.seed);
  int seed;
  final player = BattleSide(), opponent = BattleSide();
  final global = Effects();
  Weather weather = Weather.clear;
  int weatherTurns = 0;
  final log = <String>[];

  String get forecast => weatherTurns > 0
      ? tr('{0} {1}턴', [weather.label, weatherTurns])
      : weather.label;
  Map<String, dynamic> toJson() => {
    'seed': seed,
    'player': player,
    'opponent': opponent,
    'global': global,
    'weather': weather.name,
    'weatherTurns': weatherTurns,
    'log': log,
  };
  BattleField.read(Map data) : seed = data['seed'] {
    player.read(data['player']);
    opponent.read(data['opponent']);
    global.read(data['global']);
    weather = Weather.values.byName(data['weather']);
    weatherTurns = data['weatherTurns'];
    log.addAll(List<String>.from(data['log']));
  }
}
