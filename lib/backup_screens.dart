part of 'main.dart';

extension _BackupScreens on _ConsoleState {
  Future<void> chooseBackup({
    bool export = false,
    bool previous = false,
  }) async {
    if (importing) return;
    refresh(() {
      importing = true;
      backupNotice = '';
    });
    try {
      if (export) {
        final folder = await getDirectoryPath(
          confirmButtonText: tr('여기에 백업'),
          canCreateDirectories: true,
        );
        if (folder == null || !mounted) return;
        g.tick(nowSeconds());
        final file = await lib.exportBackup(Directory(folder), g);
        backupNotice = tr('저장 완료 · {0}', [path.basename(file.path)]);
      } else {
        final GameBackup backup;
        if (previous) {
          backup = await lib.previousBackup();
        } else {
          const type = XTypeGroup(
            label: 'Pocket Time',
            extensions: ['ptbackup'],
          );
          final file = await openFile(
            acceptedTypeGroups: const [type],
            confirmButtonText: tr('백업 확인'),
          );
          if (file == null || !mounted) return;
          backup = await GameBackup.open(File(file.path));
        }
        if (mounted && tab == _settingsPage && page == 'backup') {
          pendingBackup = backup;
        }
      }
    } on FormatException {
      backupNotice = export
          ? tr('백업을 만들지 못했어. 데이터와 용량을 확인해 줘.')
          : tr('백업이 손상됐거나 지원하지 않는 형식이야.');
    } catch (_) {
      backupNotice = tr('파일을 열 수 없어. 권한과 저장 공간을 확인해 줘.');
    } finally {
      if (mounted) refresh(() => importing = false);
    }
  }

  void confirmRestore() {
    final backup = pendingBackup;
    if (backup == null ||
        importing ||
        tab != _settingsPage ||
        page != 'backup') {
      return;
    }
    final now = nowSeconds();
    g.tick(now);
    final Game restored;
    try {
      restored = lib.restore(backup, g, now);
    } catch (_) {
      refresh(() => backupNotice = tr('복원 실패 · 기존 기록을 유지했어.'));
      return;
    }
    loadProgress(restored);
  }

  Widget backupScreen() {
    final backup = pendingBackup;
    final data = backup?.preview ?? g;
    final member = data.party.firstOrNull;
    final preview = backup != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        heading(
          preview ? tr('복원할 기록 확인') : tr('백업 · 복원'),
          button(tr('돌아가기'), back, height: 30),
        ),
        gap(),
        tile(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: badge(
                        preview ? tr('백업 파일') : tr('현재 기록'),
                        textColor: mint,
                      ),
                    ),
                  ),
                  if (preview)
                    label(
                      backup.created.toLocal().toString().split('.').first,
                      size: 12,
                      color: muted,
                    )
                  else
                    label(tr('이 기기에 자동 저장'), size: 12, color: muted),
                ],
              ),
              gap(9),
              Row(
                children: [
                  Expanded(
                    child: label(
                      member == null
                          ? tr('첫 파트너 선택 전')
                          : '${member.name}  Lv.${member.level}',
                      size: 16,
                    ),
                  ),
                  if (data.enemy != null)
                    badge(
                      data.gym ? tr('관장전 진행 중') : tr('야생 배틀 중'),
                      textColor: gold,
                    ),
                ],
              ),
              gap(7),
              label(
                tr('{0}  ·  배지 {1}개  ·  보유 {2}마리', [
                  regions[data.region],
                  data.badgeCount,
                  data.party.length + data.box.length,
                ]),
                size: 13,
              ),
              gap(5),
              label(
                tr('{0}pt  ·  조우권 {1}장  ·  탐험 {2}분', [
                  digits(data.points),
                  data.tickets,
                  data.totalMinutes,
                ]),
                size: 12,
                color: muted,
              ),
            ],
          ),
        ),
        gap(),
        if (preview) ...[
          tile(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                label(tr('진행 기록과 그림이 교체돼.'), color: gold),
                gap(6),
                label(
                  tr('내 도트 {0}장 · 배지 그림 {1}장', [
                    backup.imageCount,
                    backup.badgeCount,
                  ]),
                  size: 13,
                ),
                gap(5),
                label(tr('현재 기록은 ‘복원 직전으로’에 한 번 보관해.'), size: 12),
                gap(5),
                label(tr('이전에 보관한 임시 기록은 덮어써.'), size: 12, color: muted),
                gap(5),
                label(tr('백업 이후의 탐험 시간은 더하지 않아.'), size: 12, color: muted),
              ],
            ),
          ),
        ] else ...[
          tile(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                label(
                  tr('진행 기록 · 내 도트 · 종별 모습 · 배지 그림'),
                  size: 13,
                  color: mint,
                ),
                gap(5),
                label(tr('본체 색상과 바탕화면 설정은 이 기기에 남아.'), size: 12, color: muted),
                gap(5),
                label(
                  tr('파일 형식  .ptbackup   ·   최대 128 MiB'),
                  size: 12,
                  color: muted,
                ),
              ],
            ),
            pad: 10,
          ),
        ],
        const Spacer(),
        if (importing || backupNotice.isNotEmpty) ...[
          Text(
            importing ? tr('백업 확인 중…') : backupNotice,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              height: 1.2,
              color: backupNotice.startsWith(tr('저장 완료')) ? mint : gold,
            ),
          ),
          gap(6),
        ],
        if (preview)
          Row(
            children: [
              Expanded(
                child: button(
                  tr('취소'),
                  () => refresh(() {
                    pendingBackup = null;
                    backupNotice = '';
                  }),
                ),
              ),
              gap(),
              Expanded(child: dangerButton(tr('이 기록으로 복원'), confirmRestore)),
            ],
          )
        else ...[
          button(
            tr('폴더에 백업 저장'),
            importing ? null : () => chooseBackup(export: true),
            icon: Icons.save_alt_rounded,
            primary: true,
            height: 34,
          ),
          gap(6),
          Row(
            children: [
              Expanded(
                child: button(
                  tr('파일에서 복원'),
                  importing ? null : () => chooseBackup(),
                  height: 34,
                ),
              ),
              gap(),
              Expanded(
                child: button(
                  tr('복원 직전으로'),
                  importing || !lib.hasRestorePoint
                      ? null
                      : () => chooseBackup(previous: true),
                  height: 34,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
