part of 'main.dart';

extension _GymScreens on _ConsoleState {
  void openGyms({bool fromMap = false}) {
    gymFromMap = fromMap;
    selectedGym = g.currentGym;
    go(4, 'gyms');
  }

  void _prepare(Gym leader) {
    selectedGym = leader;
    entrants.clear();
    sub('lineup');
  }

  Widget badgeCase() {
    final focus = inspectedBadge;
    bool earned(Gym gym) => gym.stage < g.badges[gym.region];
    Widget pin(Gym gym) => Expanded(
      child: click(
        Container(
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: gym == focus ? raised : panel,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: gym == focus ? mint : panel),
          ),
          child: _medal(gym, won: earned(gym) || gym == focus, size: 34),
        ),
        () => refresh(() => inspectedBadge = gym),
        tip: tr('{0} · {1}배지', [gym.name, gym.badge]),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        heading(
          tr('배지함   {0} / 32', [g.badgeCount]),
          Row(
            children: [
              button(tr('그림 변경'), () {
                badgeNotice = '';
                sub('badgeArt');
              }, height: 29),
              gap(),
              button(tr('돌아가기'), back, height: 29),
            ],
          ),
        ),
        tile(
          Row(
            children: [
              _medal(focus, won: true, size: 68),
              gap(10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: label(
                            tr('{0}배지', [focus.badge]),
                            size: 16,
                            color: gold,
                          ),
                        ),
                        gap(),
                        types(focus.type),
                      ],
                    ),
                    gap(5),
                    label(
                      tr('{0}체육관  ·  {1}', [focus.city, focus.name]),
                      size: 12,
                    ),
                  ],
                ),
              ),
              badge(
                earned(focus) ? tr('획득') : tr('미획득'),
                textColor: earned(focus) ? gold : muted,
              ),
            ],
          ),
          pad: 8,
        ),
        for (int r = 0; r < regions.length; r++) ...[
          label(
            '${regions[r]}   ${g.badges[r]} / 8',
            size: 11,
            color: r == focus.region ? mint : muted,
          ),
          Row(children: [for (final gym in gyms.skip(r * 8).take(8)) pin(gym)]),
        ],
      ],
    );
  }

  Widget gymRoster() {
    final leader = selectedGym;
    Widget fighter(Rival rival) {
      final member = rival.create();
      return tile(
        Row(
          children: [
            Portrait(lib, member.id, 45, icon: true),
            gap(),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: label(
                          '${member.name}   Lv.${member.level}',
                          size: 13,
                        ),
                      ),
                      gap(),
                      types(catalog[member.id].types),
                    ],
                  ),
                  gap(4),
                  label(
                    [
                      member.ability.displayName,
                      if (rival.item != null) rival.item!.label,
                    ].join('  ·  '),
                    size: 11,
                    color: gold,
                  ),
                  gap(6),
                  Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      for (final move in member.moves.equipped)
                        badge(
                          move.name,
                          color: Color.alphaBlend(
                            Color(affinity[move.type]!).withValues(alpha: .34),
                            raised,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        pad: 9,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        heading(
          tr('{0} 관장  ·  {1}마리', [leader.name, leader.capacity]),
          button(tr('돌아가기'), back, height: 29),
        ),
        gap(6),
        label(
          tr('{0}체육관   /   {1}   /   {2}배지', [
            leader.city,
            term(leader.type),
            leader.badge,
          ]),
          size: 12,
          color: mint,
        ),
        gap(),
        Expanded(
          child: ListView.separated(
            padding: EdgeInsets.zero,
            itemCount: leader.capacity,
            itemBuilder: (_, i) => fighter(leader.team[i]),
            separatorBuilder: (_, _) => gap(6),
          ),
        ),
      ],
    );
  }

  Widget gymPreview() {
    final leader = selectedGym;
    final count = g.badges[g.region];
    final cleared = leader.stage < count;
    final color = Color(affinity[leader.type]!);
    Widget stageButton(int stage) {
      final gym = gyms[g.region * 8 + stage];
      final locked = stage > count;
      return Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: click(
            Container(
              height: 40,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                color: gym == leader ? raised : panel,
                border: Border.all(color: gym == leader ? mint : line),
              ),
              alignment: Alignment.center,
              child: locked
                  ? const Icon(
                      Icons.lock_outline_rounded,
                      size: 15,
                      color: muted,
                    )
                  : _medal(gym, won: stage < count || gym == leader),
            ),
            locked ? null : () => refresh(() => selectedGym = gym),
            tip: locked
                ? tr('지방 배지 {0}개 필요', [stage])
                : tr('{0}번째 · {1} 관장', [stage + 1, gym.name]),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        heading(
          tr('체육관'),
          Row(
            children: [
              button(tr('배지함  {0}/32', [g.badgeCount]), () {
                inspectedBadge = leader;
                sub('badges');
              }, height: 29),
              gap(),
              button(tr('돌아가기'), back, height: 29),
            ],
          ),
        ),
        gap(5),
        regionRow(
          g.region,
          (r) => act(() {
            if (r != g.region && g.selectArea(r, 0)) selectedGym = g.currentGym;
          }),
        ),
        gap(10),
        Row(
          children: [
            label(
              tr('{0} 배지   {1} / 8', [regions[g.region], count]),
              color: gold,
              size: 12,
            ),
            const Spacer(),
            label(tr('{0}번째 체육관', [leader.stage + 1]), size: 11, color: muted),
          ],
        ),
        gap(5),
        Row(children: [for (int i = 0; i < 8; i++) stageButton(i)]),
        gap(10),
        Expanded(
          child: tile(
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: label(
                          tr('{0}체육관  ·  {1}', [leader.city, leader.name]),
                          size: 15,
                        ),
                      ),
                    ),
                    gap(),
                    types(leader.type),
                    gap(),
                    label(
                      tr('최고 Lv.{0}', [leader.level]),
                      size: 12,
                      color: mint,
                    ),
                  ],
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    for (final (i, rival) in leader.team.indexed)
                      Expanded(
                        child: Tooltip(
                          message: speciesName(rival.species),
                          child: Column(
                            children: [
                              Portrait(lib, rival.species, 47, icon: true),
                              label(
                                'Lv.${leader.levelAt(i)}',
                                size: 10,
                                color: muted,
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
                Row(
                  children: [
                    const Icon(
                      Icons.lightbulb_outline_rounded,
                      color: gold,
                      size: 16,
                    ),
                    gap(5),
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: label(leader.tactic, size: 12),
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: label(
                          tr('정원 {0}마리  ·  상한 Lv.{1}', [
                            leader.capacity,
                            leader.cap,
                          ]),
                          size: 11,
                          color: muted,
                        ),
                      ),
                    ),
                    gap(6),
                    label(
                      cleared
                          ? tr('획득 완료')
                          : tr('첫 승리  +{0} pt', [leader.reward]),
                      color: gold,
                      size: 11,
                    ),
                  ],
                ),
              ],
            ),
            stroke: color,
            gradient: LinearGradient(
              colors: [
                Color.alphaBlend(color.withValues(alpha: .26), panel),
                panel,
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
        ),
        gap(8),
        Center(
          child: label(
            cleared
                ? tr('{0}배지 획득  ·  재대결은 첫 승리 포인트 제외', [leader.badge])
                : tr('{0}배지  ·  {1} 열림', [leader.badge, leader.unlock]),
            size: 12,
            color: mint,
          ),
        ),
        gap(8),
        Row(
          children: [
            Expanded(
              child: button(tr('기술 보기'), () => sub('roster'), height: 36),
            ),
            gap(),
            Expanded(
              flex: 2,
              child: button(
                g.wiped
                    ? tr('센터로 이동')
                    : cleared
                    ? tr('재대결 준비')
                    : tr('출전 준비'),
                g.wiped ? () => go(5) : () => _prepare(leader),
                primary: true,
                height: 36,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget gymLineup() {
    final leader = selectedGym;
    Widget candidate(int i) {
      final m = g.party[i];
      final order = entrants.indexOf(i);
      final picked = order >= 0;
      final allowed = m.hp > 0 && (picked || entrants.length < leader.capacity);
      final pp = m.moves.equipped.fold<int>(
        0,
        (n, move) => n + m.moves.pp(move.id),
      );
      final total = m.moves.equipped.fold<int>(0, (n, move) => n + move.maxPp);
      final limited = m.level > leader.cap;
      return click(
        tile(
          Row(
            children: [
              SizedBox(
                width: 24,
                child: Center(
                  child: picked
                      ? label('${order + 1}', size: 16, color: gold)
                      : const Icon(
                          Icons.radio_button_unchecked,
                          size: 16,
                          color: muted,
                        ),
                ),
              ),
              gap(6),
              Portrait(lib, m.id, 34, icon: true, shiny: m.shiny),
              gap(8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(child: label(m.name, size: 13)),
                        gap(6),
                        label(
                          'Lv.${m.level}${limited ? " → ${leader.cap}" : ""}',
                          size: 11,
                          color: limited ? gold : muted,
                        ),
                        if (m.hp == 0 || m.status != Status.healthy) ...[
                          gap(6),
                          label(
                            m.hp == 0 ? tr('기절') : m.status.label,
                            size: 10,
                            color: red,
                          ),
                        ],
                      ],
                    ),
                    gap(3),
                    label(
                      'HP  ${m.hp}/${m.maxHp}     PP  $pp/$total',
                      size: 11,
                      color: muted,
                    ),
                  ],
                ),
              ),
              if (picked)
                badge(order == 0 ? tr('선발') : tr('교체'), textColor: mint),
            ],
          ),
          pad: 8,
          color: picked ? const Color(0xff30385c) : panel,
          stroke: picked ? mint : line,
        ),
        allowed
            ? () => refresh(() {
                if (picked) {
                  entrants.removeAt(order);
                } else {
                  entrants.add(i);
                }
              })
            : null,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        heading(
          tr('{0} 관장  ·  출전 순서', [leader.name]),
          badge(
            tr('{0} / {1}마리', [entrants.length, leader.capacity]),
            textColor: gold,
          ),
        ),
        gap(6),
        label(tr('먼저 고른 친구가 선발이야. 다시 누르면 빠져.'), size: 12, color: mint),
        gap(10),
        Expanded(
          child: ListView.separated(
            padding: EdgeInsets.zero,
            itemCount: g.party.length,
            separatorBuilder: (_, _) => gap(6),
            itemBuilder: (_, i) => candidate(i),
          ),
        ),
        gap(7),
        Center(
          child: label(
            tr('경기 중 최대 Lv.{0}  ·  파트너와 탐험 순서는 그대로야.', [leader.cap]),
            size: 11,
            color: muted,
          ),
        ),
        gap(9),
        Row(
          children: [
            Expanded(child: button(tr('취소'), back)),
            gap(),
            Expanded(
              flex: 2,
              child: button(
                tr('도전 시작'),
                entrants.isEmpty
                    ? null
                    : () => act(() {
                        if (g.enterGym(leader, entrants)) page = '';
                      }),
                primary: true,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget gymTeams() {
    final match = g.match;
    Widget row(Member m, bool active) => tile(
      Row(
        children: [
          Portrait(lib, m.id, 28, icon: true, shiny: m.shiny),
          gap(6),
          Expanded(child: label(m.name, size: 12)),
          if (m.hp == 0 || m.status != Status.healthy)
            label(m.hp == 0 ? tr('기절') : m.status.label, size: 10, color: red),
          gap(5),
          label('Lv.${m.level}', size: 11, color: muted),
          gap(8),
          SizedBox(
            width: 84,
            child: Column(
              children: [
                label('HP ${m.hp}/${m.maxHp}', size: 10),
                gap(3),
                bar(m.hp / m.maxHp, height: 4),
              ],
            ),
          ),
          gap(6),
          badge(
            active
                ? tr('출전')
                : m.hp == 0
                ? tr('탈락')
                : tr('대기'),
            textColor: active ? gold : muted,
          ),
        ],
      ),
      stroke: active ? blue : line,
      pad: 5,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        heading(tr('출전 현황'), button(tr('돌아가기'), back, height: 29)),
        gap(6),
        Expanded(
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              label(
                match == null
                    ? tr('관장')
                    : tr('{0} 관장   ·   {1} / {2}마리 남음', [
                        match.leader.name,
                        match.remaining,
                        match.capacity,
                      ]),
                size: 12,
                color: gold,
              ),
              for (final m in g.opposingTeam) ...[gap(5), row(m, m == g.enemy)],
              gap(12),
              label(
                tr('우리 팀   ·   {0} / {1}마리 남음', [
                  g.combatTeam.where((m) => m.hp > 0).length,
                  g.combatSlots.length,
                ]),
                size: 12,
                color: mint,
              ),
              for (final i in g.combatSlots) ...[
                gap(5),
                row(g.party[i], i == g.active),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget gymResult(GymResult result) {
    final leader = result.leader;
    final won = result.outcome == GymOutcome.victory;
    final first = result.reward > 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        heading(
          tr('{0}  ·  {1} 관장', [regions[leader.region], leader.name]),
          badge(tr('전체  {0} / 32', [g.badgeCount]), textColor: gold),
        ),
        const Spacer(),
        Center(child: _medal(leader, won: won, size: 74)),
        gap(10),
        Center(
          child: label(
            switch (result.outcome) {
              GymOutcome.victory =>
                first ? tr('{0}배지 획득!', [leader.badge]) : tr('재대결 승리!'),
              GymOutcome.defeat => tr('출전한 친구들이 모두 지쳤어.'),
              GymOutcome.quit => tr('관장전에서 기권했어.'),
            },
            size: 18,
            color: won ? gold : Colors.white,
          ),
        ),
        gap(10),
        Center(
          child: label(
            first
                ? tr('첫 승리  +{0} pt  ·  {1} 열림', [result.reward, leader.unlock])
                : won
                ? tr('이미 배지를 받은 체육관이야.')
                : tr('조우권이나 참가비 없이 다시 도전할 수 있어.'),
            size: 12,
            color: mint,
          ),
        ),
        const Spacer(),
        tile(
          Row(
            children: [
              for (int i = 0; i < 8; i++)
                Expanded(
                  child: _medal(
                    gyms[leader.region * 8 + i],
                    won: i < g.badges[leader.region],
                  ),
                ),
            ],
          ),
          pad: 9,
        ),
        gap(12),
        Row(
          children: [
            Expanded(child: button(tr('배틀로'), back)),
            gap(6),
            Expanded(child: button(tr('센터'), () => go(5))),
            gap(6),
            Expanded(
              flex: 2,
              child: button(
                won ? tr('체육관 목록') : tr('다시 도전'),
                won
                    ? () => openGyms()
                    : g.wiped
                    ? null
                    : () {
                        gymFromMap = false;
                        _prepare(leader);
                      },
                primary: true,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
