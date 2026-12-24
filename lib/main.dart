import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart' show sqlite3, SqliteException;

import 'art.dart';
import 'catalog.dart';
import 'console_window.dart';
import 'game.dart';
import 'storage.dart';
import 'shell.dart';
import 'sparkles.dart';
import 'ui.dart';

part 'screens.dart';
part 'images.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    final dir = await getApplicationSupportDirectory();
    await dir.create(recursive: true);
    final library = Library(
      sqlite3.open(path.join(dir.path, 'pocket-time.db')),
    );
    final data = library.saved;
    final game = data == null ? Game(nowSeconds()) : Game.read(data);
    runApp(PocketTime(library, game));
  } catch (e) {
    runApp(
      MaterialApp(
        home: Scaffold(body: Center(child: Text('저장 파일을 열 수 없어요.\n$e'))),
      ),
    );
  }
}

class PocketTime extends StatelessWidget {
  const PocketTime(this.library, this.game, {super.key});
  final Library library;
  final Game game;
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'Pocket Time',
    theme: ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: ink,
      colorScheme: const ColorScheme.dark(primary: mint, surface: panel),
      fontFamily: Platform.isMacOS ? 'Apple SD Gothic Neo' : 'Malgun Gothic',
      fontFamilyFallback: const ['Apple SD Gothic Neo', 'Malgun Gothic'],
    ),
    home: Console(library, game),
  );
}

class Console extends StatefulWidget {
  const Console(this.library, this.game, {super.key});
  final Library library;
  final Game game;
  @override
  State<Console> createState() => _ConsoleState();
}

class _ConsoleState extends State<Console>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  late final AnimationController glint;
  late Shell shell;
  static const tabs = ['홈', '상점', '파티', '도감', '배틀', '센터', '설정'];
  Library get lib => widget.library;
  late Game g = widget.game;
  late final Timer timer;
  int tab = 0, selected = 1, starterRegion = 0, partySlot = 0;
  String page = '', query = '', notice = '';
  bool shiny = false, importing = false, onlyOwned = false;
  Pose pose = Pose.front;
  final search = TextEditingController();
  final idField = TextEditingController(text: '1');

  @override
  void initState() {
    super.initState();
    glint = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
    final savedShell = lib.shellName;
    shell =
        Shell.values.where((s) => s.name == savedShell).firstOrNull ??
        Shell.charcoal;
    WidgetsBinding.instance.addObserver(this);
    g.tick(nowSeconds());
    if (g.enemy != null) tab = 4;
    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      final now = nowSeconds();
      if (now <= g.last) return;
      final previous = (g.last ~/ 30, g.tickets, g.points);
      g.tick(now);
      if (g.playing && previous.$1 != g.last ~/ 30) persist();
      if (tab == 0 ||
          (tab == 4 && page == 'special') ||
          previous.$2 != g.tickets ||
          previous.$3 != g.points ||
          saveError) {
        refresh(() {});
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    g.tick(nowSeconds());
    persist();
  }

  @override
  void dispose() {
    timer.cancel();
    glint.dispose();
    WidgetsBinding.instance.removeObserver(this);
    search.dispose();
    idField.dispose();
    super.dispose();
  }

  bool saveError = false;
  bool resetError = false;

  void resetProgress() {
    if (!g.playing || importing || tab != 6 || page != 'reset') return;
    final fresh = Game(nowSeconds());
    // Replace the single save atomically before switching the autosave timer
    // to the new game. An unsuccessful write must leave the old run playable.
    try {
      lib.save(fresh.encode());
    } on SqliteException {
      setState(() => resetError = true);
      return;
    }
    setState(() {
      g = fresh;
      saveError = resetError = false;
      glint.reset();
      tab = starterRegion = partySlot = 0;
      page = query = notice = '';
      shiny = onlyOwned = false;
      pose = Pose.front;
      search.clear();
      pickId(1);
    });
  }

  void persist() {
    try {
      lib.save(g.encode());
      saveError = false;
    } on SqliteException {
      saveError = true;
    }
  }

  void refresh(VoidCallback change) => setState(change);
  void flash() {
    if (!MediaQuery.disableAnimationsOf(context)) glint.forward(from: 0);
  }

  void act(VoidCallback change) {
    final previous = g.enemy;
    setState(() {
      g.tick(nowSeconds());
      change();
      if (g.enemy != previous && g.enemy?.shiny == true) flash();
      persist();
    });
  }

  void go(int index, [String sub = '']) => setState(() {
    glint.reset();
    tab = index;
    page = sub;
    if (sub == 'preview' && pose.isShiny) flash();
  });
  void sub(String name) => setState(() {
    page = name;
    if (name == 'preview' && pose.isShiny) flash();
  });
  void back() {
    if (page == 'preview') {
      sub(tab == 3 ? '' : 'images');
      return;
    }
    if (page == 'images') {
      go(6);
      return;
    }
    if (page.isNotEmpty) {
      sub('');
      return;
    }
    go(0);
  }

  void pickId(int id) {
    selected = id;
    idField.text = '$id';
  }

  void toggleFocus() => act(() {
    g.exploring = true;
    g.focusing = !g.focusing;
  });
  @override
  Widget build(BuildContext context) => ConsoleWindow(
    child: Stack(
      children: [
        Positioned.fill(child: WindowDragArea(child: shell.frame())),
        const Positioned(
          right: 25,
          bottom: 44,
          width: 59,
          height: 37,
          child: WindowDragArea(resize: true, child: SizedBox.expand()),
        ),
        Positioned(
          left: 50,
          top: 42,
          width: 362,
          height: 479,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: ColoredBox(
              color: ink,
              child: Column(
                children: [
                  Container(
                    height: 36,
                    color: const Color(0xff151630),
                    padding: const EdgeInsets.only(left: 13, right: 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: WindowDragArea(
                            child: SizedBox.expand(
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.alarm,
                                    color: mint,
                                    size: 20,
                                  ),
                                  gap(),
                                  label('포켓타임', size: 16),
                                ],
                              ),
                            ),
                          ),
                        ),
                        if (saveError)
                          label('저장 실패', color: red, size: 11)
                        else if (g.playing) ...[
                          const Icon(
                            Icons.confirmation_number_rounded,
                            size: 15,
                            color: gold,
                          ),
                          gap(5),
                          label('${g.tickets} / 20', size: 12),
                          gap(12),
                        ],
                        click(
                          const SizedBox(
                            width: 26,
                            height: 30,
                            child: Icon(
                              Icons.settings_outlined,
                              size: 18,
                              color: muted,
                            ),
                          ),
                          () => go(6),
                          tip: '설정 열기',
                        ),
                        gap(4),
                        const SizedBox(
                          height: 14,
                          width: 1,
                          child: ColoredBox(color: line),
                        ),
                        gap(4),
                        WindowActions(beforeClose: persist),
                      ],
                    ),
                  ),
                  Container(
                    height: 34,
                    decoration: const BoxDecoration(
                      color: Color(0xff12142a),
                      border: Border(bottom: BorderSide(color: line)),
                    ),
                    child: Row(
                      children: [
                        for (final (i, name) in tabs.indexed)
                          Expanded(
                            child: click(
                              Container(
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  border: Border(
                                    bottom: BorderSide(
                                      color: tab == i
                                          ? mint
                                          : Colors.transparent,
                                      width: 2,
                                    ),
                                  ),
                                ),
                                child: label(
                                  name,
                                  size: 13,
                                  color: tab == i ? mint : muted,
                                ),
                              ),
                              g.playing || i == 0 || i == 6
                                  ? () => go(i)
                                  : null,
                            ),
                          ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: KeyedSubtree(
                        key: ValueKey('$tab/$page'),
                        child: content(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        for (final (x, y, w, h, tip, fn)
            in <(double, double, double, double, String, VoidCallback)>[
              (
                54,
                583,
                25,
                27,
                '이전 탭',
                () => go(g.playing ? (tab + 6) % 7 : 0),
              ),
              (
                106,
                583,
                25,
                27,
                '다음 탭',
                () => go(g.playing ? (tab + 1) % 7 : 6),
              ),
              (79, 558, 26, 26, '홈', () => go(0)),
              (79, 610, 26, 26, '도트 관리', () => go(6, 'images')),
              (179, 604, 44, 31, '설정', () => go(6)),
              (
                234,
                604,
                43,
                31,
                '집중 시작 / 정지',
                () {
                  if (g.playing) {
                    go(0);
                    toggleFocus();
                  }
                },
              ),
              (306, 581, 44, 44, '뒤로', back),
              (362, 560, 45, 46, '배틀 화면', () => go(g.playing ? 4 : 0)),
            ])
          Positioned(
            left: x,
            top: y,
            width: w,
            height: h,
            child: click(const SizedBox.expand(), fn, tip: tip),
          ),
      ],
    ),
  );
  Widget content() {
    if (tab == 6) return settings();
    if (!g.playing) return starter();
    return switch (tab) {
      1 => shop(),
      2 => party(),
      3 => dex(),
      4 => battle(),
      5 => center(),
      _ => home(),
    };
  }

  Widget starter() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      heading('첫 파트너를 골라 줘'),
      gap(4),
      label('함께 출발할 지방과 한 마리를 선택해.', color: muted, size: 13),
      gap(16),
      regionRow(starterRegion, (v) => setState(() => starterRegion = v)),
      gap(16),
      Row(
        children: [
          for (int i = 0; i < 3; i++)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: click(
                  tile(
                    Column(
                      children: [
                        Portrait(lib, boundaries[starterRegion] + 3 * i, 56),
                        gap(),
                        label(speciesName(boundaries[starterRegion] + 3 * i)),
                        gap(5),
                        label('선택', color: mint, size: 13),
                      ],
                    ),
                    pad: 8,
                    stroke: line,
                  ),
                  () => act(() => g.start(starterRegion, i)),
                ),
              ),
            ),
        ],
      ),
      gap(18),
      tile(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            label('첫 야생 조우는 무료야.', color: gold),
            gap(5),
            label('다른 지방에도 이 파트너와 함께 갈 수 있어.', size: 13, color: muted),
          ],
        ),
      ),
      const Spacer(),
      button(
        '내 도트 가져오기',
        () => go(6, 'images'),
        icon: Icons.add_photo_alternate_outlined,
      ),
    ],
  );
  Widget regionRow(int selectedRegion, ValueChanged<int> tap) => Row(
    children: [
      for (final (i, v) in regions.indexed)
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: button(
              v,
              () => tap(i),
              primary: selectedRegion == i,
              height: 33,
            ),
          ),
        ),
    ],
  );
  Widget home() {
    if (page == "map") return map();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        tile(
          Column(
            children: [
              Row(
                children: [
                  const Icon(Icons.star_rounded, color: gold, size: 31),
                  gap(6),
                  label('${g.points}', size: 26, color: gold),
                  gap(6),
                  label('포인트', size: 13),
                  const Spacer(),
                  label(
                    '${g.badges.reduce((a, b) => a + b)} / 32 배지',
                    size: 12,
                  ),
                ],
              ),
              gap(13),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  for (final (n, l) in [
                    ('${g.sessions}', '집중 횟수'),
                    ('${g.sessions * 25}분', '집중 시간'),
                    ('${g.caught.length}종', '도감 등록'),
                  ])
                    Column(
                      children: [
                        label(n, size: 17),
                        gap(2),
                        label(l, color: muted, size: 11),
                      ],
                    ),
                ],
              ),
              gap(14),
              bar(
                g.tickets == 20 ? 1 : g.ticketTime / 1200,
                color: gold,
                height: 5,
              ),
              gap(7),
              Row(
                children: [
                  label(
                    g.tickets == 20
                        ? '조우권 가득 참'
                        : '다음 조우권  ${clockText(1200 - g.ticketTime)}',
                    size: 12,
                  ),
                  const Spacer(),
                  label(g.exploring ? '탐험 중…' : '탐험 정지', color: mint, size: 12),
                ],
              ),
            ],
          ),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xff262164), Color(0xff10435c)],
          ),
        ),
        gap(),
        Expanded(
          child: tile(
            Row(
              children: [
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      label(
                        g.focusing ? '집중 중' : '집중 타이머',
                        size: 13,
                        color: muted,
                      ),
                      gap(10),
                      SizedBox.square(
                        dimension: 93,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            Positioned.fill(
                              child: CircularProgressIndicator(
                                value: g.focus / 1500,
                                strokeWidth: 7,
                                backgroundColor: line,
                                color: mint,
                              ),
                            ),
                            label(clockText(g.focus), size: 23),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      click(
                        Portrait(
                          lib,
                          g.party.first.id,
                          battleSize(g.party.first.id),
                          shiny: g.party.first.shiny,
                        ),
                        () => go(2),
                        tip: '파트너 보기',
                      ),
                      gap(4),
                      label(g.party.first.name),
                      gap(),
                      Row(
                        children: [
                          click(
                            const SizedBox(
                              width: 34,
                              height: 34,
                              child: Icon(
                                Icons.refresh,
                                size: 20,
                                color: muted,
                              ),
                            ),
                            () => act(() {
                              g.focus = 1500;
                              g.focusing = false;
                            }),
                            tip: '타이머 초기화',
                          ),
                          gap(4),
                          Expanded(
                            child: button(
                              g.focusing ? '일시 정지' : '집중 시작',
                              toggleFocus,
                              primary: true,
                              height: 34,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            pad: 7,
          ),
        ),
        gap(),
        Row(
          children: [
            Expanded(
              child: button(
                '${regions[g.region]} · ${areas[g.area]}  ›',
                g.gym ? null : () => sub("map"),
              ),
            ),
            gap(),
            Expanded(
              child: button(
                g.enemy != null
                    ? '배틀 이어가기'
                    : g.free
                    ? '첫 조우 무료'
                    : '야생 조우',
                () => go(4),
                primary: true,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget map() => Column(
    children: [
      heading('탐험 지역', button('돌아가기', back, height: 29)),
      gap(6),
      regionRow(
        g.region,
        (v) => act(() {
          g.region = v;
          g.area = 0;
        }),
      ),
      gap(10),
      for (int r = 0; r < 3; r++)
        Padding(
          padding: const EdgeInsets.only(bottom: 5),
          child: Row(
            children: [
              for (int c = r * 3; c < r * 3 + 3; c++)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: button(
                      c <= g.badges[g.region] ? areas[c] : '배지 $c개',
                      c <= g.badges[g.region]
                          ? () => act(() => g.area = c)
                          : null,
                      primary: c == g.area,
                      height: 37,
                    ),
                  ),
                ),
            ],
          ),
        ),
      gap(5),
      label('이곳에서 만나는 친구들', color: muted, size: 12),
      Expanded(
        child: GridView.count(
          key: ValueKey((g.area, g.region)),
          crossAxisCount: 8,
          children: [
            for (final id in pool(g.region, g.area))
              Tooltip(
                message: speciesName(id),
                child: Portrait(lib, id, 28, icon: true),
              ),
          ],
        ),
      ),
      button(
        g.exploring ? '탐험 일시 정지' : '탐험 재개',
        () => act(() {
          g.exploring = !g.exploring;
          if (!g.exploring) g.focusing = false;
        }),
      ),
    ],
  );
}
