part of 'main.dart';

extension _MoveScreens on _ConsoleState {
  void openMoves(Member m) => act(() {
    moveReturn = page;
    page = 'moves';
    m.moves.hasNew = false;
  });

  Widget moveGrid(Member m, {Member? target}) {
    Widget card(int index) {
      if (index >= m.moves.length) {
        return tile(
          Center(child: label(tr('빈 기술 칸'), color: muted, size: 11)),
          color: ink,
          stroke: raised,
          pad: 0,
        );
      }
      final move = m.moves[index];
      final type = target == null ? move.typeFor(m) : g.battleType(move);
      final pp = m.moves.pp(move.id);
      final factor = target != null && move.damaging ? g.matchup(move) : null;
      final bonus =
          move.sameType(m) && move.fixedDamage(m, target ?? m) == null;
      final detail = [
        '${move.name} · ${term(type)} · ${move.kind.label}',
        move.detail(m, target),
        if (m.held?.boosts(move.kind) == true &&
            m.ability != Ability.klutz &&
            move.fixedDamage(m, target ?? m) == null &&
            !move.retaliation &&
            !move.knockout &&
            move.id != 149)
          m.held!.effect,
        if (bonus)
          m.ability == Ability.adaptability ? tr('자속 ×2') : tr('자속 ×1.5'),
        if (target != null)
          tr('명중 {0}%', [g.hitChance(move)])
        else if (move.accuracy > 0)
          tr('명중 {0}%', [move.accuracy]),
        if (move.priority != 0)
          tr('우선도 {0}{1}', [move.priority > 0 ? "+" : "", move.priority]),
        if (move.hits > 1)
          move.hits == 5 ? tr('2~5회 공격') : tr('{0}회 공격', [move.hits]),
        if (move.charge) tr('첫 턴 준비'),
        if (move.recharge) tr('다음 턴 휴식'),
        if (move.chance > 0 && move.ailment > 0 && move.ailment <= 5)
          '${move.summary} ${move.chance}%',
        if (factor != null) tr('상성 ×{0}', [_multiplier(factor)]),
      ].join(' · ');
      final body = tile(
        Column(
          mainAxisAlignment: MainAxisAlignment.center,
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
                        types(type),
                        label(move.kind.label, size: 10, color: muted),
                      ],
                    ),
                  ),
                ),
                gap(3),
                label(
                  'PP $pp/${move.maxPp}',
                  size: 10,
                  color: pp == 0 ? red : muted,
                ),
              ],
            ),
            gap(4),
            Row(
              children: [
                Expanded(child: label(move.name, size: 13)),
                if (factor != null)
                  label(
                    factor == 0 ? tr('무효') : '×${_multiplier(factor)}',
                    size: 12,
                    color: factor > 1
                        ? gold
                        : factor < 1
                        ? red
                        : muted,
                  ),
                if (target != null && !move.damaging)
                  label(move.summary, size: 10, color: mint),
                if (target == null && bonus)
                  label(tr('자속'), size: 10, color: mint),
              ],
            ),
          ],
        ),
        stroke: Color(affinity[type] ?? 0xff53587c),
        pad: 7,
      );
      if (target == null) return Tooltip(message: detail, child: body);
      return click(
        body,
        !g.canUse(move) ? null : () => playTurn(() => g.attack(index)),
        tip: detail,
      );
    }

    return Column(
      children: [
        for (int i = 0; i < 4; i += 2) ...[
          if (i > 0) gap(6),
          SizedBox(
            height: 54,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: card(i)),
                gap(6),
                Expanded(child: card(i + 1)),
              ],
            ),
          ),
        ],
      ],
    );
  }

  String _multiplier(double value) =>
      value == value.truncate() ? value.toInt().toString() : value.toString();

  Widget moveManager(Member m) {
    final set = m.moves;
    final levels = {for (final (level, id) in learnsets[m.id]) id: level};
    final choices = set.reserve.toList().reversed;
    final future = levels.keys.where((id) => !set.unlocked(id));
    final locked = g.enemy != null;
    Widget entry(Move move, bool upcoming) {
      final level = levels[move.id];
      final usable = !upcoming && !locked;
      final row = tile(
        Row(
          children: [
            SizedBox(
              width: 47,
              child: label(
                set.fromMachine(move.id)
                    ? tr('머신')
                    : level == null
                    ? tr('진화 전')
                    : 'Lv.$level',
                color: upcoming ? muted : mint,
                size: 11,
              ),
            ),
            types(move.typeFor(m)),
            gap(3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  label(
                    move.name,
                    size: 13,
                    color: upcoming ? muted : Colors.white,
                  ),
                  gap(2),
                  label(
                    '${move.kind.label} · ${move.detail(m)}',
                    size: 10,
                    color: muted,
                  ),
                ],
              ),
            ),
            gap(3),
            label(
              upcoming
                  ? 'PP ${move.maxPp}'
                  : 'PP ${set.pp(move.id)}/${move.maxPp}',
              color: muted,
              size: 10,
            ),
            gap(6),
            Icon(
              upcoming || locked
                  ? Icons.lock_outline_rounded
                  : Icons.swap_horiz_rounded,
              size: 16,
              color: usable ? mint : muted,
            ),
          ],
        ),
        pad: 8,
        color: upcoming ? ink : panel,
        stroke: upcoming ? raised : line,
      );
      return Padding(
        padding: const EdgeInsets.only(bottom: 5),
        child: usable
            ? click(
                row,
                () => refresh(() {
                  selectedMove = move;
                  replaceSlot = -1;
                  page = 'replaceMove';
                }),
                tip: tr('{0} 장착', [move.name]),
              )
            : row,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        heading(
          tr('{0}  ·  기술 관리', [m.name]),
          button(tr('돌아가기'), back, height: 29),
        ),
        gap(7),
        moveGrid(m),
        gap(10),
        label(
          locked
              ? tr('배틀을 마치면 기술을 교체할 수 있어.')
              : choices.isEmpty
              ? tr('레벨이 오르면 빈 칸부터 자동으로 배워.')
              : tr('아래에서 배틀에 넣을 기술을 골라 줘.'),
          size: 12,
          color: locked ? gold : mint,
        ),
        gap(7),
        Expanded(
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              if (choices.isNotEmpty) ...[
                label(tr('교체 가능  {0}', [choices.length]), size: 12),
                gap(5),
                for (final move in choices) entry(move, false),
              ],
              if (future.isNotEmpty) ...[
                gap(5),
                label(tr('앞으로 배울 기술'), size: 12, color: muted),
                gap(5),
                for (final id in future) entry(moveDex[id]!, true),
              ] else ...[
                gap(10),
                Center(
                  child: label(
                    tr('레벨로 배울 기술을 모두 익혔어.'),
                    size: 12,
                    color: muted,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget movePicker(Member m, {bool machine = false}) {
    final set = m.moves;
    final next = selectedMove;
    final empty = machine && set.length < 4;
    final ready =
        (!machine || g.canTeach(m, next.id)) &&
        (empty || replaceSlot >= 0) &&
        g.enemy == null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        heading(
          empty ? tr('빈 칸에 기술 학습') : tr('교체할 기술 선택'),
          badge(m.name, textColor: mint),
        ),
        gap(6),
        tile(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  types(next.typeFor(m)),
                  gap(4),
                  Expanded(child: label(next.name, size: 15)),
                  label(
                    'PP ${machine ? next.maxPp : set.pp(next.id)} / ${next.maxPp}',
                    size: 12,
                    color: mint,
                  ),
                ],
              ),
              gap(5),
              label(
                '${next.kind.label}  ·  ${next.detail(m)}',
                size: 12,
                color: muted,
              ),
            ],
          ),
          pad: 10,
          stroke: blue,
        ),
        gap(8),
        label(
          machine
              ? tr('확정하면 기술머신 1개를 사용해. 기존 기술과 PP는 유지돼.')
              : tr('뺀 기술은 남은 PP 그대로 다시 넣을 수 있어.'),
          size: machine ? 11 : 12,
          color: machine ? gold : muted,
        ),
        gap(8),
        if (empty)
          tile(
            Row(
              children: [
                const Icon(
                  Icons.add_circle_outline_rounded,
                  size: 18,
                  color: mint,
                ),
                gap(),
                label(
                  tr('{0}번째 칸  ·  {1}', [set.length + 1, next.name]),
                  size: 13,
                ),
              ],
            ),
            stroke: mint,
          )
        else
          for (final (i, move) in set.equipped.indexed) ...[
            click(
              tile(
                Row(
                  children: [
                    Icon(
                      i == replaceSlot
                          ? Icons.check_circle
                          : Icons.radio_button_unchecked,
                      color: i == replaceSlot ? mint : muted,
                      size: 16,
                    ),
                    gap(),
                    types(move.typeFor(m)),
                    gap(3),
                    Expanded(child: label(move.name, size: 13)),
                    label(move.kind.label, color: muted, size: 11),
                    gap(10),
                    label('PP ${set.pp(move.id)}/${move.maxPp}', size: 11),
                  ],
                ),
                pad: 9,
                stroke: i == replaceSlot ? mint : line,
                color: i == replaceSlot ? const Color(0xff30385c) : panel,
              ),
              () => refresh(() => replaceSlot = i),
            ),
            gap(5),
          ],
        const Spacer(),
        Row(
          children: [
            Expanded(child: button(tr('취소'), back, height: 34)),
            gap(),
            Expanded(
              flex: 2,
              child: button(
                machine ? tr('학습 확정') : tr('교체 확정'),
                !ready
                    ? null
                    : () => act(() {
                        if (machine) {
                          if (page == 'teach' &&
                              g.teach(
                                m,
                                next.id,
                                replace: empty ? null : replaceSlot,
                              )) {
                            receipt = tr('{0}  ·  {1} 학습 완료', [
                              m.name,
                              next.name,
                            ]);
                            page = '';
                          }
                          return;
                        }
                        if (page == 'replaceMove' &&
                            g.replaceMove(m, replaceSlot, next.id)) {
                          page = 'moves';
                        }
                      }),
                height: 34,
                primary: true,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
