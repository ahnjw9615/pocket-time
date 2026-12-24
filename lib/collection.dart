part of 'main.dart';

extension _Collection on _ConsoleState {
  Widget dexPortrait(int id, double size, bool owned, bool alternate) {
    final sprite = Portrait(lib, id, size, shiny: owned && alternate);
    return owned
        ? sprite
        : ColorFiltered(
            colorFilter: const ColorFilter.mode(
              Color(0xff090916),
              BlendMode.srcIn,
            ),
            child: sprite,
          );
  }

  Widget dex() {
    if (page == 'preview') return preview();
    final owned = shiny ? g.caughtShiny : g.caught;
    final seen = shiny ? g.seenShiny : g.seen;
    bool matches(int id) {
      if (onlyOwned && !owned.contains(id)) return false;
      if (query.isEmpty || number(id).contains(query)) return true;
      return seen.contains(id) &&
          (speciesName(id).contains(query) ||
              catalog[id].types.contains(query));
    }

    final ids = [
      for (int id = 1; id <= speciesCount; id++)
        if (matches(id)) id,
    ];
    final counts = <int, int>{};
    for (final m in [...g.party, ...g.box]) {
      if (!shiny || m.shiny) counts[m.id] = (counts[m.id] ?? 0) + 1;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        tile(
          Column(
            children: [
              Row(
                children: [
                  const Icon(Icons.menu_book_rounded, size: 19, color: mint),
                  gap(6),
                  label(shiny ? '이로치 도감' : '전국도감', size: 16),
                  const Spacer(),
                  label('${owned.length} / $speciesCount', color: gold),
                ],
              ),
              gap(9),
              bar(owned.length / speciesCount, color: blue, height: 5),
              gap(10),
              Row(
                children: [
                  label('발견 ${seen.length}', size: 12, color: muted),
                  gap(10),
                  label('등록 ${owned.length}', size: 12, color: muted),
                  const Spacer(),
                  for (final mode in [false, true])
                    Padding(
                      padding: const EdgeInsets.only(left: 4),
                      child: click(
                        badge(
                          mode ? '☆ 이로치' : '일반',
                          textColor: shiny == mode ? Colors.white : muted,
                          color: shiny == mode ? blue : raised,
                          size: 12,
                        ),
                        () => refresh(() {
                          shiny = mode;
                          query = '';
                          search.clear();
                        }),
                      ),
                    ),
                ],
              ),
            ],
          ),
          pad: 11,
        ),
        gap(9),
        Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 34,
                child: TextField(
                  controller: search,
                  style: const TextStyle(fontSize: 13),
                  onChanged: (s) => refresh(() => query = s.trim()),
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: panel,
                    prefixIcon: const Icon(
                      Icons.search,
                      size: 18,
                      color: muted,
                    ),
                    suffixIcon: query.isEmpty
                        ? null
                        : click(
                            const Icon(Icons.close, size: 16, color: muted),
                            () => refresh(() {
                              search.clear();
                              query = '';
                            }),
                          ),
                    hintText: '번호 · 이름 · 타입',
                    hintStyle: const TextStyle(color: muted),
                    border: OutlineInputBorder(
                      borderSide: BorderSide.none,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    contentPadding: const EdgeInsets.symmetric(vertical: 6),
                  ),
                ),
              ),
            ),
            gap(6),
            if (!g.playing)
              button(
                '파트너 고르기',
                () {
                  search.clear();
                  query = '';
                  go(0);
                },
                height: 34,
                primary: true,
              )
            else
              button(
                onlyOwned ? '등록만' : '전체',
                () => refresh(() => onlyOwned = !onlyOwned),
                height: 34,
                primary: onlyOwned,
              ),
          ],
        ),
        gap(9),
        Expanded(
          child: ids.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        shiny
                            ? Icons.auto_awesome_outlined
                            : Icons.menu_book_rounded,
                        size: 39,
                        color: line,
                      ),
                      gap(14),
                      label(
                        query.isNotEmpty ? '검색 결과가 없어.' : '아직 등록한 포켓몬이 없어.',
                        size: 14,
                      ),
                      gap(6),
                      label(
                        query.isNotEmpty
                            ? '이름과 타입은 만난 뒤에 검색할 수 있어.'
                            : '포획하면 실루엣이 컬러로 바뀌어.',
                        size: 12,
                        color: muted,
                      ),
                    ],
                  ),
                )
              : GridView.builder(
                  key: ValueKey((query, onlyOwned, shiny)),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 4,
                    mainAxisSpacing: 6,
                    crossAxisSpacing: 6,
                    mainAxisExtent: 79,
                  ),
                  itemCount: ids.length,
                  itemBuilder: (_, i) {
                    final id = ids[i], has = owned.contains(id);
                    final discovered = seen.contains(id);
                    final content = tile(
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          label(
                            '#${number(id)}',
                            size: 10,
                            color: has ? mint : muted,
                          ),
                          gap(2),
                          dexPortrait(id, discovered ? 28 : 36, has, shiny),
                          if (discovered) ...[
                            gap(3),
                            label(speciesName(id), size: 11),
                            gap(1),
                            label(
                              has
                                  ? (counts[id] == null
                                        ? '등록 완료'
                                        : '보유 ${counts[id]}')
                                  : '발견',
                              size: 10,
                              color: muted,
                            ),
                          ],
                        ],
                      ),
                      pad: 1,
                      color: has ? panel : const Color(0xff373952),
                    );
                    if (!has) {
                      return Tooltip(
                        message: discovered
                            ? '포획하면 상세 정보를 볼 수 있어.'
                            : '아직 만나지 못한 포켓몬이야.',
                        child: content,
                      );
                    }
                    return click(content, () {
                      pickId(id);
                      pose = shiny ? Pose.shiny : Pose.front;
                      go(3, 'preview');
                    });
                  },
                ),
        ),
      ],
    );
  }

  Widget boxView() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      heading('보관함  ${g.box.length}마리', button('돌아가기', back, height: 29)),
      gap(6),
      tile(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            label(
              '교체할 파티원  ·  ${g.party[partySlot].name}',
              size: 12,
              color: mint,
            ),
            gap(7),
            Row(
              children: [
                for (final (i, m) in g.party.indexed)
                  Padding(
                    padding: const EdgeInsets.only(right: 5),
                    child: click(
                      tile(
                        Portrait(lib, m.id, 36, icon: true, shiny: m.shiny),
                        pad: 4,
                        color: raised,
                        stroke: i == partySlot ? mint : Colors.transparent,
                      ),
                      () => refresh(() => partySlot = i),
                      tip: m.name,
                    ),
                  ),
              ],
            ),
          ],
        ),
        pad: 10,
      ),
      gap(10),
      Expanded(
        child: g.box.isEmpty
            ? Center(child: label('일곱 번째 친구부터 여기에 와.', color: muted))
            : GridView.builder(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 4,
                  mainAxisSpacing: 7,
                  crossAxisSpacing: 7,
                  mainAxisExtent: 84,
                ),
                itemCount: g.box.length,
                itemBuilder: (_, i) {
                  final m = g.box[i];
                  return click(
                    tile(
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Portrait(lib, m.id, 36, icon: true, shiny: m.shiny),
                          gap(3),
                          label(m.name, size: 11),
                          label('Lv.${m.level}', size: 10, color: muted),
                        ],
                      ),
                      pad: 3,
                    ),
                    () => act(() {
                      g.swap(partySlot, i);
                      page = '';
                    }),
                    tip: '${g.party[partySlot].name}와 교체',
                  );
                },
              ),
      ),
    ],
  );

  Widget statTable(Member m) {
    const colors = [
      Color(0xffff646b),
      Color(0xffffa56b),
      Color(0xffffe18a),
      Color(0xff91b2ff),
      Color(0xff80d482),
      Color(0xffff81a8),
    ];
    Widget cell(String text, {Color color = muted, double size = 11}) =>
        SizedBox(
          width: 43,
          child: Align(
            alignment: Alignment.centerRight,
            child: label(text, size: size, color: color),
          ),
        );

    Widget row(Stat stat) {
      final i = stat.index;
      final value = m.stat(stat);
      final effect = m.natureEffect(stat);
      final tint = switch (effect) {
        1 => red,
        -1 => mint,
        _ => Colors.white,
      };
      return SizedBox(
        height: 20,
        child: Row(
          children: [
            SizedBox(
              width: 61,
              child: label(stat.label, size: 12, color: tint),
            ),
            Expanded(child: bar(m.base[i] / 255, color: colors[i], height: 6)),
            cell('${m.base[i]}'),
            cell('${m.iv[i]}'),
            cell('${m.ev[i]}'),
            cell(
              '$value${effect > 0
                  ? "↑"
                  : effect < 0
                  ? "↓"
                  : ""}',
              color: tint,
              size: 13,
            ),
          ],
        ),
      );
    }

    return tile(
      Column(
        children: [
          Row(
            children: [
              label('능력치', size: 13),
              const Spacer(),
              for (final title in ['종족값', '개체값', '노력치', '실제']) cell(title),
            ],
          ),
          gap(5),
          for (final stat in Stat.values) row(stat),
        ],
      ),
      pad: 10,
    );
  }

  Widget stats(Member m) {
    final progress = m.xp % Member.levelCost;
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        tile(
          Row(
            children: [
              Portrait(lib, m.id, 64, shiny: m.shiny),
              gap(11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    label(m.name, size: 17),
                    gap(3),
                    label(
                      '#${number(m.id)}  ·  Lv.${m.level}',
                      size: 11,
                      color: muted,
                    ),
                    gap(5),
                    types(catalog[m.id].types),
                  ],
                ),
              ),
              Column(
                children: [
                  button('파티로', back, height: 27),
                  gap(5),
                  button(
                    m.moves.hasNew ? '새 기술' : '기술 관리',
                    () => openMoves(m),
                    height: 30,
                    primary: true,
                  ),
                ],
              ),
            ],
          ),
          pad: 9,
        ),
        gap(9),
        for (final (key, amount, val, tint) in [
          (
            'EXP',
            m.level == 100 ? 'MAX' : '$progress / ${Member.levelCost}',
            m.level == 100 ? 1.0 : progress / Member.levelCost,
            const Color(0xff9a86fd),
          ),
          ('HP', '${m.hp} / ${m.maxHp}', m.hp / m.maxHp, null),
        ]) ...[
          Row(
            children: [
              label('$key   $amount', size: 11, color: muted),
              if (key == 'HP' && m.status != Status.healthy) ...[
                gap(6),
                label(m.status.label, size: 11, color: gold),
              ],
              const Spacer(),
              if (key == 'EXP')
                label('특성  ${m.ability.label}', size: 11, color: mint)
              else
                click(
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.backpack_outlined,
                        color: mint,
                        size: 14,
                      ),
                      gap(4),
                      label('지닌 도구', size: 11, color: muted),
                      gap(5),
                      label(m.held?.label ?? '없음', size: 11, color: mint),
                      const Icon(Icons.chevron_right, color: mint, size: 15),
                    ],
                  ),
                  () => sub('equipment'),
                  tip: '지닌 도구 관리',
                ),
            ],
          ),
          gap(4),
          bar(val, color: tint, height: 6),
          gap(8),
        ],
        Row(
          children: [
            label('성격  ${m.natureName}', size: 12),
            const Spacer(),
            label('친밀도  ${m.friendship}', size: 12),
            const Spacer(),
            label('노력치  ${m.totalEv} / 510', size: 12),
          ],
        ),
        gap(9),
        statTable(m),
        gap(9),
        if (g.enemy != null) ...[
          label('배틀을 마치면 파티를 바꿀 수 있어.', color: gold, size: 12),
          gap(7),
        ],
        Row(
          children: [
            if (m.routes.isNotEmpty) ...[
              Expanded(
                child: button(
                  m.routes.length > 1
                      ? '진화 경로  ·  ${m.routes.length}종'
                      : '진화 조건 보기',
                  () => m.routes.length > 1
                      ? sub('branches')
                      : previewEvolution(m.routes.single),
                  primary: m.routes.any((route) => g.canEvolve(m, route)),
                  height: 33,
                ),
              ),
              gap(6),
            ],
            Expanded(
              child: button(
                partySlot == 0 ? '현재 파트너' : '파트너로 지정',
                g.enemy == null && partySlot != 0
                    ? () => act(() {
                        g.partner(partySlot);
                        partySlot = 0;
                        page = '';
                      })
                    : null,
                primary: true,
                height: 33,
              ),
            ),
          ],
        ),
        gap(11),
        label('배틀 기술', size: 13),
        gap(6),
        moveGrid(m),
      ],
    );
  }
}
