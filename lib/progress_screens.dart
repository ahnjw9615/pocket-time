part of 'main.dart';

extension _ProgressScreens on _ConsoleState {
  bool get showingProgress =>
      turnPlayback == null &&
      evolutionResult == null &&
      g.progressEvent != null;
  bool get showingEvent => showingProgress || showingEvolution;

  void saveDecision(void Function(VoidCallback) change) => refresh(() {
    g.tick(nowSeconds());
    try {
      change(() => lib.save(g.encode()));
      saveError = false;
    } on SqliteException {
      saveError = true;
    }
  });

  void confirmEvent(ProgressEvent event, {int? replace}) {
    if (!identical(event, g.progressEvent)) return;
    saveDecision((save) {
      if (g.confirmProgress(event, replace: replace, persist: save)) {
        lessonSlot = null;
      }
    });
  }

  Widget progressScreen(ProgressEvent event) {
    final m = event.member;
    final (title, icon, tint) = switch (event) {
      CatchReport() => (
        tr('포획 성공!'),
        Icons.check_circle_rounded,
        const Color(0xff80edb1),
      ),
      LevelReport() => (tr('레벨 업!'), Icons.arrow_circle_up_rounded, gold),
      MoveLesson() => (
        tr('새 기술 습득'),
        Icons.bolt_rounded,
        const Color(0xff83eaca),
      ),
    };
    final choice =
        event is MoveLesson && !event.equipped && g.party.contains(m);
    final next = g.remainingEvents > 1 || g.evolutionOffer != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(icon, size: 22, color: tint),
            gap(6),
            Expanded(child: label(title, color: tint, size: 18)),
            if (g.remainingEvents > 1)
              label(
                tr('남은 알림 {0}', [g.remainingEvents]),
                color: muted,
                size: 11,
              ),
          ],
        ),
        gap(10),
        Expanded(
          child: KeyedSubtree(
            key: ObjectKey(event),
            child: switch (event) {
              CatchReport() => _caught(event),
              LevelReport() => _levelUp(event),
              MoveLesson() => _lesson(event, choice),
            },
          ),
        ),
        if (saveError) ...[
          label(tr('저장 실패 · 다시 시도해 줘'), color: red, size: 12),
          gap(5),
        ],
        if (choice)
          Row(
            children: [
              Expanded(child: button(tr('나중에'), () => confirmEvent(event))),
              gap(),
              Expanded(
                flex: 2,
                child: button(
                  lessonSlot == null ? tr('바꿀 기술을 골라 줘') : tr('교체 확정'),
                  lessonSlot == null
                      ? null
                      : () => confirmEvent(event, replace: lessonSlot),
                  primary: true,
                ),
              ),
            ],
          )
        else
          button(
            next ? tr('다음') : tr('확인'),
            () => confirmEvent(event),
            primary: true,
          ),
      ],
    );
  }

  Widget _caught(CatchReport event) {
    final m = event.member;
    final slot = g.party.indexOf(m);
    final total = g.caught.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 156,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Stack(
              fit: StackFit.expand,
              children: [
                const CustomPaint(painter: Meadow()),
                Positioned(
                  top: 10,
                  left: 10,
                  child: badge('No.${number(m.id)}', color: ink),
                ),
                Positioned(
                  top: 10,
                  right: 10,
                  child: BallIcon(event.ball, size: 24),
                ),
                Positioned(
                  bottom: 44,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: Portrait(
                      lib,
                      m.id,
                      94,
                      shiny: m.shiny,
                      onGround: true,
                    ),
                  ),
                ),
                Positioned(
                  bottom: 10,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: badge(
                      '${m.name}   Lv.${m.permanentLevel}',
                      size: 15,
                      color: ink,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        gap(9),
        Row(
          children: [
            types(catalog[m.id].types),
            const Spacer(),
            label(tr('{0} 성격', [m.natureName]), color: muted, size: 12),
            gap(10),
            label(m.ability.displayName, color: mint, size: 12),
          ],
        ),
        gap(10),
        tile(
          Column(
            children: [
              Row(
                children: [
                  Icon(
                    Icons.menu_book_rounded,
                    color: event.first ? gold : mint,
                    size: 18,
                  ),
                  gap(6),
                  Expanded(
                    child: label(
                      event.first ? tr('도감 첫 등록!') : tr('이미 등록한 포켓몬'),
                      color: event.first ? gold : mint,
                    ),
                  ),
                  label('$total / $speciesCount', size: 12),
                ],
              ),
              gap(9),
              TweenAnimationBuilder<double>(
                tween: Tween(
                  begin: (total - (event.first ? 1 : 0)) / speciesCount,
                  end: total / speciesCount,
                ),
                duration: Duration(
                  milliseconds: MediaQuery.disableAnimationsOf(context)
                      ? 0
                      : 450,
                ),
                builder: (_, progress, _) =>
                    bar(progress, color: gold, height: 6),
              ),
            ],
          ),
        ),
        const Spacer(),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              slot < 0 ? Icons.inventory_2_rounded : Icons.groups_rounded,
              size: 17,
              color: mint,
            ),
            gap(6),
            Flexible(
              child: label(
                slot < 0
                    ? tr('파티가 가득 차서 보관함으로 보냈어.')
                    : tr('파티 {0}번째 자리에 합류했어!', [slot + 1]),
                size: 13,
              ),
            ),
          ],
        ),
        const Spacer(),
      ],
    );
  }

  Widget _profile(Member m, Widget trailing) => Row(
    children: [
      Portrait(lib, m.id, 49, shiny: m.shiny, icon: true),
      gap(8),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            label(m.name, size: 15),
            gap(4),
            label(tr('개체 {0}', [number(m.serial)]), size: 11, color: muted),
          ],
        ),
      ),
      trailing,
    ],
  );

  Widget _levelUp(LevelReport report) {
    final m = report.member;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        tile(
          _profile(
            m,
            badge(
              'Lv.${report.from} → Lv.${report.to}',
              size: 14,
              textColor: gold,
            ),
          ),
          pad: 9,
        ),
        gap(10),
        Expanded(
          child: tile(
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              curve: Curves.easeOutCubic,
              duration: Duration(
                milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 650,
              ),
              builder: (_, t, _) => Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (final stat in Stat.values) _statLine(report, stat, t),
                ],
              ),
            ),
          ),
        ),
        gap(10),
        label(
          g.nextEvolutionHint(m) ?? tr('영구 레벨 기준 능력치'),
          size: 12,
          color: mint,
        ),
        gap(11),
      ],
    );
  }

  Widget _statLine(LevelReport report, Stat stat, double progress) {
    final i = stat.index;
    final before = report.before[i],
        after = report.after[i],
        gain = after - before;
    final value = before + gain * progress;
    final high = report.after.reduce(math.max);
    final hue = stat == Stat.hp ? const Color(0xff75dfa0) : mint;
    return Row(
      children: [
        SizedBox(width: 63, child: label(stat.label, size: 12)),
        Expanded(child: bar(value / high, height: 6, color: hue)),
        SizedBox(
          width: 40,
          child: Align(
            alignment: Alignment.centerRight,
            child: label('$before', color: muted, size: 12),
          ),
        ),
        gap(5),
        const Icon(Icons.arrow_forward_rounded, size: 13, color: muted),
        SizedBox(
          width: 35,
          child: Align(
            alignment: Alignment.centerRight,
            child: label('${value.round()}', size: 13),
          ),
        ),
        gap(9),
        SizedBox(
          width: 40,
          child: Center(
            child: badge('+$gain', textColor: gain > 0 ? gold : muted),
          ),
        ),
      ],
    );
  }

  Widget _lesson(MoveLesson event, bool choice) {
    final m = event.member, move = event.move;
    final chosen = lessonSlot;
    final accuracy = move.accuracy > 0
        ? tr('명중 {0}%', [move.accuracy])
        : tr('필중');
    final description = '${move.detail(m)}  ·  $accuracy  ·  PP ${move.maxPp}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _profile(m, badge('Lv.${m.permanentLevel}', textColor: mint)),
        gap(8),
        tile(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  types(move.typeFor(m)),
                  gap(3),
                  Expanded(child: label(move.name, size: 16, color: gold)),
                  label(move.kind.label, size: 12, color: muted),
                ],
              ),
              gap(7),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: label(description, size: 12),
              ),
            ],
          ),
          stroke: Color(affinity[move.typeFor(m)] ?? 0xff53587c),
        ),
        if (choice) ...[
          gap(11),
          label(tr('교체할 기술 선택'), size: 13, color: mint),
          gap(6),
          for (int offset in [0, 2]) ...[
            Row(
              children: [
                for (int i = offset; i < offset + 2; i++) ...[
                  if (i != offset) gap(6),
                  Expanded(child: _lessonSlot(m, i)),
                ],
              ],
            ),
            gap(6),
          ],
          const Spacer(),
          if (chosen != null)
            label(
              '${m.moves[chosen].name}  →  ${move.name}',
              size: 13,
              color: gold,
            )
          else
            label(tr('지금 교체하지 않아도 기술 관리에서 쓸 수 있어.'), size: 12, color: muted),
          gap(5),
          label(tr('교체한 기술과 남은 PP는 그대로 보관돼.'), size: 11, color: muted),
        ] else ...[
          const Spacer(),
          Center(
            child: Icon(
              event.equipped
                  ? Icons.check_circle_rounded
                  : Icons.inventory_2_rounded,
              size: 34,
              color: mint,
            ),
          ),
          gap(10),
          Center(
            child: label(
              event.equipped
                  ? tr('배틀 기술에 장착했어!')
                  : tr('보관함에서 파티로 데려오면 장착할 수 있어.'),
            ),
          ),
          gap(7),
          Center(
            child: label(tr('파티의 기술 관리에서 다시 바꿀 수 있어.'), size: 12, color: muted),
          ),
          const Spacer(),
        ],
        gap(12),
      ],
    );
  }

  Widget _lessonSlot(Member m, int i) {
    final move = m.moves[i], chosen = lessonSlot == i;
    return click(
      tile(
        Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: label(
                    move.name,
                    size: 13,
                    color: chosen ? gold : Colors.white,
                  ),
                ),
                if (chosen)
                  const Icon(Icons.check_circle_rounded, color: gold, size: 14),
              ],
            ),
            gap(5),
            Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: types(move.typeFor(m)),
                  ),
                ),
                label(
                  'PP ${m.moves.pp(move.id)}/${move.maxPp}',
                  size: 10,
                  color: muted,
                ),
              ],
            ),
          ],
        ),
        pad: 8,
        stroke: chosen ? gold : line,
        color: chosen ? raised : panel,
      ),
      () => refresh(() => lessonSlot = i),
      tip: '${move.name} · ${move.kind.label} · ${move.detail(m)}',
    );
  }
}
