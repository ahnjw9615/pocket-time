part of 'main.dart';

extension _Images on _ConsoleState {
  Future<void> chooseImages({bool folder = false}) async {
    if (importing) return;
    final target = (selected, pose);
    act(() {
      importing = true;
      notice = tr('파일 선택 중…');
    });
    try {
      Stream<FileSystemEntity> files;
      if (folder) {
        final root = await getDirectoryPath(confirmButtonText: tr('도트 가져오기'));
        if (root == null) {
          notice = '';
          return;
        }
        files = Directory(root).list(followLinks: false);
      } else {
        const png = XTypeGroup(
          label: 'PNG',
          extensions: ['png'],
          uniformTypeIdentifiers: ['public.png'],
        );
        final selectedFile = await openFile(acceptedTypeGroups: [png]);
        if (selectedFile == null) {
          notice = '';
          return;
        }
        files = Stream.value(File(selectedFile.path));
      }
      if (!mounted) return;
      final report = await lib.importFiles(
        files,
        single: folder ? null : target,
        progress: (count) {
          if (mounted) refresh(() => notice = tr('{0}장 확인 중…', [count]));
        },
      );
      notice = report.invalid.isEmpty
          ? report.summary
          : '${report.summary}  (${report.invalid.first})';
    } catch (e) {
      notice = tr('가져오기 실패 · 읽기 권한과 파일을 확인해 줘.');
    } finally {
      if (mounted) refresh(() => importing = false);
    }
  }

  Widget settings() {
    if (page == 'updates' && updates != null) return updateSettings(updates!);
    if (page == 'language') return languageSettings();
    if (page == 'ai') return aiSettings();
    if (page == 'backup') return backupScreen();
    if (page == 'desktop') return desktopSettings();
    if (page == 'help') return controls();
    if (page == 'reset') return resetConfirmation();
    if (page == 'preview') return preview();
    if (page == 'images') return editor();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        tile(
          ShellPicker(
            selected: shell,
            languageButton: languageButton(),
            select: (choice) => refresh(() {
              lib.shellName = choice.name;
              shell = choice;
            }),
          ),
          pad: 6,
        ),
        gap(8),
        tile(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              label(
                tr('기본 493종 · 추가 모습 86장 · 내 도트 {0}장', [lib.keys.length]),
                size: 12,
                color: muted,
              ),
              gap(8),
              Row(
                children: [
                  Expanded(
                    child: button(
                      tr('도트 관리'),
                      () => sub('images'),
                      height: 34,
                      icon: Icons.collections_outlined,
                    ),
                  ),
                  gap(),
                  Expanded(
                    flex: 2,
                    child: button(
                      tr('바탕화면 파트너'),
                      () => sub('desktop'),
                      height: 34,
                      primary: true,
                      icon: Icons.desktop_windows_rounded,
                    ),
                  ),
                ],
              ),
            ],
          ),
          pad: 10,
        ),
        gap(),
        tile(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: label(tr('데이터 관리'))),
                  label(
                    saveError
                        ? tr('저장 실패 · 디스크 공간 확인')
                        : !g.playing
                        ? tr('진행 기록 없음')
                        : tr('이 기기에 자동 저장'),
                    size: 12,
                    color: saveError ? red : muted,
                  ),
                ],
              ),
              gap(),
              Row(
                children: [
                  Expanded(
                    child: button(
                      tr('백업 · 복원'),
                      importing
                          ? null
                          : () {
                              backupNotice = '';
                              sub('backup');
                            },
                      icon: Icons.save_outlined,
                    ),
                  ),
                  gap(),
                  Expanded(
                    child: dangerButton(
                      tr('데이터 초기화'),
                      !g.playing || importing
                          ? null
                          : () {
                              resetError = false;
                              sub('reset');
                            },
                    ),
                  ),
                ],
              ),
            ],
          ),
          pad: 10,
        ),
        gap(),
        tile(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  label(tr('앱')),
                  gap(),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: label(
                        tr('창 닫기  ·  {0}에서 계속 실행', [
                          Platform.isMacOS ? tr('메뉴 막대') : tr('트레이'),
                        ]),
                        size: 11,
                        color: muted,
                      ),
                    ),
                  ),
                ],
              ),
              gap(8),
              Row(
                children: [
                  Expanded(
                    child: button(tr('조작 방법'), () => sub('help'), height: 34),
                  ),
                  if (updates != null) ...[
                    gap(),
                    Expanded(
                      child: button(
                        tr('업데이트'),
                        () => sub('updates'),
                        height: 34,
                        primary: updates?.release != null,
                      ),
                    ),
                  ],
                  gap(),
                  Expanded(
                    child: button(
                      tr('앱 종료'),
                      () => desktopAction('quit'),
                      height: 34,
                    ),
                  ),
                ],
              ),
            ],
          ),
          pad: 10,
        ),
        const Spacer(),
        Row(
          children: [
            Expanded(
              child: button(
                tr('AI 경험치'),
                importing ? null : openAiSettings,
                height: 32,
                icon: Icons.auto_awesome_rounded,
                primary: aiFolders.isNotEmpty,
              ),
            ),
            gap(),
            Expanded(child: button(tr('홈으로'), () => go(0), height: 32)),
          ],
        ),
      ],
    );
  }

  Widget desktopSettings() {
    final member = g.party.firstOrNull;
    final visible = desktop?.visible ?? true;
    final pinned = desktop?.pinned ?? false;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        heading(tr('바탕화면 파트너'), button(tr('돌아가기'), back, height: 30)),
        gap(),
        tile(
          Column(
            children: [
              Row(
                children: [
                  if (member != null) ...[
                    Portrait(lib, member.id, 62, shiny: member.shiny),
                    gap(12),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        label(member?.name ?? tr('첫 파트너를 선택해 줘.'), size: 16),
                        gap(5),
                        label(
                          !visible
                              ? tr('숨김')
                              : member == null
                              ? tr('선택하면 바탕화면에 표시')
                              : pinned
                              ? tr('위치 고정')
                              : tr('바탕화면에 표시 중'),
                          size: 12,
                          color: mint,
                        ),
                      ],
                    ),
                  ),
                  if (member != null && g.exploring)
                    badge(tr('탐험 중'), textColor: const Color(0xff87efb3)),
                ],
              ),
              gap(12),
              Row(
                children: [
                  Expanded(
                    child: button(
                      visible ? tr('파트너 숨기기') : tr('파트너 표시'),
                      () => desktopAction('visibility'),
                      height: 34,
                      primary: !visible,
                      icon: visible
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                    ),
                  ),
                  gap(),
                  Expanded(
                    child: button(
                      pinned ? tr('고정 해제') : tr('위치 고정'),
                      () => desktopAction('pin'),
                      height: 34,
                      primary: pinned,
                      icon: Icons.push_pin_outlined,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        gap(),
        Row(
          children: [
            label(tr('표시 크기'), size: 13, color: muted),
            for (final option in DesktopPartner.sizes.entries) ...[
              gap(7),
              Expanded(
                child: button(
                  option.value,
                  () => desktopAction('size', size: option.key),
                  primary: (desktop?.scale ?? 100) == option.key,
                  height: 32,
                ),
              ),
            ],
          ],
        ),
        gap(),
        tile(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              label(tr('파트너 조작'), color: mint),
              gap(7),
              label(tr('탐험 중 마우스를 올리면 남은 시간과 AI 보너스가 보여.'), size: 12),
              gap(5),
              label(tr('드래그로 옮길 수 있어. 고정하면 산책도 멈춰.'), size: 12),
              gap(5),
              label(tr('클릭하면 탐험 상태나 결과를, 우클릭하면 메뉴를 봐.'), size: 12),
              gap(5),
              label(
                Platform.isMacOS
                    ? tr('메뉴 막대에서 파트너를 다시 표시할 수 있어.')
                    : tr('트레이 아이콘을 우클릭하면 다시 표시할 수 있어.'),
                size: 12,
              ),
            ],
          ),
        ),
        const Spacer(),
        button(
          tr('위치 초기화'),
          () => desktopAction('reset'),
          height: 34,
          icon: Icons.my_location_rounded,
        ),
      ],
    );
  }

  Widget controls() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      heading(tr('조작 방법'), button(tr('돌아가기'), back, height: 30)),
      gap(8),
      tile(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (k, v) in [
              ('◀ ▶   /   ▲ ▼', tr('탭 이동  /  홈 · 도트 관리')),
              ('A  B', tr('배틀 화면 / 뒤로')),
              ('SELECT  START', tr('설정 / 탐험 타이머')),
            ])
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(child: label(k, color: mint, size: 12)),
                    label(v, size: 12),
                  ],
                ),
              ),
          ],
        ),
        pad: 9,
      ),

      gap(10),
      tile(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            label(tr('게임기 창'), color: mint),
            gap(9),
            label(tr('이동  ·  테두리나 포켓타임을 드래그'), size: 13),
            gap(6),
            label(tr('크기 조절  ·  오른쪽 아래 스피커를 드래그'), size: 13),
          ],
        ),
      ),
    ],
  );

  Widget resetConfirmation() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      heading(tr('게임을 처음부터 시작할까?')),
      gap(8),
      tile(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            label(tr('삭제되는 기록'), color: red),
            gap(),
            label(tr('파티와 보관함 · 일반 및 이로치 도감'), size: 13),
            gap(4),
            label(tr('포인트 · 조우권 · 볼 · 기술머신 · 모든 도구 · 배지'), size: 12),
            gap(4),
            label(tr('탐험 기록 · 진행 중인 배틀과 재도전 기록'), size: 13),
            if (lib.hasRestorePoint)
              label(tr('복원 직전의 임시 기록도 삭제돼.'), size: 12, color: red),
          ],
        ),
      ),
      gap(10),
      tile(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            label(tr('유지되는 설정'), color: mint),
            gap(),
            label(tr('본체 색상 · 직접 등록한 도트 · 선택한 모습'), size: 13),
          ],
        ),
      ),
      const Spacer(),
      if (resetError) ...[
        label(tr('저장에 실패해서 기존 기록을 유지했어.'), color: red, size: 13),
        gap(),
      ],
      label(tr('초기화하면 이전 기록을 되돌릴 수 없어.'), color: gold, size: 13),
      gap(12),
      Row(
        children: [
          Expanded(child: button(tr('취소'), back, primary: true)),
          gap(),
          Expanded(child: dangerButton(tr('기록 지우고 새로 시작'), resetProgress)),
        ],
      ),
    ],
  );

  Widget byPose(Pose v, double size) => Portrait(
    lib,
    selected,
    size,
    exact: true,
    shiny: v.isShiny,
    icon: v == Pose.icon || v == Pose.shinyIcon,
  );
  Widget editor() {
    final exists = lib.keys.contains((selected, pose));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        heading(tr('도트 관리'), button(tr('닫기'), back, height: 29)),
        gap(4),
        Row(
          children: [
            button(
              '◀',
              selected > 1 ? () => refresh(() => pickId(selected - 1)) : null,
              height: 33,
            ),
            gap(6),
            SizedBox(
              width: 60,
              height: 33,
              child: TextField(
                controller: idField,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 15),
                decoration: const InputDecoration(
                  isDense: true,
                  border: OutlineInputBorder(),
                  contentPadding: EdgeInsets.all(6),
                ),
                onChanged: (s) {
                  final n = int.tryParse(s);
                  if (n != null && n >= 1 && n <= speciesCount) {
                    refresh(() => selected = n);
                  }
                },
                onTapOutside: (_) {
                  idField.text = '$selected';
                  FocusScope.of(context).unfocus();
                },
                onSubmitted: (_) => idField.text = '$selected',
              ),
            ),
            gap(6),
            button(
              '▶',
              selected < speciesCount
                  ? () => refresh(() => pickId(selected + 1))
                  : null,
              height: 33,
            ),
            gap(),
            Expanded(
              child: label(
                '#${number(selected)}  ${speciesName(selected)}',
                size: 14,
                color: mint,
              ),
            ),
          ],
        ),
        gap(),
        for (int row = 0; row < 2; row++)
          Padding(
            padding: const EdgeInsets.only(bottom: 5),
            child: Row(
              children: [
                for (final v in Pose.values.skip(row * 2).take(2))
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: button(
                        '${lib.keys.contains((selected, v)) ? "✓ " : ""}${v.label}',
                        () => refresh(() => pose = v),
                        primary: pose == v,
                        height: 28,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        tile(
          Row(
            children: [
              byPose(pose, 96),
              gap(12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    label(pose.filename(selected), color: mint, size: 13),
                    gap(4),
                    label(
                      exists
                          ? tr('내 도트 사용 중')
                          : pose.isShiny
                          ? tr('내장 이로치 색상')
                          : tr('내장 도트 사용 중'),
                      color: muted,
                      size: 12,
                    ),
                    gap(8),
                    Row(
                      children: [
                        Expanded(
                          child: button(
                            exists ? tr('교체') : tr('PNG 선택'),
                            importing ? null : () => chooseImages(),
                            height: 31,
                          ),
                        ),
                        gap(5),
                        Expanded(
                          child: button(
                            tr('삭제'),
                            !exists || importing ? null : confirmRemove,
                            height: 31,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          pad: 6,
        ),
        gap(7),
        Row(
          children: [
            Expanded(
              child: button(
                tr('폴더 가져오기'),
                importing ? null : () => chooseImages(folder: true),
                icon: Icons.folder_open,
              ),
            ),
            gap(),
            Expanded(
              child: button(tr('배틀 미리보기'), () => sub('preview'), primary: true),
            ),
          ],
        ),
        gap(8),
        label(
          notice.isEmpty ? tr('투명 PNG 권장 96×96  ·  최대 512×512, 1MB') : notice,
          size: 12,
          color: notice.isEmpty ? muted : gold,
        ),
        gap(4),
        label(tr('폴더는 001.png, 001_icon.png처럼 저장해 줘.'), size: 12, color: muted),
        gap(3),
        label(tr('같은 번호와 모습의 도트는 새 파일로 교체돼.'), size: 12, color: muted),
      ],
    );
  }

  Future<void> confirmRemove() async {
    final id = selected, p = pose;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('도트 삭제')),
        content: Text(tr('{0}의 앱 내부 복사본을 지울까?', [p.filename(id)])),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr('취소')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(tr('삭제')),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      refresh(() {
        lib.remove(id, p);
        notice = tr('앱에서 도트를 삭제했어.');
      });
    }
  }

  Widget preview() {
    final light = pose.isShiny;
    final options = forms(selected);
    final index = lib.variant(selected);
    final custom = lib.image(selected, Pose.select(shiny: light));
    final shinyImage = custom?.$1.isShiny ?? false;
    void cycle(int delta) => refresh(
      () => lib.chooseVariant(selected, (index + delta) % options.length),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        heading(
          tab == 3 ? tr('도감 상세') : tr('배틀 미리보기'),
          Row(
            children: [
              if (tab == 3) ...[
                button(
                  tr('서식지'),
                  () => openHabitat(selected),
                  height: 30,
                  icon: Icons.place_outlined,
                ),
                gap(5),
              ],
              button(tab == 3 ? tr('도감으로') : tr('관리로'), back, height: 30),
            ],
          ),
        ),
        gap(6),
        scene(selected, light),
        gap(8),
        Row(
          children: [
            Expanded(
              child: label(
                '#${number(selected)}  ${speciesName(selected)}',
                size: 16,
              ),
            ),
            types(catalog[selected].types),
          ],
        ),
        gap(6),
        label(
          tab == 3
              ? tr('{0}세대  ·  보유 {1}마리  ·  {2}', [
                  regionOf(selected) + 1,
                  g.companions
                      .where((m) => m.id == selected && (!light || m.shiny))
                      .length,
                  g.caughtShiny.contains(selected)
                      ? tr('이로치 등록 완료')
                      : tr('이로치 미등록'),
                ])
              : '${battleSize(selected).toInt()}px  ·  ${custom == null ? tr('내장 도트') : tr('내 도트')}${light && !shinyImage ? (custom == null ? tr('  ·  이로치 색상') : tr('  ·  일반 도트 + 별 표시')) : ""}',
          size: 12,
          color: muted,
        ),
        gap(7),
        if (options.length > 1 && custom == null)
          Row(
            children: [
              button('◀', () => cycle(-1), height: 31),
              Expanded(
                child: Center(
                  child: label(
                    tr('표시할 모습  {0} / {1}', [index + 1, options.length]),
                    size: 13,
                  ),
                ),
              ),
              button('▶', () => cycle(1), height: 31),
            ],
          ),
        const Spacer(),
        Row(
          children: [
            Expanded(
              child: button(
                tr('일반'),
                () => refresh(() => pose = Pose.front),
                primary: !light,
              ),
            ),
            gap(),
            Expanded(
              child: button(
                tr('이로치'),
                tab == 3 && !g.caughtShiny.contains(selected)
                    ? null
                    : () => refresh(() {
                        pose = Pose.shiny;
                        flash();
                      }),
                primary: light,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
