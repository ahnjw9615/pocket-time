part of 'main.dart';

extension _BadgeArt on _ConsoleState {
  Widget _medal(Gym leader, {required bool won, double size = 30}) {
    final custom = lib.badgeImage(leader);
    return Semantics(
      label: tr('{0}배지', [leader.badge]),
      image: true,
      child: Opacity(
        opacity: won ? 1 : .55,
        child: SizedBox.square(
          dimension: size,
          child: custom == null
              ? BadgeSprite(leader.id)
              : Image.memory(
                  custom,
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.medium,
                  errorBuilder: (_, _, _) => BadgeSprite(leader.id),
                ),
        ),
      ),
    );
  }

  Future<void> _chooseBadge({bool folder = false}) async {
    if (importing) return;
    final gym = inspectedBadge;
    refresh(() {
      importing = true;
      badgeNotice = '';
    });
    try {
      final ImportResult result;
      if (folder) {
        final root = await getDirectoryPath(
          confirmButtonText: tr('배지 그림 가져오기'),
        );
        if (root == null || !mounted) return;
        result = await lib.importBadges(
          Directory(root).list(followLinks: false),
        );
      } else {
        const png = XTypeGroup(
          label: 'PNG',
          extensions: ['png'],
          uniformTypeIdentifiers: ['public.png'],
        );
        final file = await openFile(acceptedTypeGroups: [png]);
        if (file == null || !mounted) return;
        result = await lib.importBadges(
          Stream.value(File(file.path)),
          single: gym,
        );
      }
      badgeNotice = result.summary;
    } catch (_) {
      badgeNotice = tr('가져오기 실패 · 파일과 읽기 권한을 확인해 줘.');
    } finally {
      if (mounted) refresh(() => importing = false);
    }
  }

  Future<void> _restoreBadge() async {
    final gym = inspectedBadge;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('기본 그림 복원')),
        content: Text(tr('{0}배지의 앱 내부 복사본을 지울까?', [gym.badge])),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr('취소')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(tr('복원')),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      refresh(() {
        lib.removeBadgeImage(gym);
        badgeNotice = tr('기본 그림으로 돌아왔어.');
      });
    }
  }

  Widget badgeEditor() {
    final gym = inspectedBadge;
    final filename = 'badge_${(gym.id + 1).toString().padLeft(2, '0')}.png';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        heading(tr('배지 그림 변경'), button(tr('돌아가기'), back, height: 29)),
        tile(
          Row(
            children: [
              _medal(gym, won: true, size: 80),
              gap(16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    label(tr('{0}배지', [gym.badge]), color: gold, size: 16),
                    gap(4),
                    label(
                      tr('{0} · {1}체육관', [regions[gym.region], gym.city]),
                      size: 12,
                    ),
                    gap(4),
                    label(filename, size: 12, color: mint),
                  ],
                ),
              ),
            ],
          ),
        ),
        Row(
          children: [
            Expanded(
              child: button(
                tr('PNG 선택'),
                importing ? null : () => _chooseBadge(),
                primary: true,
              ),
            ),
            gap(),
            Expanded(
              child: button(
                tr('기본 그림 복원'),
                importing || lib.badgeImage(gym) == null ? null : _restoreBadge,
              ),
            ),
          ],
        ),
        tile(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              label(tr('여러 장을 한꺼번에 가져오기'), size: 13),
              gap(6),
              label(
                tr('관동 01~08    성도 09~16    호연 17~24    신오 25~32'),
                size: 11,
                color: mint,
              ),
              gap(4),
              label(
                tr('badge_01.png ~ badge_32.png와 같은 이름만 교체해.'),
                size: 11,
                color: muted,
              ),
              gap(),
              button(
                tr('폴더에서 가져오기'),
                importing ? null : () => _chooseBadge(folder: true),
                height: 32,
              ),
            ],
          ),
          pad: 10,
        ),
        Center(
          child: label(
            importing
                ? tr('가져오는 중…')
                : badgeNotice.isEmpty
                ? tr('정지 PNG 한 장당 512×512 이하 · 최대 1MB')
                : badgeNotice,
            size: 11,
            color: mint,
          ),
        ),
      ],
    );
  }
}
