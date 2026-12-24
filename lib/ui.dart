import 'package:material_ui/material_ui.dart';

const ink = Color(0xff0c0d20),
    panel = Color(0xff1a1e37),
    line = Color(0xff363c5e),
    mint = Color(0xff67ffcb),
    gold = Color(0xffffd655),
    muted = Color(0xffb4bad6),
    red = Color(0xffff7c85);
Widget label(
  String value, {
  double size = 14,
  Color color = Colors.white,
  FontWeight weight = FontWeight.w700,
}) => Text(
  value,
  style: TextStyle(
    fontSize: size,
    color: color,
    fontWeight: weight,
    height: 1.25,
  ),
  maxLines: 1,
  overflow: TextOverflow.ellipsis,
);
Widget gap([double size = 8]) => SizedBox(height: size, width: size);
Widget tile(
  Widget child, {
  double pad = 12,
  Color color = panel,
  Color stroke = Colors.transparent,
  Gradient? gradient,
}) => DecoratedBox(
  decoration: BoxDecoration(
    color: color,
    gradient: gradient,
    border: Border.all(color: stroke),
    borderRadius: BorderRadius.circular(12),
  ),
  child: Padding(padding: EdgeInsets.all(pad), child: child),
);
Widget click(Widget child, VoidCallback? onTap, {String? tip}) {
  final button = Semantics(
    button: true,
    enabled: onTap != null,
    child: MouseRegion(
      cursor: onTap == null
          ? SystemMouseCursors.basic
          : SystemMouseCursors.click,
      child: Opacity(
        opacity: onTap == null ? 0.46 : 1.0,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: onTap,
            child: child,
          ),
        ),
      ),
    ),
  );
  return tip == null ? button : Tooltip(message: tip, child: button);
}

Widget button(
  String title,
  VoidCallback? action, {
  bool primary = false,
  double height = 38,
  IconData? icon,
}) => click(
  Container(
    height: height,
    decoration: BoxDecoration(
      color: primary ? mint : panel,
      border: Border.all(color: primary ? mint : line),
      borderRadius: BorderRadius.circular(9),
    ),
    padding: const EdgeInsets.symmetric(horizontal: 8),
    alignment: Alignment.center,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 17, color: primary ? ink : mint),
          gap(5),
        ],
        Flexible(
          child: label(title, size: 13, color: primary ? ink : Colors.white),
        ),
      ],
    ),
  ),
  action,
);
Widget dangerButton(String title, VoidCallback? action) => click(
  Container(
    height: 38,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: const Color(0xff3a1d2a),
      borderRadius: BorderRadius.circular(9),
      border: Border.all(color: const Color(0xff8d3947)),
    ),
    child: label(title, size: 13, color: red),
  ),
  action,
);

Widget bar(double value, {Color? color, double height = 7}) => ClipRRect(
  borderRadius: BorderRadius.circular(6),
  child: LinearProgressIndicator(
    value: value,
    backgroundColor: const Color(0xff090d1b),
    minHeight: height,
    color:
        color ??
        (value < .25
            ? red
            : value < .5
            ? gold
            : mint),
  ),
);
Widget heading(String title, [Widget? right]) => SizedBox(
  height: 34,
  child: Row(
    children: [
      Expanded(child: label(title, size: 17)),
      ?right,
    ],
  ),
);
