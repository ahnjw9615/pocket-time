part of 'main.dart';

class _GrowthReport extends StatefulWidget {
  const _GrowthReport({
    required this.library,
    required this.game,
    required this.header,
    required this.saveError,
    required this.acknowledge,
  });
  final Library library;
  final Game game;
  final Widget header;
  final bool saveError;
  final VoidCallback acknowledge;

  @override
  State<_GrowthReport> createState() => _GrowthReportState();
}

class _GrowthReportState extends State<_GrowthReport> {
  bool details = false;
  Game get game => widget.game;
  ExplorationRewards get rewards => game.rewards;

  @override
  Widget build(BuildContext context) {
    final members = game.party;
    final leader = members.first;
    final growth = rewards.growth[leader.serial];
    final order = [
      for (final m in members) ?rewards.growth[m.serial],
      for (final result in rewards.growth.values)
        if (!members.any((m) => m.serial == result.serial)) result,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: details ? 40 : 120,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (details)
                const ColoredBox(color: panel)
              else
                const CustomPaint(painter: Meadow()),
              if (!details) ...[
                Positioned(
                  bottom: 30,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: Portrait(
                      widget.library,
                      leader.id,
                      65,
                      shiny: leader.shiny,
                      onGround: true,
                    ),
                  ),
                ),
                Positioned(
                  left: 10,
                  right: 10,
                  bottom: 5,
                  child: Center(
                    child: badge(
                      '${leader.name}   ${_level(leader.permanentLevel, growth)}',
                      color: const Color(0xe5101024),
                      textColor: (growth?.levelsGained ?? 0) > 0
                          ? gold
                          : Colors.white,
                      size: 13,
                    ),
                  ),
                ),
              ],
              widget.header,
            ],
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(15, 10, 15, 14),
            child: Column(
              children: [
                Expanded(
                  child: details ? _partyList(order) : _summary(leader, growth),
                ),
                if (widget.saveError)
                  label('저장 실패 · 다시 확인해 줘', size: 11, color: red)
                else if (!details)
                  label(
                    rewards.partial
                        ? '업데이트 이후 적립분 · 완료 보너스 포함'
                        : '완료 보너스 ${game.completionBonus}pt 포함 · 지급 완료',
                    size: 11,
                    color: muted,
                  ),
                gap(9),
                Row(
                  children: [
                    if (order.isNotEmpty) ...[
                      Expanded(
                        child: button(
                          details ? '요약 보기' : '파티 성장  ${order.length}',
                          () => setState(() => details = !details),
                          height: 39,
                        ),
                      ),
                      gap(8),
                    ],
                    Expanded(
                      child: button(
                        '결과 확인',
                        widget.acknowledge,
                        primary: true,
                        height: 39,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  String _level(int level, ExplorationGrowth? result) {
    final gained = result?.levelsGained ?? 0;
    if (gained == 0) return 'Lv.$level';
    if (result!.startLevel + gained != level) return 'Lv.$level · 탐험 +$gained';
    return 'Lv.${level - gained} → Lv.$level';
  }

  Widget _summary(Member m, ExplorationGrowth? result) {
    final day = rewards.completedDay ?? game.today;
    final hint = game.nextEvolutionHint(m);
    final learned = rewards.growth.values.expand((r) => r.learned).toList();
    final others = learned.length - (result?.learned.length ?? 0);
    final tickets = rewards.tickets == 0 && game.tickets == 20
        ? '가득 참'
        : '+${rewards.tickets}장';
    Widget prize(IconData icon, Color color, String name, String amount) =>
        Expanded(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 16, color: color),
              gap(5),
              label(name, size: 12, color: muted),
              gap(7),
              Flexible(child: label(amount, size: 14, color: color)),
            ],
          ),
        );

    return Column(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (result != null)
          _XpMeter(result: result, maxFriendship: m.friendship == 255)
        else if (rewards.hasEarlier)
          _earlier()
        else
          label('이전 탐험의 개체별 기록이 없어.', color: muted, size: 12),
        if (hint != null) _note(Icons.auto_awesome_rounded, gold, hint),
        if (learned.isNotEmpty)
          _note(
            Icons.bolt_rounded,
            const Color(0xff83eaca),
            (result?.learned.isNotEmpty ?? false)
                ? '새 기술  ${moveDex[result!.learned.first]!.name}${learned.length > 1 ? " 외 ${learned.length - 1}개" : ""}'
                : '다른 파티원이 새 기술 $others개를 배웠어.',
          ),
        if (rewards.hasEarlier && result != null) _earlier(),
        SizedBox(
          height: 40,
          child: tile(
            Row(
              children: [
                prize(
                  Icons.star_rounded,
                  gold,
                  '포인트',
                  '+${digits(rewards.points)}pt',
                ),
                const SizedBox(
                  height: 18,
                  child: VerticalDivider(width: 1, color: line),
                ),
                prize(
                  Icons.confirmation_number_rounded,
                  const Color(0xff87efb3),
                  '조우권',
                  tickets,
                ),
              ],
            ),
            pad: 4,
          ),
        ),
        _GoalMeter(
          minutes: game.focusDays[day] ?? 0,
          goal: game.dailyGoal,
          today: day == game.today,
        ),
      ],
    );
  }

  Widget _note(IconData icon, Color color, String text) => Row(
    children: [
      Icon(icon, color: color, size: 15),
      gap(5),
      Expanded(child: label(text, size: 12, color: color)),
    ],
  );

  Widget _earlier() => label(
    '이전 파트너 합계  EXP +${digits(rewards.earlierXp)} · 친밀도 +${rewards.earlierFriendship}',
    size: 11,
    color: muted,
  );

  Widget _partyList(List<ExplorationGrowth> order) {
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        Row(
          children: [
            Expanded(child: label('파티 성장 기록', size: 15)),
            label('${order.length}마리', size: 12, color: muted),
          ],
        ),
        if (rewards.hasEarlier) ...[gap(8), _earlier()],
        for (final row in order) ...[gap(8), _member(row)],
      ],
    );
  }

  Widget _member(ExplorationGrowth row) {
    final member = game.party.where((m) => m.serial == row.serial).firstOrNull;
    final role = member == null
        ? '이전 멤버'
        : member == game.party.first
        ? '파트너'
        : '파티';
    final hint = member == null ? null : game.nextEvolutionHint(member);
    return tile(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Portrait(
                widget.library,
                row.species,
                36,
                shiny: row.shiny,
                icon: true,
              ),
              gap(),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    label(speciesName(row.species), size: 13),
                    label(
                      '$role · 개체 ${number(row.serial)}',
                      size: 10,
                      color: muted,
                    ),
                  ],
                ),
              ),
              label(
                _level(row.endLevel, row),
                color: row.levelsGained > 0 ? gold : mint,
                size: 12,
              ),
            ],
          ),
          gap(6),
          _XpMeter(result: row, maxFriendship: member?.friendship == 255),
          if (hint != null) ...[
            gap(7),
            _note(Icons.auto_awesome_rounded, gold, hint),
          ],
          for (final id in row.learned) ...[
            gap(6),
            _note(
              Icons.bolt_rounded,
              const Color(0xff83eaca),
              '새 기술  ${moveDex[id]!.name}',
            ),
          ],
        ],
      ),
      pad: 10,
    );
  }
}

class _XpMeter extends StatelessWidget {
  const _XpMeter({required this.result, required this.maxFriendship});
  final ExplorationGrowth result;
  final bool maxFriendship;

  @override
  Widget build(BuildContext context) {
    final xp = result.xp;
    final instant = MediaQuery.disableAnimationsOf(context) || xp == 0;
    Widget meter(double t) {
      final total = result.xpAt(t);
      final maxed = total >= Member.levelCost * 99;
      final portion = maxed
          ? 1.0
          : (total % Member.levelCost) / Member.levelCost;
      return bar(
        portion,
        height: 7,
        color: maxed ? gold : const Color(0xff80acff),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            label('EXP', color: mint, size: 12),
            gap(6),
            label(
              xp == 0 && result.endLevel == 100 ? '최대 레벨' : '+${digits(xp)}',
              size: 14,
            ),
            const Spacer(),
            const Icon(Icons.favorite_rounded, size: 14, color: red),
            gap(4),
            label('친밀도', size: 12, color: muted),
            gap(6),
            label(
              result.friendship > 0
                  ? '+${result.friendship}'
                  : maxFriendship
                  ? '최대'
                  : '누적 중',
              size: 12,
              color: red,
            ),
          ],
        ),
        gap(6),
        if (instant)
          meter(1)
        else
          TweenAnimationBuilder<double>(
            key: ObjectKey(result),
            tween: Tween(begin: 0, end: 1),
            curve: Curves.easeInOut,
            duration: Duration(milliseconds: 950 + result.levelsGained * 400),
            builder: (_, t, _) => meter(t),
          ),
      ],
    );
  }
}
