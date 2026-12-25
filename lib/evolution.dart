part of 'game.dart';

typedef Requirement = ({String text, bool met});

enum EvolutionOrigin { exploration, battle }

typedef EvolutionOffer = ({
  EvolutionOrigin origin,
  Member member,
  List<Evolution> routes,
});

class Evolution {
  const Evolution(
    this.target, {
    this.level,
    this.item,
    this.friendship,
    this.beauty,
    this.area,
    this.companion,
    this.comparison,
    this.female,
    this.silcoon,
    this.move,
    this.learnAt,
    this.trade = false,
  });

  final int target;
  final int? level,
      item,
      friendship,
      beauty,
      area,
      companion,
      comparison,
      learnAt;
  final int? move;
  final bool? female, silcoon;
  final bool trade;

  // The dex can show these conditions before an individual is acquired.
  List<Requirement> requirements(
    Game game,
    Member? m, {
    String Function(int) displayName = speciesName,
  }) => [
    if (level != null)
      (text: 'Lv.$level 이상', met: m != null && m.level >= level!),
    if (female != null) (text: female! ? '암컷' : '수컷', met: m?.female == female),
    if (silcoon != null) (text: '개체별 고정 분기', met: m?.silcoon == silcoon),
    if (friendship != null)
      (
        text: m == null
            ? '친밀도 $friendship 이상'
            : '친밀도 ${m.friendship} / $friendship',
        met: m != null && m.friendship >= friendship!,
      ),
    if (beauty != null)
      (
        text: m == null ? '아름다움 $beauty 이상' : '아름다움 ${m.beauty} / $beauty',
        met: m != null && m.beauty >= beauty!,
      ),
    if (move != null)
      (
        text: '${moveDex[move]!.name} 장착 · Lv.$learnAt',
        met: m != null && m.moves.knows(move!),
      ),
    if (companion != null)
      (
        text: '${displayName(companion!)}와 같은 파티',
        met: game.party.any((p) => p.id == companion),
      ),
    if (comparison != null)
      (
        text: '공격 ${const {-1: "<", 0: "=", 1: ">"}[comparison]} 방어',
        met:
            m != null &&
            m.stat(Stat.attack).compareTo(m.stat(Stat.defense)) == comparison,
      ),
    if (area != null)
      (
        text: '신오 · ${habitats[3][area!].name} 탐험',
        met:
            (game.exploring || game.exploredHere) &&
            game.region == 3 &&
            game.area == area,
      ),
    if (item != null)
      (text: '${evolutionItems[item]!.name} ×1', met: game.stock(item!) > 0),
  ];
}

extension EvolutionMember on Member {
  int get friendship => min(255, bond ~/ 1800);
  int get beauty => min(255, beautySeconds ~/ 300);
  bool? get female {
    final rate = _femaleRates[id];
    return rate < 0 ? null : personality % 8 < rate;
  }

  bool get silcoon => personality ~/ 8 % 10 < 5;
  List<Evolution> get routes => evolutions[id] ?? const [];
}

extension EvolutionGame on Game {
  int stock(int item) => evolutionStock[item] ?? 0;

  bool get canAddShedinja => party.length < 6 && balls.first > 0;

  /// Describe the next step without picking a branch or offering a choice
  /// during an unfinished battle. Gym caps do not change permanent progress.
  String? nextEvolutionHint(Member m) {
    final routes = m.routes
        .where(
          (r) =>
              (r.female == null || m.female == r.female) &&
              (r.silcoon == null || m.silcoon == r.silcoon),
        )
        .toList();
    if (routes.isEmpty) return null;
    final ready = routes.where((r) => canEvolve(m, r)).toList();
    if (ready.length == 1) return '${speciesName(ready.single.target)} 진화 가능';
    if (ready.length > 1) return '진화 경로 ${ready.length}개 선택 가능';
    final level = routes.first.level;
    if (level != null &&
        routes.every((r) => r.level == level) &&
        m.permanentLevel < level) {
      final target = routes.length == 1
          ? '${speciesName(routes.first.target)} '
          : '';
      return '$target진화까지 ${level - m.permanentLevel}레벨';
    }
    if (enemy != null) return '배틀 종료 후 진화 조건 확인';
    if (m.hp == 0) return '센터 치료 후 진화 조건 확인';
    if (routes.length > 1) return '파티에서 진화 경로 ${routes.length}개 확인';
    final route = routes.single;
    final missing = route
        .requirements(this, m)
        .where((r) => !r.met)
        .firstOrNull;
    return missing == null
        ? null
        : '${speciesName(route.target)} 진화 · ${missing.text}';
  }

  bool canEvolve(Member m, Evolution route) =>
      enemy == null &&
      party.contains(m) &&
      m.hp > 0 &&
      m.routes.contains(route) &&
      route.requirements(this, m).every((r) => r.met);

  EvolutionOffer? get evolutionOffer =>
      enemy == null && !exploring && !hasResult ? _evolutionOffer : null;

  // Resolve just one member at a time. Evolving can consume a shared item,
  // open a second stage, or change a teammate's requirements.
  void _offerEvolution(EvolutionOrigin origin) {
    _evolutionOffer = null;
    if (enemy != null || exploring || hasResult) return;
    for (final m in party) {
      final ready = m.routes.where((route) => canEvolve(m, route)).toList();
      final first = ready.indexWhere(
        (r) => !m._deferredTargets.contains(r.target),
      );
      if (first < 0) continue;
      // Show the newly available route first, keeping earlier options selectable.
      if (first > 0) ready.insert(0, ready.removeAt(first));
      _evolutionOffer = (origin: origin, member: m, routes: ready);
      return;
    }
  }

  void postponeEvolution() {
    final offer = evolutionOffer;
    if (offer == null) return;
    offer.member._deferredTargets.addAll(offer.routes.map((r) => r.target));
    _offerEvolution(offer.origin);
  }

  bool evolve(Member m, {int? target, bool addShedinja = false}) {
    final route = target == null
        ? m.routes.singleOrNull
        : m.routes.where((e) => e.target == target).firstOrNull;
    if (route == null || !canEvolve(m, route)) return false;
    if (addShedinja && (route.target != 291 || !canAddShedinja)) return false;

    if (route.item case final item?) {
      evolutionStock[item] = stock(item) - 1;
    }
    if (addShedinja) {
      balls[0]--;
      final extra =
          Member(
              292,
              m.shiny,
              m.xp,
              [...m.iv],
              nature: m.nature,
              personality: m.personality,
            )
            ..bond = m.bond
            ..ev.setAll(0, m.ev);
      party.add(extra);
      register(extra, owned: true);
    }
    register(m, owned: true);
    m.id = route.target;
    m._deferredTargets.clear();
    final count = m.moves._pp.length;
    m.moves._levelUp(m.id, m.level);
    _lessons(
      m,
      evolutionOffer?.origin ?? EvolutionOrigin.exploration,
      m.moves._pp.keys.skip(count),
    );
    m.damage = min(m.damage, m.maxHp - 1);
    register(m, owned: true);
    if (evolutionOffer case final offer?) _offerEvolution(offer.origin);
    return true;
  }
}
