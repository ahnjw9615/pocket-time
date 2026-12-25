/// Only numeric usage and the game clock are part of a receipt. Permission
/// and local paths live in device preferences, never in an imported save.
enum AiTool {
  codex('Codex', 'CODEX_HOME', '.codex', 'sessions', 1),
  claude('Claude Code', 'CLAUDE_CONFIG_DIR', '.claude', 'projects', 2);

  const AiTool(this.label, this.variable, this.home, this.folder, this.bit);
  final String label, variable, home, folder;
  final int bit;
}

typedef AiWindow = ({int from, int to, int tools});

class AiUsage {
  const AiUsage({this.codex = 0, this.claude = 0, this.unavailable = 0});
  final int codex, claude, unavailable;
  int get total => codex + claude;

  static int firstTarget(int minutes) => minutes * 400;
  static int target(int minutes) => firstTarget(minutes) * 3;

  // Each block of 400 tokens/minute earns 40%, then 5% for each of
  // two further blocks. Interpolate within blocks and round only the XP.
  int _weightedPercent(int minutes) {
    final first = firstTarget(minutes);
    final tokens = total.clamp(0, target(minutes));
    return tokens <= first ? 40 * tokens : 40 * first + 5 * (tokens - first);
  }

  int bonus(int xp, int minutes) =>
      xp * _weightedPercent(minutes) ~/ (100 * firstTarget(minutes));
  double percent(int minutes) =>
      _weightedPercent(minutes) / firstTarget(minutes);

  // Never advertise the next milestone before the required token arrives.
  static String rateLabel(double percent) {
    final tenths = (percent * 10).floor();
    return tenths % 10 == 0 ? '+${tenths ~/ 10}%' : '+${tenths / 10}%';
  }

  String previewLabel(int minutes) =>
      total >= target(minutes) ? 'MAX +50%' : rateLabel(percent(minutes));

  List<int> toJson() => [codex, claude, unavailable];
  factory AiUsage.read(Object? data) {
    if (data case [final int a, final int b, final int missing]
        when a >= 0 &&
            b >= 0 &&
            a <= 0x7fffffff &&
            b <= 0x7fffffff &&
            missing >= 0 &&
            missing <= 3) {
      return AiUsage(codex: a, claude: b, unavailable: missing);
    }
    throw const FormatException('잘못된 AI 사용량');
  }
}
