part of 'main.dart';

extension _Screens on _ConsoleState {
  Widget shop() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      heading('아이템 상점', wallet(g.points)),
      gap(6),
      tile(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.shopping_bag_rounded, size: 18, color: mint),
                gap(6),
                label('볼 · 진화 도구'),
                const Spacer(),
                label('가격을 누르면 1개 구매', size: 11, color: muted),
              ],
            ),
            gap(11),
            for (int row = 0; row < 2; row++) ...[
              if (row != 0) gap(),
              Row(
                children: [
                  for (int i = row * 2; i < row * 2 + 2; i++) ...[
                    if (i.isOdd) gap(),
                    Expanded(
                      child: i == 3
                          ? click(
                              tile(
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        const Icon(
                                          Icons.auto_awesome,
                                          size: 24,
                                          color: gold,
                                        ),
                                        gap(6),
                                        label('진화 도구', size: 12),
                                      ],
                                    ),
                                    gap(8),
                                    label(
                                      '진화의 돌 · 통신케이블',
                                      size: 11,
                                      color: muted,
                                    ),
                                    gap(8),
                                    Container(
                                      height: 27,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: line,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: label('둘러보기  ›', size: 12),
                                    ),
                                  ],
                                ),
                                pad: 10,
                                color: raised,
                              ),
                              () => sub('tools'),
                            )
                          : tile(
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      BallIcon(i, size: 24),
                                      gap(6),
                                      Expanded(
                                        child: label(ballNames[i], size: 12),
                                      ),
                                      label(
                                        '×${g.balls[i]}',
                                        color: gold,
                                        size: 11,
                                      ),
                                    ],
                                  ),
                                  gap(8),
                                  label(
                                    ['기본 포획률', '포획률 1.5배', '포획률 2배'][i],
                                    size: 11,
                                    color: muted,
                                  ),
                                  gap(8),
                                  button(
                                    '${prices[i]} pt',
                                    g.points >= prices[i]
                                        ? () => act(() => g.buy(i))
                                        : null,
                                    primary: true,
                                    height: 27,
                                    icon: Icons.star_rounded,
                                  ),
                                ],
                              ),
                              pad: 10,
                              color: raised,
                            ),
                    ),
                  ],
                ],
              ),
            ],
          ],
        ),
        pad: 12,
      ),
      gap(9),
      Center(
        child: label(
          '탐험 5분마다 10 pt  ·  집중 ${g.focusMinutes}분 완료 시 +${g.focusMinutes * 3} pt',
          color: muted,
          size: 11,
        ),
      ),
      const Spacer(),
      button(g.enemy == null ? '배틀로' : '배틀 이어가기', () => go(4), height: 35),
    ],
  );
  Widget memberRow(
    Member m, {
    bool star = false,
    bool chosen = false,
    VoidCallback? tap,
  }) {
    final view = tile(
      Row(
        children: [
          SizedBox.square(
            dimension: 43,
            child: Center(
              child: Portrait(lib, m.id, 36, icon: true, shiny: m.shiny),
            ),
          ),
          gap(8),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  children: [
                    Flexible(child: label(m.name)),
                    gap(7),
                    label('Lv.${m.level}', size: 11, color: muted),
                    const Spacer(),
                    if (m.moves.hasNew) ...[
                      label('새 기술', size: 10, color: gold),
                      gap(5),
                    ],
                    if (star)
                      badge('★ 파트너', textColor: gold, size: 10)
                    else
                      types(catalog[m.id].types),
                  ],
                ),
                gap(5),
                Row(
                  children: [
                    Expanded(child: bar(m.hp / m.maxHp)),
                    if (m.status != Status.healthy) ...[
                      gap(6),
                      label(m.status.label, size: 10, color: gold),
                    ],
                    gap(9),
                    label('${m.hp} / ${m.maxHp}', size: 12),
                  ],
                ),
              ],
            ),
          ),
          gap(),
          if (tap != null)
            const Icon(Icons.chevron_right, size: 16, color: muted),
        ],
      ),
      pad: 5,
      stroke: chosen ? mint : Colors.transparent,
      gradient: chosen
          ? const LinearGradient(colors: [Color(0xff343769), Color(0xff272743)])
          : null,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: tap == null ? view : click(view, tap),
    );
  }

  Widget party() {
    if (page == 'moves') return moveManager(g.party[partySlot]);
    if (page == 'replaceMove') return movePicker(g.party[partySlot]);
    if (page == 'storage') return boxView();
    if (page == 'branches') return branches(g.party[partySlot]);
    if (page == 'evolve') return evolutionPreview(g.party[partySlot]);
    if (page == 'detail') return stats(g.party[partySlot]);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        heading(
          '내 파티   ${g.party.length} / 6',
          button(
            '보관함  ›',
            g.enemy == null ? () => sub('storage') : null,
            height: 29,
          ),
        ),
        gap(4),
        Expanded(
          child: ListView(
            children: [
              for (final (i, m) in g.party.indexed)
                memberRow(
                  m,
                  star: i == 0,
                  chosen: i == 0,
                  tap: () => refresh(() {
                    partySlot = i;
                    page = 'detail';
                  }),
                ),
              for (int i = g.party.length; i < 6; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: click(
                    tile(
                      SizedBox(
                        height: 43,
                        child: Center(
                          child: label('＋  야생 조우', color: muted, size: 12),
                        ),
                      ),
                      pad: 5,
                      color: ink,
                      stroke: line,
                    ),
                    () => go(4),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget center() {
    final hp = g.party.fold(0, (v, m) => v + m.hp);
    final max = g.party.fold(0, (v, m) => v + m.maxHp);
    final pp = g.party.fold(0, (n, m) => n + m.moves.remaining);
    final capacity = g.party.fold(0, (n, m) => n + m.moves.capacity);
    final patient = g.party.firstWhere(
      (m) => m.hurt,
      orElse: () => g.party.first,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            height: 190,
            child: Stack(
              alignment: Alignment.center,
              children: [
                const Positioned.fill(child: CustomPaint(painter: Clinic())),
                Positioned(
                  bottom: 55,
                  child: Portrait(
                    lib,
                    patient.id,
                    38,
                    shiny: patient.shiny,
                    onGround: true,
                  ),
                ),
              ],
            ),
          ),
        ),
        gap(10),
        Expanded(
          child: tile(
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.local_hospital_rounded,
                      size: 19,
                      color: coral,
                    ),
                    gap(6),
                    label('포켓몬 센터', size: 16),
                    const Spacer(),
                    wallet(g.points),
                  ],
                ),
                gap(7),
                label('파티 전체의 HP·PP와 상태 이상을 치료해.', size: 12, color: muted),
                const Spacer(),
                Row(
                  children: [
                    for (final (name, value, total, hue) in [
                      ('HP', hp, max, green),
                      ('PP', pp, capacity, blue),
                    ]) ...[
                      if (name == 'PP') gap(15),
                      Expanded(
                        child: Column(
                          children: [
                            Row(
                              children: [
                                label(name, color: muted, size: 11),
                                const Spacer(),
                                label('$value / $total', size: 12),
                              ],
                            ),
                            gap(6),
                            bar(value / total, color: hue, height: 6),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
                const Spacer(),
                button(
                  g.enemy != null
                      ? '배틀 중에는 치료할 수 없어'
                      : !g.party.any((m) => m.hurt)
                      ? '모두 건강해!'
                      : g.fee == 0
                      ? '무료 긴급 치료'
                      : !g.canHeal
                      ? '회복에 20 pt가 필요해'
                      : '회복하기  ·  20 pt',
                  g.canHeal ? () => act(g.heal) : null,
                  primary: true,
                  accent: const Color(0xffdf4052),
                ),
              ],
            ),
            pad: 14,
          ),
        ),
      ],
    );
  }

  Widget combatant(Member m, {required bool opponent}) {
    final diameter = battleSize(m.id);
    final side = opponent ? g.field.opponent : g.field.player;
    final trait = side.active.has(Effect.suppression)
        ? '특성 봉인'
        : (side.copied ?? m.ability).label;
    return tile(
      Row(
        children: [
          if (opponent)
            SizedBox(
              width: 100,
              height: 90,
              child: Stack(
                alignment: Alignment.center,
                clipBehavior: Clip.none,
                children: [
                  Portrait(lib, m.id, diameter, shiny: m.shiny),
                  if (m.shiny)
                    Positioned(
                      width: 152,
                      height: 110,
                      child: IgnorePointer(
                        child: CustomPaint(
                          painter: StarBurst(glint, diameter, compact: true),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          if (opponent) gap(8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  children: [
                    if (opponent) ...[
                      label(g.gym ? '관장' : '야생', color: muted, size: 11),
                      gap(5),
                    ],
                    Flexible(child: label(m.name, size: 14)),
                    gap(6),
                    label('Lv.${m.level}', size: 11, color: muted),
                    if (m.status != Status.healthy) ...[
                      gap(5),
                      label(m.status.label, size: 11, color: gold),
                    ],
                    if (!opponent) ...[
                      const Spacer(),
                      types(g.battleTypes(opponent)),
                    ],
                  ],
                ),
                gap(6),
                bar(m.hp / m.maxHp, height: 7),
                gap(5),
                Row(
                  children: [
                    label('HP', size: 10, color: muted),
                    gap(5),
                    label('${m.hp} / ${m.maxHp}', size: 11, color: muted),
                    const Spacer(),
                    if (opponent)
                      types(g.battleTypes(opponent))
                    else
                      label(
                        '$trait   ·   스피드 ${g.battleSpeed(false)}',
                        size: 11,
                        color: mint,
                      ),
                  ],
                ),
                if (opponent) ...[
                  gap(6),
                  label(
                    '$trait   ·   스피드 ${g.battleSpeed(true)}',
                    size: 11,
                    color: mint,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
      pad: opponent ? 6 : 10,
    );
  }

  Widget scene(int opponent, bool light) => Container(
    height: 196,
    decoration: BoxDecoration(
      border: Border.all(color: const Color(0xff667aab)),
      borderRadius: BorderRadius.circular(12),
    ),
    clipBehavior: Clip.antiAlias,
    child: CustomPaint(
      painter: const Meadow(),
      child: Stack(
        children: [
          Positioned(
            left: 0,
            right: 0,
            bottom: 57,
            child: Center(
              child: Portrait(
                lib,
                opponent,
                battleSize(opponent),
                shiny: light,
                onGround: true,
              ),
            ),
          ),
          if (light)
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: StarBurst(glint, battleSize(opponent)),
                ),
              ),
            ),
          Positioned(
            left: 9,
            top: 7,
            child: tile(
              label(speciesName(opponent), size: 13),
              pad: 7,
              color: const Color(0xda0d1330),
            ),
          ),
        ],
      ),
    ),
  );
  Widget battleInfo() {
    final field = g.field;
    Widget sideCard(Member m, BattleSide side, bool opponent) {
      final effects = [
        if (m.status != Status.healthy) m.status.label,
        ...side.labels,
      ];
      return tile(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                label(
                  opponent ? '상대' : '우리',
                  size: 11,
                  color: opponent ? coral : mint,
                ),
                gap(8),
                Expanded(child: label(m.name, size: 13)),
                label('스피드 ${g.battleSpeed(opponent)}', size: 11, color: muted),
              ],
            ),
            gap(7),
            Wrap(
              spacing: 6,
              runSpacing: 5,
              children: [
                badge(
                  side.active.has(Effect.suppression)
                      ? '특성 봉인'
                      : (side.copied ?? m.ability).label,
                  textColor: mint,
                ),
                for (final text in effects) badge(text, textColor: gold),
              ],
            ),
          ],
        ),
        pad: 10,
      );
    }

    return Column(
      children: [
        heading('배틀 상황', button('돌아가기', back, height: 29)),
        gap(),
        Expanded(
          child: ListView(
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 5,
                children: [
                  badge('턴 ${g.turn}', textColor: mint),
                  badge(field.forecast, textColor: gold),
                  for (final effect in field.global.labels) badge(effect),
                ],
              ),
              gap(10),
              sideCard(g.enemy!, field.opponent, true),
              gap(7),
              sideCard(g.party[g.active], field.player, false),
              gap(14),
              label(g.turn == 1 ? '등장 기록' : '지난 턴 기록', size: 13, color: mint),
              gap(6),
              tile(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final entry
                        in field.log.isEmpty ? [g.message] : field.log)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: label(entry, size: 12),
                      ),
                  ],
                ),
                pad: 9,
                color: ink,
                stroke: line,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget battle() {
    final foe = g.enemy;
    if (foe == null) {
      if (page == 'research') return research();
      if (page == 'special') {
        return Column(
          children: [
            heading('특별 조우', button('돌아가기', back, height: 29)),
            gap(),
            label('배지 8개 달성 후 전설 3종을 등록하면 환상 해금', size: 12, color: muted),
            gap(12),
            Expanded(
              child: ListView(
                children: [
                  for (final i in specials(g.region))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: tile(
                        Row(
                          children: [
                            if (g.unlocked(i) || g.seen.contains(i))
                              Portrait(lib, i, 36)
                            else
                              const Icon(
                                Icons.lock_outline_rounded,
                                color: muted,
                                size: 28,
                              ),
                            gap(),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  label(
                                    g.unlocked(i) || g.seen.contains(i)
                                        ? speciesName(i)
                                        : '???',
                                  ),
                                  label(
                                    rankOf(i) == 2 ? '환상' : '전설',
                                    color: gold,
                                    size: 12,
                                  ),
                                ],
                              ),
                            ),
                            button(
                              g.completed.contains(i)
                                  ? '완료'
                                  : !g.unlocked(i)
                                  ? '잠김'
                                  : (g.retries[i] ?? 0) > g.last
                                  ? '${((g.retries[i]! - g.last) / 60).ceil()}분 후'
                                  : g.specialCost(i) > 0
                                  ? '조우권 5장'
                                  : '무료 도전',
                              g.canChallenge(i)
                                  ? () => act(() {
                                      g.encounter(target: i);
                                      page = '';
                                    })
                                  : null,
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          heading(
            '${regions[g.region]}  ·  ${g.habitat.name}',
            badge('배지  ${g.badges[g.region]} / 8', textColor: gold),
          ),
          const Spacer(),
          const Center(
            child: Icon(Icons.catching_pokemon_rounded, size: 48, color: mint),
          ),
          gap(10),
          Center(
            child: label(
              g.wiped
                  ? '파티가 모두 지쳤어.'
                  : g.message.isEmpty
                  ? '야생 포켓몬을 만나러 가자!'
                  : g.message,
              size: 14,
            ),
          ),
          gap(8),
          Center(
            child: label(
              '조우권  ${g.tickets} / 20${g.tickets == 20
                  ? ""
                  : !g.exploring
                  ? "   ·   탐험 정지"
                  : "   ·   다음 ${clockText(1200 - g.ticketTime)}"}',
              size: 12,
              color: muted,
            ),
          ),
          gap(14),
          Center(
            child: SizedBox(
              width: 226,
              child: button(
                g.wiped
                    ? '센터로 이동'
                    : g.free
                    ? '첫 야생 조우  ·  무료'
                    : '야생 조우  ·  조우권 1장',
                g.wiped
                    ? () => go(5)
                    : g.canMeet
                    ? () => act(g.encounter)
                    : null,
                primary: true,
                accent: green,
              ),
            ),
          ),
          const Spacer(),
          tile(
            Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: button(
                        g.badges[g.region] == 8
                            ? '체육관 완료'
                            : '체육관  ·  ${g.badges[g.region] + 1}번째 관장',
                        g.wiped || g.badges[g.region] == 8
                            ? null
                            : () => act(() => g.encounter(trainer: true)),
                        height: 34,
                      ),
                    ),
                    gap(),
                    Expanded(
                      child: button(
                        '전설 · 환상 조우',
                        () => sub('special'),
                        height: 34,
                      ),
                    ),
                  ],
                ),
                gap(),
                Row(
                  children: [
                    Expanded(
                      child: button('지역 변경', () => go(0, 'map'), height: 32),
                    ),
                    gap(),
                    Expanded(
                      child: button('연구소', () => sub('research'), height: 32),
                    ),
                    gap(),
                    Expanded(child: button('센터', () => go(5), height: 32)),
                  ],
                ),
              ],
            ),
            pad: 9,
          ),
        ],
      );
    }
    if (page == 'battleInfo') return battleInfo();
    if (page == 'switch') {
      return Column(
        children: [
          heading('교체할 친구', button('돌아가기', back, height: 29)),
          gap(),
          Expanded(
            child: ListView(
              children: [
                for (final (i, m) in g.party.indexed)
                  memberRow(
                    m,
                    chosen: g.active == i,
                    tap: m.hp == 0 || i == g.active
                        ? null
                        : () => act(() {
                            g.switchTo(i);
                            page = '';
                          }),
                  ),
              ],
            ),
          ),
        ],
      );
    }
    final mine = g.party[g.active];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        combatant(foe, opponent: true),
        gap(7),
        combatant(mine, opponent: false),
        gap(7),
        tile(
          Row(
            children: [
              label('턴 ${g.turn}', size: 11, color: mint),
              gap(9),
              Expanded(
                child: click(
                  Align(
                    alignment: Alignment.centerLeft,
                    child: label(g.message, size: 12),
                  ),
                  () => sub('battleInfo'),
                  tip: g.message,
                ),
              ),
              if (page != 'balls' && g.needsStruggle)
                click(
                  label('발버둥', color: gold, size: 12),
                  () => act(g.useStruggle),
                  tip: '공격 기술이 없을 때 사용 · 무속성 위력 50 · 최대 HP의 ¼ 반동',
                ),
              gap(6),
              click(
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    label(
                      g.field.weather == Weather.clear
                          ? '상세'
                          : g.field.forecast,
                      size: 11,
                      color: mint,
                    ),
                    const Icon(
                      Icons.chevron_right_rounded,
                      color: mint,
                      size: 15,
                    ),
                  ],
                ),
                () => sub('battleInfo'),
                tip: '배틀 상황과 턴 기록',
              ),
            ],
          ),
          color: ink,
          stroke: line,
          pad: 8,
        ),
        gap(8),
        if (page == 'balls') ...[
          for (final (i, v) in ballNames.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: click(
                tile(
                  Row(
                    children: [
                      BallIcon(i, size: 22),
                      gap(8),
                      label(v, size: 13),
                      gap(7),
                      label('×${g.balls[i]}', color: muted, size: 12),
                      const Spacer(),
                      label(
                        '포획 ${(g.chance(i) * 100).toStringAsFixed(1)}%',
                        color: gold,
                        size: 12,
                      ),
                    ],
                  ),
                  pad: 7,
                ),
                g.balls[i] > 0
                    ? () => act(() {
                        g.toss(i);
                        page = '';
                      })
                    : null,
              ),
            ),
          const Spacer(),
          Row(
            children: [
              Expanded(child: button('상점', () => go(1), height: 33)),
              gap(),
              Expanded(child: button('돌아가기', back, height: 33)),
            ],
          ),
        ] else ...[
          if (g.lockedTurn)
            SizedBox(
              height: 114,
              child: tile(
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    label(
                      g.resting
                          ? '반동으로 한 턴 쉬어야 해.'
                          : '${g.forcedMove!.name} 준비 중',
                      color: gold,
                    ),
                    gap(12),
                    button(
                      g.resting ? '한 턴 쉬기' : '기술 이어가기',
                      () => act(g.continueTurn),
                      primary: true,
                    ),
                  ],
                ),
              ),
            )
          else
            moveGrid(mine, target: foe),
          const Spacer(),
          Row(
            children: [
              Expanded(
                flex: 4,
                child: button(
                  '볼 던지기',
                  g.gym || g.lockedTurn ? null : () => sub('balls'),
                  primary: true,
                ),
              ),
              gap(),
              Expanded(
                flex: 3,
                child: button('교체', g.canSwitch ? () => sub('switch') : null),
              ),
              gap(),
              Expanded(
                flex: 3,
                child: button(g.gym ? '기권' : '도망', () => act(g.run)),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
