part of 'main.dart';

const _beatMs = 1050;

double _phase(double t, double start, double end) =>
    ((t - start) / (end - start)).clamp(0.0, 1.0);

extension _BattleStage on _ConsoleState {
  Widget battleStage(BattleView view, {BattleStep? step, double t = 0}) {
    final impact = _phase(t, .30, .74);
    final active = step?.player;
    return SizedBox(
      height: 180,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Stack(
          children: [
            const Positioned.fill(
              child: RepaintBoundary(
                child: CustomPaint(painter: BattleLandscape()),
              ),
            ),
            for (final mine in [false, true]) _battler(view, step, mine, t),
            for (final mine in [false, true])
              Positioned(
                left: mine ? null : 7,
                right: mine ? 7 : null,
                top: mine ? null : 7,
                bottom: mine ? 7 : null,
                width: 194,
                height: 78,
                child: _vitals(view, step, mine, active == mine, impact),
              ),
            if (step?.toss case final toss?) _BallFlight(toss, t),
          ],
        ),
      ),
    );
  }

  Widget _vitals(
    BattleView view,
    BattleStep? step,
    bool mine,
    bool active,
    double progress,
  ) {
    final entry = active && step?.kind == BattleStepKind.entry;
    final before = view.side(mine);
    final after = step?.after.side(mine) ?? before;
    final m = entry || progress > .5 ? after : before;
    final startHp = entry ? after.hp : before.hp;
    final hp =
        startHp + (after.hp - startHp) * Curves.easeInOut.transform(progress);
    final trail =
        startHp +
        (after.hp - startHp) *
            Curves.easeInOut.transform(_phase(progress, .45, 1));
    final fill = hp / m.maxHp;
    final tint = mine ? mint : const Color(0xffffba9b);
    final caption = mine
        ? tr('내 편')
        : (entry ? step!.after : view).opponentLabel;
    return tile(
      Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 17,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Row(
                children: [
                  label(caption, size: 10, color: tint),
                  gap(5),
                  label(m.name, size: 13),
                  gap(5),
                  label('Lv.${m.level}', size: 10, color: muted),
                  if (m.status != Status.healthy) ...[
                    gap(4),
                    label(m.status.label, size: 10, color: gold),
                  ],
                ],
              ),
            ),
          ),
          SizedBox(
            height: 7,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  const ColoredBox(color: Color(0xff080d1e)),
                  if (startHp > after.hp)
                    FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: trail / m.maxHp,
                      child: const ColoredBox(color: Color(0xffffc875)),
                    ),
                  FractionallySizedBox(
                    key: ValueKey(mine ? 'player-health' : 'opponent-health'),
                    alignment: Alignment.centerLeft,
                    widthFactor: fill,
                    child: ColoredBox(
                      color: fill < .25
                          ? coral
                          : fill < .5
                          ? gold
                          : const Color(0xff63db90),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Row(
            children: [
              label('HP', size: 10, color: muted),
              gap(5),
              label('${hp.round()} / ${m.maxHp}', size: 11),
              gap(3),
              Expanded(
                child: FittedBox(
                  alignment: Alignment.centerRight,
                  fit: BoxFit.scaleDown,
                  child: types(m.types),
                ),
              ),
            ],
          ),
          Row(
            children: [
              Expanded(child: label(m.trait, size: 10, color: mint)),
              label(tr('스피드 {0}', [m.speed]), size: 10, color: muted),
            ],
          ),
        ],
      ),
      color: const Color(0xee111529),
      stroke: active ? tint : const Color(0x665f79a7),
      pad: 7,
    );
  }

  Widget _battler(BattleView view, BattleStep? step, bool mine, double t) {
    final acting = step?.player == mine;
    final entry = acting && step?.kind == BattleStepKind.entry;
    final m = entry ? step!.after.side(mine) : view.side(mine);
    final endHp = step?.after.side(mine).hp ?? m.hp;
    final delta = endHp - m.hp;
    final diameter = battleSize(m.id).clamp(60.0, mine ? 86.0 : 76.0);
    final direction = mine ? 1.0 : -1.0;
    final strike = acting && step?.move != null && !step!.move!.targetsSelf;
    final windUp = strike ? math.sin(math.pi * _phase(t, .03, .23)) : 0.0;
    final lunge = strike ? math.sin(math.pi * _phase(t, .18, .47)) : 0.0;
    final hit = _phase(t, .30, .59);
    final recoil = delta < 0 ? math.sin(hit * math.pi * 5) * (1 - hit) : 0.0;
    final fall = endHp == 0 ? _phase(t, .75, .98) : 0.0;
    final appear = entry ? Curves.easeOut.transform(_phase(t, 0, .36)) : 1.0;
    final pulse = acting && step?.move?.targetsSelf == true
        ? math.sin(math.pi * _phase(t, .05, .44))
        : 0.0;
    final x =
        direction * (lunge * 21 - windUp * 5 - recoil * 8 - (1 - appear) * 24);
    final y = (mine ? -1 : 1) * lunge * 9 - pulse * 7 + 20 * fall * fall;
    final popup = _phase(t, .32, .90);
    final cx = mine ? 68.0 : 270.0;
    final base = mine ? 158.0 : 80.0;
    final toss = mine ? null : step?.toss;
    final visible = toss == null ? 1.0 : toss.targetScale(t);
    return Positioned.fill(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: cx - diameter / 2 + x,
            top: base - diameter + y,
            child: Opacity(
              opacity: m.hp == 0 ? 0 : (1 - fall) * appear * visible,
              child: Transform.scale(
                scale: visible,
                child: Transform.flip(
                  flipX: mine,
                  child: Portrait(
                    lib,
                    m.id,
                    diameter,
                    shiny: m.shiny,
                    onGround: true,
                  ),
                ),
              ),
            ),
          ),
          if (!mine && m.shiny && visible == 1)
            Positioned(
              left: cx - 69,
              top: base - diameter / 2 - 50,
              width: 138,
              height: 100,
              child: IgnorePointer(
                child: CustomPaint(
                  painter: StarBurst(glint, diameter, compact: true),
                ),
              ),
            ),
          if (delta < 0 && hit > 0 && hit < 1)
            Positioned(
              left: cx - direction * 16 - 16,
              top: base - diameter * .6 - 16,
              child: Opacity(
                opacity: 1 - hit,
                child: Transform.scale(
                  scale: 0.6 + hit,
                  child: const CustomPaint(
                    size: Size.square(32),
                    painter: HitSpark(),
                  ),
                ),
              ),
            ),
          if (delta != 0 && popup > 0 && popup < 1)
            Positioned(
              left: cx + (mine ? 15 : -62),
              top: base - 56 - Curves.easeOut.transform(popup) * 19,
              child: Opacity(
                opacity: 1 - _phase(popup, .77, 1),
                child: badge(
                  delta < 0 ? '$delta' : '+$delta',
                  color: delta < 0
                      ? const Color(0xffb33749)
                      : const Color(0xff15754c),
                  size: 14,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget replayTurn(List<BattleStep> steps) {
    void finish() {
      if (mounted && identical(turnPlayback, steps)) {
        refresh(() => turnPlayback = null);
      }
    }

    final durations = [
      for (final step in steps) step.toss?.durationMs ?? _beatMs,
    ];
    final total = durations.reduce((a, b) => a + b);
    return TweenAnimationBuilder<double>(
      key: ObjectKey(steps),
      tween: Tween(begin: 0.0, end: total.toDouble()),
      duration: Duration(milliseconds: total),
      onEnd: finish,
      builder: (_, progress, child) {
        var i = 0;
        var elapsed = progress;
        while (i < steps.length - 1 && elapsed >= durations[i]) {
          elapsed -= durations[i++];
        }
        final t = elapsed / durations[i];
        final current = steps[i];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            battleStage(current.before, step: current, t: t),
            gap(7),
            Row(
              children: [
                label(
                  tr('턴 {0}', [current.before.turn]),
                  size: 12,
                  color: mint,
                ),
                gap(10),
                Expanded(child: bar(progress / total, height: 4, color: mint)),
                gap(10),
                click(
                  SizedBox(
                    height: 31,
                    child: Row(
                      children: [
                        label(tr('건너뛰기'), size: 11, color: muted),
                        const Icon(
                          Icons.fast_forward_rounded,
                          color: muted,
                          size: 18,
                        ),
                      ],
                    ),
                  ),
                  finish,
                ),
              ],
            ),
            gap(8),
            if (i > 0) ...[_turnLine(steps[i - 1], 1, past: true), gap(7)],
            _turnLine(current, t),
          ],
        );
      },
    );
  }

  Widget _turnLine(BattleStep step, double t, {bool past = false}) {
    final mine = step.player;
    final actor = step.after.side(mine);
    final hue = mine ? mint : const Color(0xffffba9b);
    final title = switch (step.kind) {
      BattleStepKind.entry => tr('교체'),
      BattleStepKind.ball => tr('볼 던지기'),
      BattleStepKind.item => tr('도구 사용'),
      BattleStepKind.residual => tr('턴 종료 효과'),
      BattleStepKind.action => step.move?.name ?? tr('행동 불가'),
    };
    final deltas = <String>[];
    if (step.kind != BattleStepKind.entry) {
      for (final side in [!mine, mine]) {
        final m = step.after.side(side);
        final n = m.hp - step.before.side(side).hp;
        if (n != 0) {
          deltas.add(
            '${m.name} HP ${n > 0 ? '+' : ''}$n${m.hp == 0 ? tr(' · 기절') : ''}',
          );
        }
      }
    }
    final detail =
        step.toss?.caption(t) ??
        (deltas.isNotEmpty && step.kind != BattleStepKind.residual
            ? deltas.join('  ·  ')
            : step.details.lastOrNull?.replaceAll('−', '-') ??
                  deltas.join('  ·  '));
    return Opacity(
      opacity: past ? .65 : 1,
      child: tile(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                badge(mine ? tr('내 편') : tr('상대'), textColor: hue),
                gap(7),
                Expanded(child: label(actor.name, size: 13)),
                label(title, size: 14, color: hue),
              ],
            ),
            gap(8),
            Opacity(
              opacity: step.toss != null ? 1 : _phase(t, .29, .38),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: label(detail, size: 12, color: const Color(0xffe4e9ff)),
              ),
            ),
          ],
        ),
        stroke: past ? line : hue,
        pad: 11,
      ),
    );
  }
}
