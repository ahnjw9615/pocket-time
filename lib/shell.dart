import 'package:material_ui/material_ui.dart';

import 'i18n.dart';
import 'ui.dart';

enum Shell {
  charcoal('차콜', 0xff454956),
  grape('그레이프', 0xff665288),
  ocean('오션', 0xff395f86),
  teal('청록', 0xff437b79),
  berry('베리', 0xff934763),
  honey('허니', 0xffc4a05c),
  butter('버터', 0xffecd99b),
  yellow('노랑', 0xffffd222);

  const Shell(this._labelText, this._value);
  final String _labelText;
  String get labelText => tr(_labelText);
  final int _value;
  Color get swatch => Color(_value);

  Widget frame() {
    const base = Stack(
      fit: StackFit.expand,
      children: [
        Image(image: AssetImage('design/home-v4.png'), fit: BoxFit.fill),
        // The reference artwork includes a lamp and POWER label. Continue
        // the black bezel across both in the shell's 460 × 690 coordinates.
        Positioned(
          left: 32,
          top: 87,
          width: 19,
          height: 27,
          child: ColoredBox(color: Color(0xff090909)),
        ),
      ],
    );
    if (this == yellow) return base;
    // Use the yellow plastic's red/blue contrast. Neutrals (buttons,
    // reflections and the black bezel) stay on the identity line.
    final r = swatch.r, g = swatch.g, b = swatch.b;
    return ColorFiltered(
      colorFilter: ColorFilter.matrix([
        r - .32,
        .32,
        1 - r,
        0,
        0,
        g - .44,
        .44,
        1 - g,
        0,
        0,
        b - .38,
        .38,
        1 - b,
        0,
        0,
        0,
        0,
        0,
        1,
        0,
      ]),
      child: base,
    );
  }
}

class ShellPicker extends StatelessWidget {
  const ShellPicker({
    super.key,
    required this.selected,
    required this.select,
    this.languageButton,
  });
  final Widget? languageButton;
  final Shell selected;
  final ValueChanged<Shell> select;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      Row(
        children: [
          Flexible(child: label(tr('본체 색상'))),
          gap(),
          Expanded(child: label(selected.labelText, size: 12, color: mint)),
          ?languageButton,
        ],
      ),
      gap(4),
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          for (final s in Shell.values)
            Semantics(
              selected: s == selected,
              label: s.labelText,
              child: click(
                SizedBox.square(
                  dimension: 36,
                  child: Center(
                    child: Container(
                      width: 30,
                      height: 30,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: s.swatch,
                        border: Border.all(
                          color: s == selected ? mint : Colors.white30,
                          width: s == selected ? 2 : 1,
                        ),
                      ),
                      child: s == selected
                          ? Icon(
                              Icons.check_rounded,
                              size: 18,
                              color: s.swatch.computeLuminance() > .45
                                  ? ink
                                  : Colors.white,
                            )
                          : null,
                    ),
                  ),
                ),
                () => select(s),
                tip: s.labelText,
              ),
            ),
        ],
      ),
    ],
  );
}
