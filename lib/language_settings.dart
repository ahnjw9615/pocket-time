part of 'main.dart';

extension _LanguageSettings on _ConsoleState {
  Widget languageButton() => click(
    Container(
      height: 26,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: raised,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.language, size: 16, color: mint),
          gap(5),
          label(language.title, size: 12, color: mint),
          const Icon(Icons.chevron_right, size: 15, color: mint),
        ],
      ),
    ),
    importing
        ? null
        : () {
            languageError = false;
            go(_settingsPage, 'language');
          },
    tip: tr('언어'),
  );

  void selectLanguage(AppLanguage? choice) {
    try {
      widget.onLanguageChanged(choice);
      refresh(() {
        languageError = false;
        notice = receipt = badgeNotice = backupNotice = '';
        aiStatus.clear();
      });
    } on SqliteException {
      refresh(() => languageError = true);
    }
  }

  Widget languageSettings() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      heading(tr('언어'), button(tr('돌아가기'), back, height: 30)),
      gap(10),
      for (final choice in <AppLanguage?>[null, ...AppLanguage.values]) ...[
        Semantics(
          selected: widget.preference == choice,
          child: click(
            tile(
              Row(
                children: [
                  Icon(
                    choice == null ? Icons.computer : Icons.language,
                    color: widget.preference == choice ? mint : muted,
                    size: 20,
                  ),
                  gap(10),
                  label(choice?.title ?? tr('시스템 설정'), size: 15),
                  if (choice == null) ...[
                    gap(10),
                    label(_deviceLanguage().title, size: 12, color: muted),
                  ],
                  const Spacer(),
                  if (widget.preference == choice)
                    const Icon(Icons.check_rounded, color: mint, size: 20),
                ],
              ),
              stroke: widget.preference == choice ? mint : line,
              color: widget.preference == choice ? raised : panel,
            ),
            () => selectLanguage(choice),
          ),
        ),
        gap(),
      ],
      if (languageError) label(tr('언어를 저장할 수 없어.'), color: red),
      const Spacer(),
      button(tr('홈으로'), () => go(0), primary: true),
    ],
  );
}
