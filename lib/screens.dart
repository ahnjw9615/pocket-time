part of 'main.dart';

extension _Screens on _ConsoleState {
  Widget shop() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      heading('상점', label('★ ${g.points} pt', color: gold)),
      gap(6),
      for (final (i, title) in ballNames.indexed)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: tile(
            Row(
              children: [
                Icon(
                  Icons.blur_circular,
                  size: 32,
                  color: [mint, gold, red][i],
                ),
                gap(12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      label('$title  × ${g.balls[i]}'),
                      gap(3),
                      label('포획 보정 ${[1, 1.5, 2][i]}배', size: 12, color: muted),
                    ],
                  ),
                ),
                button(
                  '${prices[i]} pt 구매',
                  g.points >= prices[i] ? () => act(() => g.buy(i)) : null,
                  height: 34,
                ),
              ],
            ),
          ),
        ),
      gap(4),
      label('탐험 5분마다 10pt  ·  집중 완료 시 75pt 추가', size: 12, color: muted),
      const Spacer(),
      button(g.enemy == null ? '배틀로' : '배틀 이어가기', () => go(4), primary: true),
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
                    if (star) label('★ 파트너', color: gold, size: 11),
                  ],
                ),
                gap(5),
                Row(
                  children: [
                    Expanded(child: bar(m.hp / m.maxHp)),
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
          ? const LinearGradient(colors: [Color(0xff213470), Color(0xff163353)])
          : null,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: tap == null ? view : click(view, tap),
    );
  }

  Widget party() {
    if (page == 'storage') {
      return Column(
        children: [
          heading('보관함  ${g.box.length}', button('돌아가기', back, height: 30)),
          gap(),
          label('교체할 파티원  ·  ${g.party[partySlot].name}', color: mint),
          gap(6),
          Row(
            children: [
              for (final (i, m) in g.party.indexed)
                Expanded(
                  child: click(
                    tile(
                      Portrait(lib, m.id, 36, icon: true, shiny: m.shiny),
                      pad: 4,
                      stroke: i == partySlot ? mint : line,
                    ),
                    () => refresh(() => partySlot = i),
                  ),
                ),
            ],
          ),
          gap(),
          Expanded(
            child: g.box.isEmpty
                ? Center(child: label('일곱 번째 친구부터 여기에 와.', color: muted))
                : ListView.builder(
                    itemCount: g.box.length,
                    itemBuilder: (_, i) => memberRow(
                      g.box[i],
                      tap: () => act(() {
                        g.swap(partySlot, i);
                        page = '';
                      }),
                    ),
                  ),
          ),
        ],
      );
    }
    if (page == 'detail') {
      final m = g.party[partySlot];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          heading(m.name, button('파티로', back, height: 29)),
          gap(),
          tile(
            Row(
              children: [
                Portrait(lib, m.id, battleSize(m.id), shiny: m.shiny),
                gap(14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      label('Lv.${m.level}   ·   HP ${m.hp}/${m.maxHp}'),
                      gap(7),
                      bar(m.hp / m.maxHp),
                      gap(10),
                      label('경험치', size: 12, color: muted),
                      gap(4),
                      bar(
                        m.level == 100
                            ? 1
                            : (m.xp % Member.levelCost) / Member.levelCost,
                        color: gold,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          gap(10),
          label(
            '친밀도  ${(m.bond ~/ 1800).clamp(0, 255)}   ·   공격 노력치  ${m.effort}',
            size: 13,
          ),
          gap(),
          label('개체값  ${m.iv.join(" / ")}', color: muted, size: 13),
          gap(),
          if (g.enemy != null)
            label('배틀을 마치면 파티를 바꿀 수 있어.', color: gold, size: 13),
          const Spacer(),
          if (m.next != null) ...[
            button(
              'Lv.${m.requiredLevel}  ·  ${speciesName(m.next!)}로 진화',
              g.enemy == null && m.hp > 0 && m.level >= m.requiredLevel
                  ? () => act(() => g.evolve(m))
                  : null,
            ),
            gap(),
          ],
          button(
            partySlot == 0 ? '현재 파트너' : '파트너로 지정',
            g.enemy == null && partySlot != 0
                ? () => act(() {
                    g.partner(partySlot);
                    partySlot = 0;
                    page = '';
                  })
                : null,
            primary: true,
          ),
        ],
      );
    }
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

  Widget dex() {
    if (page == 'preview') return preview();
    final owned = shiny ? g.caughtShiny : g.caught;
    final seen = shiny ? g.seenShiny : g.seen;
    final ids = [
      for (int id = 1; id <= speciesCount; id++)
        if ((!onlyOwned || owned.contains(id)) &&
            (number(id).contains(query) ||
                speciesName(id).contains(query) ||
                catalog[id].types.contains(query)))
          id,
    ];
    return Column(
      children: [
        heading(
          '도감  ${owned.length} / $speciesCount',
          button(
            shiny ? '☆ 이로치' : '일반',
            () => refresh(() => shiny = !shiny),
            primary: shiny,
            height: 29,
          ),
        ),
        gap(6),
        Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 36,
                child: TextField(
                  controller: search,
                  style: const TextStyle(fontSize: 13),
                  onChanged: (s) => refresh(() => query = s.trim()),
                  decoration: const InputDecoration(
                    hintText: '번호 · 이름 · 타입',
                    border: OutlineInputBorder(),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                  ),
                ),
              ),
            ),
            gap(),
            button(
              onlyOwned ? '등록만' : '전체',
              () => refresh(() => onlyOwned = !onlyOwned),
              height: 35,
              primary: onlyOwned,
            ),
          ],
        ),
        gap(8),
        Expanded(
          child: ids.isEmpty
              ? Center(child: label('검색 결과가 없어.', color: muted))
              : GridView.builder(
                  key: ValueKey((query, onlyOwned, shiny)),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 4,
                    mainAxisSpacing: 6,
                    crossAxisSpacing: 6,
                    mainAxisExtent: 83,
                  ),
                  itemCount: ids.length,
                  itemBuilder: (_, i) {
                    final n = ids[i];
                    final count = [
                      ...g.party,
                      ...g.box,
                    ].where((m) => m.id == n && (!shiny || m.shiny)).length;
                    return click(
                      tile(
                        Column(
                          children: [
                            label(
                              '#${number(n)}',
                              size: 10,
                              color: owned.contains(n) ? mint : muted,
                            ),
                            gap(2),
                            Portrait(lib, n, 28, shiny: shiny),
                            gap(4),
                            label(speciesName(n), size: 11),
                            label(
                              owned.contains(n)
                                  ? '보유 $count'
                                  : seen.contains(n)
                                  ? '발견'
                                  : '미발견',
                              size: 10,
                              color: muted,
                            ),
                          ],
                        ),
                        pad: 2,
                        stroke: owned.contains(n) ? mint : line,
                      ),
                      () {
                        pickId(n);
                        pose = shiny ? Pose.shiny : Pose.front;
                        go(3, 'preview');
                      },
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget center() => Column(
    children: [
      heading('회복 센터', label('★ ${g.points} pt', color: gold)),
      gap(4),
      Expanded(
        child: ListView(children: [for (final m in g.party) memberRow(m)]),
      ),
      gap(6),
      button(
        g.enemy != null
            ? '배틀 중에는 치료할 수 없어'
            : !g.party.any((m) => m.hurt)
            ? '모두 건강해!'
            : g.fee == 0
            ? '무료 긴급 치료'
            : '파티 HP · PP 회복  20 pt',
        g.canHeal ? () => act(g.heal) : null,
        primary: true,
      ),
    ],
  );
  Widget status(Member m) => SizedBox(
    width: 148,
    child: tile(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: label(m.name, size: 13)),
              label('Lv.${m.level}', size: 11),
            ],
          ),
          gap(4),
          Row(
            children: [
              label('HP', color: gold, size: 10),
              gap(4),
              Expanded(child: bar(m.hp / m.maxHp, height: 6)),
              gap(4),
              label('${m.hp}', size: 11),
            ],
          ),
        ],
      ),
      pad: 7,
      color: const Color(0xda0d1330),
    ),
  );
  Widget scene(int opponent, bool light, {Member? mine, Member? theirs}) =>
      Container(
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
                child: theirs == null
                    ? tile(
                        label(speciesName(opponent), size: 13),
                        pad: 7,
                        color: const Color(0xda0d1330),
                      )
                    : status(theirs),
              ),
              if (mine != null)
                Positioned(right: 9, bottom: 6, child: status(mine)),
            ],
          ),
        ),
      );
  Widget battle() {
    final foe = g.enemy;
    if (foe == null) {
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
                            Portrait(lib, i, 36),
                            gap(),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  label(speciesName(i)),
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
      final leader = g.party.first;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          heading(
            '${regions[g.region]}  ·  ${areas[g.area]}',
            label('배지 ${g.badges[g.region]} / 8', color: gold),
          ),
          gap(7),
          tile(
            Row(
              children: [
                Portrait(
                  lib,
                  leader.id,
                  battleSize(leader.id),
                  shiny: leader.shiny,
                ),
                gap(15),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      label('★ ${leader.name}', color: mint, size: 16),
                      gap(6),
                      label(
                        'Lv.${leader.level}   HP ${leader.hp}/${leader.maxHp}',
                        size: 13,
                      ),
                      gap(6),
                      bar(leader.hp / leader.maxHp),
                    ],
                  ),
                ),
              ],
            ),
          ),
          gap(12),
          label(
            g.message.isEmpty ? '조우권을 쓰면 이 지역의 친구를 만날 수 있어.' : g.message,
            color: muted,
            size: 13,
          ),
          gap(12),
          button(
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
          ),
          gap(),
          button(
            g.badges[g.region] == 8
                ? '체육관 완료'
                : '체육관  ·  ${g.badges[g.region] + 1}번째 관장',
            g.wiped || g.badges[g.region] == 8
                ? null
                : () => act(() => g.encounter(trainer: true)),
          ),
          gap(),
          button('전설 · 환상 조우', () => sub('special')),
          const Spacer(),
          Row(
            children: [
              Expanded(child: button('지역 변경', () => go(0, 'map'))),
              gap(),
              Expanded(child: button('센터', () => go(5))),
            ],
          ),
        ],
      );
    }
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
                            g.active = i;
                            g.counter('교체했어');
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
        scene(foe.id, foe.shiny, mine: mine, theirs: foe),
        gap(8),
        Row(
          children: [
            const Icon(Icons.play_arrow_rounded, size: 17, color: mint),
            gap(3),
            Expanded(child: label(g.message, size: 13, color: mint)),
          ],
        ),
        gap(8),
        if (page == 'balls') ...[
          for (final (i, v) in ballNames.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: button(
                '$v  ×${g.balls[i]}    ·    ${(g.chance(i) * 100).toStringAsFixed(1)}%',
                g.balls[i] > 0
                    ? () => act(() {
                        g.toss(i);
                        page = '';
                      })
                    : null,
                height: 33,
              ),
            ),
          Row(
            children: [
              Expanded(child: button('상점', () => go(1), height: 31)),
              gap(),
              Expanded(child: button('돌아가기', back, height: 31)),
            ],
          ),
        ] else ...[
          for (int r = 0; r < 2; r++)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  for (int i = r * 2; i < r * 2 + 2; i++)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: click(
                          tile(
                            Row(
                              children: [
                                Icon(
                                  [
                                    Icons.flash_on,
                                    Icons.pets,
                                    Icons.auto_awesome,
                                    Icons.add_moderator,
                                  ][i],
                                  color: [gold, muted, mint, red][i],
                                  size: 23,
                                ),
                                gap(9),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    label(moves[i], size: 13),
                                    label(
                                      'PP ${mine.pp[i]} / ${maxPp[i]}',
                                      size: 11,
                                      color: muted,
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            pad: 8,
                            stroke: line,
                          ),
                          mine.pp[i] > 0 ||
                                  (i == 0 && mine.pp.every((p) => p == 0))
                              ? () => act(() => g.attack(i))
                              : null,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          const Spacer(),
          Row(
            children: [
              Expanded(
                flex: 4,
                child: button(
                  '볼 던지기',
                  g.gym ? null : () => sub('balls'),
                  primary: true,
                ),
              ),
              gap(),
              Expanded(
                flex: 3,
                child: button(
                  '교체',
                  g.party.where((m) => m.hp > 0).length > 1
                      ? () => sub('switch')
                      : null,
                ),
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
