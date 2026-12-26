import 'localized_names.dart';
import 'messages.dart';

/// A single desktop process hosts one game, including its native partner.
/// The device setting is separate from the game's save and portable backups.
enum AppLanguage {
  ko('한국어'),
  en('English'),
  ja('日本語');

  const AppLanguage(this.title);
  final String title;

  static AppLanguage? fromCode(String? code) =>
      values.where((value) => value.name == code).firstOrNull;

  static AppLanguage resolve(String? preference, Iterable<String> system) {
    final explicit = fromCode(preference);
    if (explicit != null) return explicit;
    for (final code in system) {
      final supported = fromCode(code);
      if (supported != null) return supported;
    }
    return en;
  }
}

AppLanguage language = AppLanguage.ko;

String _pick(String original, (String, String)? pair) => switch (language) {
  AppLanguage.ko => original,
  AppLanguage.en => pair?.$1 ?? original,
  AppLanguage.ja => pair?.$2 ?? original,
};

/// Translate a catalog name at display time. Type calculations and save keys
/// always use the original values, even where a term is also a UI label.
String term(String key) => _pick(key, localizedNames[key] ?? messages[key]);

// Accept either kana spelling in Japanese searches, and straight apostrophes
// for names such as Farfetch’d. Keep the original spelling for display.
String searchKey(String value) => value
    .toLowerCase()
    .replaceAll('’', "'")
    .replaceAll('é', 'e')
    .replaceAllMapped(
      RegExp('[ァ-ヶ]'),
      (match) => String.fromCharCode(match[0]!.codeUnitAt(0) - 0x60),
    );

String searchTerms(String key) {
  final pair = localizedNames[key];
  return searchKey(pair == null ? key : '$key\n${pair.$1}\n${pair.$2}');
}

// Badge, city, and species names can have the same spelling in Korean.
String gymLeader(String key) => _pick(key, leaderNames[key]);
String gymCity(String key) => _pick(key, gymCities[key]);
String gymBadge(String key) => _pick(key, badgeNames[key]);
String gymTip(String key) => _pick(key, gymTips[key]);

final _slot = RegExp(r'\{(\d+)\}');

/// Templates use numbered arguments so each language can reorder them.
/// Values are inserted once, never interpreted as new templates.
String tr(String key, [List<Object?> args = const []]) {
  final template = _pick(key, messages[key] ?? localizedNames[key]);
  if (args.isEmpty) return template;
  return template.replaceAllMapped(
    _slot,
    (match) => args[int.parse(match[1]!)].toString(),
  );
}
