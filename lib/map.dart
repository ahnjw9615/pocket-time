part of 'main.dart';

extension _ExplorationScreens on _ConsoleState {
  Widget areaButton(int index) {
    final h = habitats[g.region][index];
    final selected = index == g.area;
    final locked = index > g.badges[g.region];
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: click(
          Container(
            decoration: BoxDecoration(
              color: selected ? blue : panel,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: selected ? blue : line),
            ),
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (h.water) ...[
                  Icon(
                    Icons.water_drop_rounded,
                    size: 11,
                    color: selected ? Colors.white : mint,
                  ),
                  gap(2),
                ],
                Flexible(
                  child: label(
                    h.name,
                    size: 12,
                    color: locked ? muted : Colors.white,
                  ),
                ),
                if (locked) ...[
                  gap(3),
                  const Icon(
                    Icons.lock_outline_rounded,
                    size: 11,
                    color: muted,
                  ),
                  label('$index', size: 10, color: muted),
                ],
              ],
            ),
          ),
          locked ? null : () => act(() => g.selectArea(g.region, index)),
          tip: locked
              ? '${h.name} · ${regions[g.region]} 배지 $index개 필요'
              : '${h.name} · 등록 ${h.species.where(g.caught.contains).length} / 10${h.water ? " · 빈티나 아름다움 +1 / 5분" : ""}',
        ),
      ),
    );
  }

  Widget localSprite(int id, {String? detail}) {
    final owned = g.caught.contains(id);
    final title =
        '#${number(id)}${g.seen.contains(id) ? " ${speciesName(id)}" : ""}';
    return Expanded(
      child: Tooltip(
        message: detail == null ? title : '$title · $detail',
        child: Container(
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: owned ? raised : const Color(0xff373952),
            borderRadius: BorderRadius.circular(7),
          ),
          margin: const EdgeInsets.symmetric(horizontal: 2),
          child: dexPortrait(id, 32, owned, false),
        ),
      ),
    );
  }

  Widget localRow(int start) => Row(
    children: [
      for (int i = start; i < start + 5; i++)
        localSprite(
          g.habitat.species[i],
          detail:
              '${i < 4
                  ? "흔함"
                  : i < 8
                  ? "보통"
                  : "희귀"} ${g.wildPercent(i).toStringAsFixed(2)}%',
        ),
    ],
  );

  Widget map() {
    final h = g.habitat;
    final count = h.species.where(g.caught.contains).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        heading(
          '탐험 지역',
          Row(
            children: [
              label('배지 ${g.badges[g.region]} / 8', color: gold, size: 12),
              gap(10),
              button('돌아가기', back, height: 29),
            ],
          ),
        ),
        gap(5),
        regionRow(
          g.region,
          (v) => act(() => g.selectArea(v, v == g.region ? g.area : 0)),
        ),
        gap(8),
        for (int r = 0; r < 3; r++) ...[
          Row(
            children: [for (int i = 3 * r; i < 3 * r + 3; i++) areaButton(i)],
          ),
          gap(5),
        ],
        gap(2),
        Expanded(
          child: tile(
            Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            label(h.name, size: 14),
                            gap(6),
                            types(h.mainTypes.join(' · ')),
                          ],
                        ),
                      ),
                    ),
                    gap(5),
                    label(
                      '등록 $count  ·  미등록 ${h.species.length - count}',
                      size: 11,
                      color: muted,
                    ),
                  ],
                ),
                localRow(0),
                localRow(5),
                Row(
                  children: [
                    Expanded(
                      child: label(
                        '도트 위에 마우스를 올려 확률 확인',
                        size: 11,
                        color: muted,
                      ),
                    ),
                    if (h.water)
                      const Icon(
                        Icons.water_drop_rounded,
                        color: mint,
                        size: 13,
                      ),
                    if (h.legends.isNotEmpty)
                      Tooltip(
                        message:
                            '전설 ${h.legends.length}종 합산 · 각 ${(h.legendPercent / h.legends.length).toStringAsFixed(3)}%',
                        child: label(
                          '전설 ${h.legendPercent}%',
                          color: gold,
                          size: 11,
                        ),
                      )
                    else if (h.water)
                      label('아름다움 +1', color: mint, size: 11)
                    else
                      label('일반 10종', color: mint, size: 11),
                  ],
                ),
              ],
            ),
            pad: 9,
          ),
        ),
        gap(8),
        Row(
          children: [
            Expanded(
              child: button(
                g.exploring ? '탐험 일시 정지' : '탐험 재개',
                () => act(() {
                  g.exploring = !g.exploring;
                  if (!g.exploring) g.focusing = false;
                }),
                height: 33,
              ),
            ),
            gap(7),
            if (g.enemy == null) ...[
              Expanded(
                child: button('체육관', () => openGyms(fromMap: true), height: 33),
              ),
              gap(7),
            ],
            Expanded(
              child: button(
                g.enemy == null ? '배틀로' : '배틀 이어가기',
                () => go(4),
                primary: true,
                height: 33,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget labGroup(int threshold, List<int> ids, String title) {
    final locked = g.badges[g.region] < threshold;
    return tile(
      Column(
        children: [
          Row(
            children: [
              label(title, size: 14),
              const Spacer(),
              label(
                locked
                    ? '배지 $threshold개 필요'
                    : '등록 ${ids.where(g.caught.contains).length} / ${ids.length}',
                size: 12,
                color: locked ? muted : mint,
              ),
            ],
          ),
          gap(9),
          Row(children: [for (final id in ids) localSprite(id)]),
        ],
      ),
      pad: 11,
    );
  }

  Widget research() {
    final group = researchLists[g.region];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        heading('${regions[g.region]} 연구소', button('돌아가기', back, height: 29)),
        gap(9),
        label('일반 야생에서 만날 수 없는 종을 모았어.', size: 13),
        gap(4),
        label('열린 목록 전체에서 한 마리를 같은 확률로 만나.', color: muted, size: 12),
        gap(14),
        labGroup(2, group.starters, '첫 파트너 후보'),
        gap(8),
        labGroup(4, group.extra, '연구소 추가 조우'),
        const Spacer(),
        Row(
          children: [
            label('지방 배지  ${g.badges[g.region]} / 8', size: 12, color: gold),
            const Spacer(),
            label('조우권  ${g.tickets} / 20', size: 12, color: mint),
          ],
        ),
        gap(8),
        button(
          g.wiped
              ? '센터로 이동'
              : g.badges[g.region] < 2
              ? '배지 2개부터 도전 가능'
              : '연구소 조우  ·  조우권 1장',
          g.wiped
              ? () => go(5)
              : g.canResearch
              ? () => act(() {
                  if (g.researchEncounter()) page = '';
                })
              : null,
          primary: true,
          height: 36,
        ),
      ],
    );
  }
}
