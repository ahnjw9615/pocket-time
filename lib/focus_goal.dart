part of 'main.dart';

class _GoalMeter extends StatelessWidget {
  const _GoalMeter({
    required this.minutes,
    required this.goal,
    this.editable = false,
    this.today = true,
  });

  final int minutes, goal;
  final bool editable, today;

  @override
  Widget build(BuildContext context) {
    final done = minutes >= goal;
    final color = editable
        ? gold
        : done
        ? const Color(0xff80edb1)
        : mint;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            if (done) ...[
              Icon(Icons.check_circle_rounded, size: 14, color: color),
              gap(3),
            ],
            Expanded(
              child: label(
                done
                    ? tr('목표 달성!')
                    : today
                    ? tr('오늘 목표')
                    : tr('완료일 목표'),
                size: editable ? 11 : 13,
              ),
            ),
            if (!editable) ...[
              label(tr('{0} / {1}분', [minutes, goal]), size: 12, color: muted),
              gap(10),
            ],
            label(
              '${(minutes * 100 ~/ goal).clamp(0, 100)}%',
              color: color,
              size: editable ? 12 : 13,
            ),
            if (editable)
              const Icon(
                Icons.chevron_right_rounded,
                size: 15,
                color: Colors.white,
              ),
          ],
        ),
        gap(5),
        bar(
          (minutes / goal).clamp(0, 1),
          color: color,
          height: editable ? 4 : 6,
        ),
        if (editable) ...[
          gap(3),
          label(tr('{0} / {1}분', [minutes, goal]), size: 11),
        ],
      ],
    );
  }
}

class _FocusGoal extends StatefulWidget {
  const _FocusGoal({
    required this.game,
    required this.cancel,
    required this.save,
    required this.saveError,
  });
  final Game game;
  final VoidCallback cancel;
  final ValueChanged<int> save;
  final bool saveError;

  @override
  State<_FocusGoal> createState() => _FocusGoalState();
}

class _FocusGoalState extends State<_FocusGoal> {
  late int minutes = widget.game.dailyGoal;

  @override
  Widget build(BuildContext context) {
    final g = widget.game;
    final remaining = minutes - g.focusedToday;
    Widget step(int delta) => Expanded(
      child: button(
        tr('{0}{1}분', [delta > 0 ? "+" : "", delta]),
        minutes + delta < 5 || minutes + delta > 1440
            ? null
            : () => setState(() => minutes += delta),
        height: 34,
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        heading(tr('하루 집중 목표')),
        gap(8),
        tile(
          Column(
            children: [
              _GoalMeter(minutes: g.focusedToday, goal: minutes),
              gap(18),
              label(tr('{0}분', [minutes]), size: 29, color: gold),
              gap(4),
              label(
                remaining <= 0
                    ? tr('오늘의 집중 목표를 달성했어!')
                    : tr('{0}분 탐험 {1}회 더 하면 목표 달성!', [
                        g.focusMinutes,
                        (remaining / g.focusMinutes).ceil(),
                      ]),
                size: 12,
                color: muted,
              ),
              gap(16),
              Row(
                children: [
                  step(-30),
                  gap(5),
                  step(-5),
                  gap(5),
                  step(5),
                  gap(5),
                  step(30),
                ],
              ),
            ],
          ),
        ),
        gap(14),
        Row(
          children: [
            for (final preset in [25, 50, 100, 200, 480]) ...[
              if (preset != 25) gap(5),
              Expanded(
                child: button(
                  tr('{0}분', [preset]),
                  () => setState(() => minutes = preset),
                  primary: minutes == preset,
                  height: 34,
                ),
              ),
            ],
          ],
        ),
        gap(14),
        label(tr('완료한 탐험만 그날의 집중 시간에 더해져.'), size: 12, color: muted),
        gap(4),
        label(tr('목표를 바꿔도 탐험 시간과 보상은 그대로야.'), size: 12, color: muted),
        const Spacer(),
        if (widget.saveError) ...[
          label(tr('저장 실패 · 다시 시도해 줘'), size: 12, color: red),
          gap(5),
        ],
        Row(
          children: [
            Expanded(child: button(tr('취소'), widget.cancel)),
            gap(),
            Expanded(
              flex: 2,
              child: button(
                tr('목표 저장'),
                () => widget.save(minutes),
                primary: true,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
