part of 'main.dart';

typedef _Vitals = ({int hp, int pp});

class _Clinic extends StatefulWidget {
  const _Clinic({
    required this.game,
    required this.library,
    required this.onHeal,
    required this.openBox,
  });

  final Game game;
  final Library library;
  final VoidCallback onHeal, openBox;

  @override
  State<_Clinic> createState() => _ClinicState();
}

class _ClinicState extends State<_Clinic> {
  _Vitals? _before;

  Game get game => widget.game;
  _Vitals get _current => (
    hp: game.party.fold(0, (sum, m) => sum + m.hp),
    pp: game.party.fold(0, (sum, m) => sum + m.moves.remaining),
  );

  void _treat() {
    if (!game.canHeal) return;
    final before = _current;
    // Apply and save once, even when the player leaves during the animation.
    widget.onHeal();
    setState(() => _before = before);
  }

  @override
  Widget build(BuildContext context) {
    final before = _before;
    final current = _current;
    if (before == null || MediaQuery.disableAnimationsOf(context)) {
      return _screen(current, 1);
    }
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 1200 + game.party.length * 100),
      builder: (_, t, _) {
        final fill = const Interval(.42, .92).transform(t);
        final shown = (
          hp: before.hp + ((current.hp - before.hp) * fill).round(),
          pp: before.pp + ((current.pp - before.pp) * fill).round(),
        );
        return _screen(shown, t);
      },
    );
  }

  Widget _screen(_Vitals values, double t) {
    final party = game.party;
    final active = t < 1;
    final hurt = party.where((m) => m.hurt).length;
    final (first, second, action) = switch (game) {
      _ when active => (tr('포켓몬을 맡아 드릴게요.'), tr('잠시만 기다려 주세요!'), tr('회복 중…')),
      _ when game.enemy != null => (
        tr('아직 배틀이 진행 중이에요.'),
        tr('배틀이 끝나면 다시 찾아와 주세요.'),
        tr('배틀 중에는 치료할 수 없어'),
      ),
      _ when _before != null => (
        tr('기다려 주셔서 감사합니다!'),
        party.length == 1
            ? tr('{0}의 기운이 돌아왔어요!', [party.first.name])
            : tr('포켓몬 {0}마리 모두 건강해졌어요.', [party.length]),
        tr('회복 완료!'),
      ),
      _ when hurt == 0 => (
        tr('어서 오세요! 포켓몬센터입니다.'),
        party.length == 1
            ? tr('{0}의 몸 상태가 아주 좋네요!', [party.first.name])
            : tr('포켓몬 {0}마리 모두 건강하네요!', [party.length]),
        tr('모두 건강해!'),
      ),
      _ when game.fee == 0 => (
        tr('포켓몬이 모두 쓰러졌네요!'),
        tr('지금 바로 무료로 치료해 드릴게요.'),
        tr('무료 긴급 치료'),
      ),
      _ when !game.canHeal => (
        tr('치료비는 파티 전체에 {0}pt예요.', [game.fee]),
        tr('탐험으로 포인트를 모아 오세요.'),
        tr('포인트 부족  ·  {0} pt', [game.fee]),
      ),
      _ => (
        tr('어서 오세요! 포켓몬센터입니다.'),
        tr('지친 포켓몬 {0}마리를 회복시켜 드릴까요?', [hurt]),
        tr('회복하기  ·  {0} pt', [game.fee]),
      ),
    };

    Widget gauge(String name, int value, int total, Color color) => Expanded(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              label(name, color: color, size: 12),
              gap(4),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: label('$value / $total', size: 12),
                ),
              ),
            ],
          ),
          gap(5),
          bar(total == 0 ? 1 : value / total, color: color, height: 6),
        ],
      ),
    );
    final healthy = !active && hurt == 0 && game.enemy == null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ClinicMap(
          library: widget.library,
          partner: party.first,
          count: party.length,
          progress: t,
          openBox: widget.openBox,
        ),
        gap(5),
        _dialogue(first, second),
        Expanded(
          child: Row(
            children: [
              gauge(
                'HP',
                values.hp,
                party.fold(0, (n, m) => n + m.maxHp),
                const Color(0xff67d892),
              ),
              gap(14),
              gauge(
                'PP',
                values.pp,
                party.fold(0, (n, m) => n + m.moves.capacity),
                const Color(0xff86baff),
              ),
              gap(14),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 92),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: wallet(game.points),
                ),
              ),
            ],
          ),
        ),
        Row(
          children: [
            Expanded(
              flex: 2,
              child: button(
                tr('PC 보관함'),
                widget.openBox,
                icon: Icons.computer_rounded,
                height: 39,
              ),
            ),
            gap(),
            Expanded(
              flex: 3,
              child: healthy
                  ? Container(
                      height: 39,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(9),
                        color: const Color(0xff16352e),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.check_circle_rounded,
                            color: Color(0xff78e2ad),
                            size: 16,
                          ),
                          gap(6),
                          Flexible(
                            child: label(
                              action,
                              color: const Color(0xff8eebbb),
                              size: 13,
                            ),
                          ),
                        ],
                      ),
                    )
                  : button(
                      action,
                      game.canHeal ? _treat : null,
                      primary: true,
                      height: 39,
                      accent: const Color(0xffcf3950),
                    ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _dialogue(String first, String second) => Container(
    height: 64,
    padding: const EdgeInsets.symmetric(horizontal: 13),
    decoration: BoxDecoration(
      color: const Color(0xfffffef5),
      border: Border.all(color: const Color(0xff8394b2), width: 3),
      borderRadius: BorderRadius.circular(9),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        label(first, color: const Color(0xff35304b)),
        gap(4),
        label(second, color: const Color(0xff35304b)),
      ],
    ),
  );
}

class _ClinicMap extends StatelessWidget {
  const _ClinicMap({
    required this.library,
    required this.partner,
    required this.count,
    required this.progress,
    required this.openBox,
  });

  final Library library;
  final Member partner;
  final int count;
  final double progress;
  final VoidCallback openBox;

  @override
  Widget build(BuildContext context) {
    final treating = progress < 1;
    final loaded = (progress * count / .4).ceil().clamp(0, count);
    final lit = progress >= .4 && progress < .9 && (progress * 8).floor().isOdd;
    // Map, sprites and hit targets all use the original 240 × 160 tile grid.
    return AspectRatio(
      aspectRatio: 240 / 160,
      child: FittedBox(
        child: SizedBox(
          width: 240,
          height: 160,
          child: Stack(
            children: [
              Positioned.fill(
                child: Image.asset(
                  'assets/center.png',
                  filterQuality: FilterQuality.none,
                  semanticLabel: tr('포켓몬센터'),
                ),
              ),
              const Positioned(
                left: 118,
                top: 32,
                width: 20,
                height: 21,
                child: CustomPaint(painter: CenterNurse()),
              ),
              if (treating)
                for (var i = 0; i < loaded; i++)
                  Positioned(
                    left: 96 + i % 3 * 5.0,
                    top: 34 + i ~/ 3 * 7.0,
                    child: lit
                        ? const DecoratedBox(
                            decoration: BoxDecoration(
                              color: Color(0xfffff7aa),
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: Color(0xffff8257),
                                  blurRadius: 3,
                                  spreadRadius: 1,
                                ),
                              ],
                            ),
                            child: SizedBox.square(dimension: 5),
                          )
                        : const BallIcon(0, size: 5),
                  )
              else ...[
                Positioned(
                  left: 118,
                  top: 88,
                  child: Container(
                    width: 20,
                    height: 5,
                    decoration: const ShapeDecoration(
                      shape: StadiumBorder(),
                      color: Color(0x503c2c3a),
                    ),
                  ),
                ),
                Positioned(
                  left: 115,
                  top: 64,
                  child: Portrait(
                    library,
                    partner.id,
                    26,
                    onGround: true,
                    shiny: partner.shiny,
                  ),
                ),
              ],
              Positioned(
                left: 165,
                top: 14,
                child: click(
                  const SizedBox(width: 23, height: 34),
                  openBox,
                  tip: tr('PC 보관함 열기'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
