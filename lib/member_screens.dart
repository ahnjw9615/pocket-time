part of 'main.dart';

extension _MemberScreens on _ConsoleState {
  String genderMark(Member m) => switch (m.female) {
    true => ' ♀',
    false => ' ♂',
    null => '',
  };

  String _position(Member m) {
    final index = g.party.indexOf(m);
    if (index == 0) return '파트너';
    return index > 0 ? '파티 ${index + 1}' : '보관함 ${g.box.indexOf(m) + 1}';
  }

  Widget boxView() {
    final slot = g.party[partySlot];
    final speciesQuery = boxQuery.replaceFirst(RegExp(r'^#(?=\d)'), '');
    final serialQuery = boxQuery.replaceAll(' ', '');
    final matches = g.box
        .where(
          (m) =>
              number(m.id).contains(speciesQuery) ||
              '개체${number(m.serial)}'.contains(serialQuery) ||
              m.name.contains(boxQuery) ||
              catalog[m.id].types.contains(boxQuery),
        )
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        heading('보관함  ${g.box.length}마리', button('돌아가기', back, height: 29)),
        gap(5),
        tile(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              label(
                g.enemy == null
                    ? '교체할 파티원  ·  ${slot.name}'
                    : '배틀 중에는 상세 정보와 비교만 볼 수 있어.',
                size: 11,
                color: mint,
              ),
              gap(6),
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
                        tip: '${m.name} · 개체 ${number(m.serial)}',
                      ),
                    ),
                ],
              ),
            ],
          ),
          pad: 9,
        ),
        gap(7),
        if (g.box.isNotEmpty) ...[
          _searchBox(boxSearch, '도감 번호 · 이름 · 타입 · 개체 번호', (q) => boxQuery = q),
          gap(7),
        ],
        Expanded(
          child: matches.isEmpty
              ? Center(
                  child: label(
                    g.box.isEmpty ? '파티에서 맡기거나 일곱 번째 친구를 잡아 봐.' : '검색 결과가 없어.',
                    color: muted,
                    size: 12,
                  ),
                )
              : GridView.builder(
                  key: PageStorageKey(('box', boxQuery)),
                  padding: EdgeInsets.zero,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 4,
                    mainAxisSpacing: 6,
                    crossAxisSpacing: 6,
                    mainAxisExtent: 94,
                  ),
                  itemCount: matches.length,
                  itemBuilder: (_, i) {
                    final m = matches[i];
                    return click(
                      tile(
                        Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Portrait(lib, m.id, 36, icon: true, shiny: m.shiny),
                            gap(2),
                            label(
                              m.name,
                              size: 11,
                              color: m.shiny ? gold : Colors.white,
                            ),
                            gap(2),
                            label(
                              'Lv.${m.level}  ·  ${m.natureName}',
                              size: 10,
                              color: muted,
                            ),
                            gap(3),
                            label(
                              '개체 ${number(m.serial)}',
                              size: 10,
                              color: mint,
                            ),
                          ],
                        ),
                        pad: 2,
                      ),
                      () {
                        boxed = m;
                        sub('stored');
                      },
                      tip: '상세 정보 · 개체 ${number(m.serial)}',
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget memberActions(Member m, bool stored) {
    final peers = g.peers(m);
    final remove = g.canRemove(m);
    final partner = m == g.party.first;
    final swap = g.party[partySlot];
    void open(String target) {
      managed = m;
      comparison = 0;
      sub(target);
    }

    return Row(
      children: [
        Expanded(
          flex: 4,
          child: Tooltip(
            message: peers.isEmpty
                ? '같은 종을 두 마리 이상 보유하면 비교할 수 있어.'
                : '같은 종 ${peers.length}마리와 비교',
            child: button(
              '개체 비교',
              peers.isEmpty ? null : () => open('compare'),
              height: 30,
            ),
          ),
        ),
        gap(5),
        Expanded(
          flex: 5,
          child: stored
              ? button(
                  '교체 · ${swap.name}',
                  g.enemy == null
                      ? () => act(() {
                          g.swap(partySlot, g.box.indexOf(m));
                          page = '';
                        })
                      : null,
                  height: 30,
                )
              : button(
                  '보관하기',
                  remove
                      ? () => act(() {
                          if (g.deposit(m)) {
                            partySlot = 0;
                            boxQuery = '';
                            boxSearch.clear();
                            page = 'storage';
                          }
                        })
                      : null,
                  height: 30,
                ),
        ),
        gap(5),
        Expanded(
          flex: 3,
          child: Tooltip(
            message: partner ? '파트너를 바꾼 뒤에 방생할 수 있어.' : '방생 전 확인',
            child: button(
              '방생',
              remove ? () => open('release') : null,
              height: 30,
            ),
          ),
        ),
      ],
    );
  }

  Widget compareMembers() {
    final others = g.peers(managed);
    final other = others[comparison];

    Widget identity(Member m, Color color) => Expanded(
      child: tile(
        Row(
          children: [
            Portrait(lib, m.id, 38, icon: true, shiny: m.shiny),
            gap(5),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  label(
                    '${_position(m)}${genderMark(m)}',
                    color: color,
                    size: 11,
                  ),
                  gap(2),
                  label('개체 ${number(m.serial)}  Lv.${m.level}', size: 10),
                  gap(2),
                  label(
                    '${m.natureName} · ${m.ability.label}',
                    size: 10,
                    color: muted,
                  ),
                ],
              ),
            ),
          ],
        ),
        pad: 7,
        stroke: color,
      ),
    );

    Widget values(Member m, Member against, Stat stat, bool left) {
      final i = stat.index;
      final actual = m.stat(stat);
      Widget cell(int v, int ref, {bool bold = false}) => Expanded(
        child: Center(
          child: label(
            '$v',
            color: v > ref
                ? green
                : bold
                ? Colors.white
                : muted,
            size: bold ? 13 : 11,
          ),
        ),
      );
      final iv = cell(m.iv[i], against.iv[i]);
      final ev = cell(m.ev[i], against.ev[i]);
      final score = cell(actual, against.stat(stat), bold: true);
      return Expanded(
        child: Row(children: left ? [iv, ev, score] : [score, ev, iv]),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        heading(
          '${speciesName(managed.id)}  ·  개체 비교',
          button('돌아가기', back, height: 29),
        ),
        Row(children: [identity(managed, mint), gap(7), identity(other, gold)]),
        tile(
          Column(
            children: [
              Row(
                children: [
                  for (final name in [
                    '개체값',
                    '노력치',
                    '실제',
                    '능력치',
                    '실제',
                    '노력치',
                    '개체값',
                  ])
                    if (name == '능력치')
                      SizedBox(
                        width: 64,
                        child: Center(child: label(name, size: 11)),
                      )
                    else
                      Expanded(
                        child: Center(
                          child: label(name, size: 10, color: muted),
                        ),
                      ),
                ],
              ),
              gap(5),
              for (final stat in Stat.values)
                Container(
                  height: 26,
                  decoration: BoxDecoration(
                    color: stat.index.isEven ? raised : panel,
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Row(
                    children: [
                      values(managed, other, stat, true),
                      SizedBox(
                        width: 64,
                        child: Center(child: label(stat.label, size: 11)),
                      ),
                      values(other, managed, stat, false),
                    ],
                  ),
                ),
            ],
          ),
          pad: 7,
        ),
        Center(
          child: label(
            '초록색은 더 높은 값이야. 실제 능력치는 현재 레벨 기준이야.',
            size: 11,
            color: muted,
          ),
        ),
        Row(
          children: [
            Expanded(
              child: button(
                '◀ 이전',
                comparison > 0 ? () => refresh(() => comparison--) : null,
                height: 32,
              ),
            ),
            Expanded(
              child: Center(
                child: label(
                  '${comparison + 1} / ${others.length}',
                  size: 12,
                  color: gold,
                ),
              ),
            ),
            Expanded(
              child: button(
                '다음 ▶',
                comparison + 1 < others.length
                    ? () => refresh(() => comparison++)
                    : null,
                height: 32,
              ),
            ),
          ],
        ),
      ],
    );
  }

  void _confirmRelease() {
    final stored = g.box.contains(managed);
    refresh(() {
      g.tick(nowSeconds());
      try {
        if (!g.release(managed, persist: () => lib.save(g.encode()))) return;
        saveError = false;
        if (!stored) partySlot = 0;
        page = stored ? 'storage' : '';
        if (g.box.isEmpty) {
          boxSearch.clear();
          boxQuery = '';
        }
      } on SqliteException {
        saveError = true;
      }
    });
  }

  Widget releaseView() {
    final m = managed;
    final peers = g.peers(m);
    final left = peers.length;
    final lastShiny = m.shiny && !peers.any((p) => p.shiny);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        heading('방생 확인', badge(_position(m), textColor: mint)),
        gap(8),
        tile(
          Row(
            children: [
              Portrait(lib, m.id, 70, shiny: m.shiny),
              gap(12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    label(
                      '${m.name}${genderMark(m)}',
                      size: 16,
                      color: m.shiny ? gold : Colors.white,
                    ),
                    gap(5),
                    label(
                      '개체 ${number(m.serial)}   ·   Lv.${m.level}',
                      size: 12,
                      color: mint,
                    ),
                    gap(4),
                    label(
                      '${m.natureName}  ·  ${m.ability.label}',
                      size: 12,
                      color: muted,
                    ),
                  ],
                ),
              ),
            ],
          ),
          stroke: line,
        ),
        gap(12),
        label('방생하면 이 개체를 되찾을 수 없어.', color: red, size: 14),
        gap(8),
        Expanded(
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              for (final text in [
                '방생 후 보유 $left마리 · 도감 등록 유지',
                if (lastShiny) '이 종의 마지막 이로치야. 이로치 등록 기록은 남아.',
                if (g.completed.contains(m.id))
                  rankOf(m.id) == 2
                      ? '환상 확정 조우는 다시 열리지 않아.'
                      : '전설 확정 조우는 다시 열리지 않아.',
                if (m.held != null) '${m.held!.label} 1개는 가방으로 돌아가.',
                if (saveError) '저장에 실패했어. 방생을 취소하거나 다시 시도해 줘.',
              ]) ...[
                Text(
                  text,
                  style: const TextStyle(
                    fontSize: 12,
                    color: muted,
                    height: 1.4,
                  ),
                ),
                gap(6),
              ],
            ],
          ),
        ),
        gap(6),
        Row(
          children: [
            Expanded(child: button('취소', back, primary: true)),
            gap(8),
            Expanded(
              child: dangerButton(
                '방생 확정',
                g.canRemove(m) ? _confirmRelease : null,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
