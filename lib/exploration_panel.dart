part of 'main.dart';

extension _ExplorationPanel on _ConsoleState {
  // The compact window owns the entire content tree. Reopening from the tray,
  // a partner click or a second launch can never expose the console underneath.
  Widget explorationWindow() {
    final partner = g.party.first;
    final finished = g.hasResult;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: SizedBox.fromSize(
            size: explorationSize,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              clipBehavior: Clip.antiAliasWithSaveLayer,
              child: ColoredBox(
                color: ink,
                child: Column(
                  children: [
                    SizedBox(
                      height: 144,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          const Positioned.fill(
                            child: CustomPaint(painter: Meadow()),
                          ),
                          Positioned(
                            top: 30,
                            child: Portrait(
                              lib,
                              partner.id,
                              80,
                              shiny: partner.shiny,
                              onGround: true,
                            ),
                          ),
                          Positioned(
                            bottom: 6,
                            child: badge(
                              '${regions[g.region]} · ${g.habitat.name}',
                              color: const Color(0xdd10101e),
                              size: 12,
                            ),
                          ),
                          const Positioned.fill(
                            child: WindowDragArea(child: SizedBox.expand()),
                          ),
                          Positioned(
                            left: 15,
                            top: 11,
                            child: IgnorePointer(
                              child: Row(
                                children: [
                                  Icon(
                                    finished
                                        ? Icons.check_circle_rounded
                                        : Icons.explore_outlined,
                                    color: finished ? gold : mint,
                                    size: 18,
                                  ),
                                  gap(6),
                                  label(
                                    finished ? '탐험 완료!' : '탐험 중',
                                    color: finished ? gold : Colors.white,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          Positioned(
                            right: 5,
                            top: 2,
                            child: click(
                              const SizedBox.square(
                                dimension: 36,
                                child: Icon(
                                  Icons.close_rounded,
                                  color: Colors.white,
                                  size: 18,
                                ),
                              ),
                              hideExploration,
                              tip: '창 숨기기',
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
                        child: finished
                            ? _receipt(partner)
                            : _countdown(partner),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _countdown(Member partner) {
    final progress = 1 - g.focus / (g.focusMinutes * 60);
    return Column(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        label('${partner.name}  ·  ${g.focusMinutes}분 탐험', size: 15),
        label(clockText(g.focus), size: 40),
        bar(progress, height: 7, color: mint),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            label(
              saveError ? '저장 실패 · 다시 시도해 줘' : '탐험 진행률',
              size: 12,
              color: saveError ? red : muted,
            ),
            label('${(progress * 100).floor()}%', size: 12, color: mint),
          ],
        ),
        gap(1),
        button(
          '계속 탐험',
          hideExploration,
          icon: Icons.play_arrow_rounded,
          primary: true,
          height: 41,
        ),
        button(
          '일시 정지하고 열기',
          () => act(g.pauseExploration),
          icon: Icons.pause_rounded,
          height: 39,
        ),
      ],
    );
  }

  Widget _receipt(Member partner) {
    final r = g.rewards;
    Widget reward(IconData icon, Color hue, String title, String value) => Row(
      children: [
        Icon(icon, color: hue, size: 17),
        gap(8),
        label(title, size: 13),
        const Spacer(),
        label(value, size: 14, color: hue),
      ],
    );
    return Column(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        label('${partner.name}  ·  ${g.focusMinutes}분 탐험 완료', size: 16),
        SizedBox(
          height: 114,
          child: tile(
            Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                reward(
                  Icons.trending_up_rounded,
                  mint,
                  '파트너 경험치',
                  r.partnerXp == 0 && partner.permanentLevel == 100
                      ? '최대 레벨'
                      : '+${digits(r.partnerXp)}',
                ),
                reward(
                  Icons.star_rounded,
                  gold,
                  '포인트',
                  '+${digits(r.points)}pt',
                ),
                reward(
                  Icons.confirmation_number_rounded,
                  const Color(0xff87efb3),
                  '조우권',
                  r.tickets == 0 && g.tickets == 20 ? '가득 참' : '+${r.tickets}장',
                ),
                reward(
                  Icons.favorite_rounded,
                  red,
                  '파트너 친밀도',
                  r.friendship > 0
                      ? '+${r.friendship}'
                      : partner.friendship == 255
                      ? '최대'
                      : '누적 중',
                ),
              ],
            ),
          ),
        ),
        label(
          saveError
              ? '저장 실패 · 다시 확인해 줘'
              : r.partial
              ? '업데이트 이후 적립분 · 완료 보너스 포함'
              : '완료 보너스 ${g.completionBonus}pt 포함 · 지급 완료',
          color: saveError ? red : muted,
          size: 11,
        ),
        button('결과 확인', acknowledgeResult, primary: true, height: 40),
      ],
    );
  }
}
