part of 'main.dart';

extension _UpdateSettings on _ConsoleState {
  void updateChanged() {
    if (!mounted) return;
    // The native menu must update even if the hidden Flutter view has no frames.
    if (!gameVisible) desktop?.syncPartner(g, usage: aiPreview);
    refresh(() {});
  }

  bool get canInstall =>
      !importing &&
      !g.exploring &&
      !g.hasResult &&
      !showingEvent &&
      g.enemy == null &&
      turnPlayback == null;

  Future<void> installUpdate() async {
    if (!canInstall) return;
    await updates!.install(
      backup: () async {
        final support = await getApplicationSupportDirectory();
        if (!mounted || !canInstall) throw StateError('Game in use');
        g.tick(nowSeconds());
        persist();
        if (saveError) throw StateError('Save failed');
        final folder = await Directory(
          path.join(support.path, 'update-backups'),
        ).create(recursive: true);
        await lib.exportBackup(folder, g);
      },
      launch: (release, progress) async {
        if (!mounted || !canInstall) throw StateError('Game in use');
        if (Platform.isMacOS) {
          // Sparkle keeps this request open until it terminates us or fails.
          await DesktopPartner.channel.invokeMethod<void>('installUpdate', {
            'version': release.version,
            'build': release.build,
            'size': release.macSize,
          });
          return;
        }
        final folder = await Directory.systemTemp.createTemp('PocketTime-');
        var launched = false;
        try {
          final installer = await GitHubUpdates().download(
            release,
            folder,
            progress,
          );
          if (!mounted || !canInstall) throw StateError('Game in use');
          g.tick(nowSeconds());
          persist();
          if (saveError) throw StateError('Save failed');
          await Process.start(installer.path, [
            '/S',
            '/UPDATE',
          ], mode: ProcessStartMode.detached);
          launched = true;
          await DesktopPartner.channel.invokeMethod<void>('quit');
        } finally {
          if (!launched) await folder.delete(recursive: true);
        }
      },
    );
  }

  Widget updateSettings(Updates updater) {
    final version = updater.release?.version;
    final status = updater.status;
    final failed = const {
      UpdateStatus.invalid,
      UpdateStatus.backupFailed,
      UpdateStatus.failed,
      UpdateStatus.offline,
    }.contains(status);
    final message = switch (status) {
      UpdateStatus.idle => tr('버전을 확인해 주세요'),
      UpdateStatus.checking => tr('최신 버전 확인 중…'),
      UpdateStatus.current => tr('최신 버전이에요'),
      UpdateStatus.available => tr('새 버전을 설치할 수 있어요'),
      UpdateStatus.offline => tr('확인 실패 · 연결 후 다시 시도해 주세요'),
      UpdateStatus.invalid => tr('업데이트 파일을 검증할 수 없어요'),
      UpdateStatus.backup => tr('게임 기록 백업 중…'),
      UpdateStatus.backupFailed => tr('백업 실패 · 저장 공간을 확인해 주세요'),
      UpdateStatus.installing =>
        updater.progress == null
            ? tr('업데이트 준비 중…')
            : updater.progress == 100
            ? tr('검증 및 설치 중…')
            : tr('다운로드 중 · {0}%', [updater.progress!]),
      UpdateStatus.failed => tr('업데이트 실패 · 다시 시도해 주세요'),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(Icons.system_update_alt_rounded, size: 20, color: mint),
            gap(),
            Expanded(child: label(tr('업데이트'), size: 17)),
            gap(),
            label('v$appVersion', color: muted, size: 12),
          ],
        ),
        gap(14),
        tile(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (version != null) ...[
                label('v$appVersion  →  v$version', color: gold, size: 18),
                gap(8),
              ],
              label(message, color: failed ? red : mint, size: 13),
              gap(12),
              if (updater.installing)
                LinearProgressIndicator(
                  value: updater.progress == null || updater.progress == 100
                      ? null
                      : updater.progress! / 100,
                  color: mint,
                )
              else ...[
                if (version != null) ...[
                  button(
                    tr('업데이트 후 재실행'),
                    canInstall && !updater.busy ? installUpdate : null,
                    primary: true,
                    icon: Icons.download_rounded,
                  ),
                  gap(),
                  if (!canInstall) ...[
                    label(tr('진행 중인 작업을 마친 뒤 설치해 주세요'), size: 12, color: gold),
                    gap(),
                  ],
                ],
                button(
                  tr('지금 확인'),
                  updater.busy ? null : () => updater.check(manual: true),
                  icon: Icons.refresh_rounded,
                ),
              ],
            ],
          ),
        ),
        gap(14),
        label(tr('앱 시작 시, 이후 6시간마다 자동 확인'), size: 12, color: muted),
        gap(6),
        label(tr('오프라인에서도 게임은 계속돼요'), size: 12, color: muted),
        gap(6),
        label(tr('설치 전에 게임 기록을 자동 백업해요'), size: 12, color: muted),
        const Spacer(),
        if (!updater.installing) button(tr('설정'), () => sub('')),
      ],
    );
  }
}
