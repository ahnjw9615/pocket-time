import 'package:flutter/widgets.dart';

class BallIcon extends StatelessWidget {
  const BallIcon(this.kind, {super.key, this.size = 32});
  final int kind;
  final double size;
  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _Ball(kind));
}

class _Ball extends CustomPainter {
  const _Ball(this.kind);
  final int kind;
  @override
  void paint(Canvas canvas, Size size) {
    const layout = [
      '    ####    ',
      '  ##aaaa##  ',
      ' #aabbbbaa# ',
      ' #abbbbbaa# ',
      '#abwwbbbaaa#',
      '#abbb##baaa#',
      '#####ww#####',
      '#wssw##wwww#',
      ' #wwwwwwws# ',
      ' #swwwwwss# ',
      '  ##ssss##  ',
      '    ####    ',
    ];
    const colors = [
      {'a': 0xffbc3436, 'b': 0xffff5845},
      {'a': 0xff3357ba, 'b': 0xff699dff},
      {'a': 0xff373447, 'b': 0xff52576c},
    ];
    final palette = {
      '#': 0xff08091a,
      's': 0xffa9b3cc,
      'w': 0xfffffaf3,
      ...colors[kind],
    };
    final p = Paint()..isAntiAlias = false;
    canvas.scale(size.width / 12, size.height / 12);
    for (int y = 0; y < 12; y++) {
      for (int x = 0; x < 12; x++) {
        int? color = palette[layout[y][x]];
        if (color == null) continue;
        if (kind > 0 && (x == 3 || x == 8) && y >= 2 && y <= 4) {
          color = kind == 1 ? 0xffff5454 : 0xffffca32;
        }
        if (kind == 2 && y == 2 && x >= 3 && x <= 8) color = 0xffffca32;
        canvas.drawRect(
          Rect.fromLTWH(x.toDouble(), y.toDouble(), 1, 1),
          p..color = Color(color),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_Ball old) => old.kind != kind;
}

/// A little tiled treatment room, drawn on a 168 by 94 logical pixel grid.
class Clinic extends CustomPainter {
  const Clinic();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 168, size.height / 94);
    final p = Paint()..isAntiAlias = false;
    void rect(int x, int y, int w, int h, int rgb) {
      canvas.drawRect(
        Rect.fromLTWH(x.toDouble(), y.toDouble(), w.toDouble(), h.toDouble()),
        p..color = Color(0xff000000 | rgb),
      );
    }

    const outline = 0x493c61,
        cream = 0xfff4d4,
        shadow = 0xbc916d,
        red = 0xe95e59;
    void box(int x, int y, int w, int h, int fill, [int edge = outline]) {
      rect(x, y, w, h, edge);
      rect(x + 1, y + 1, w - 2, h - 2, fill);
    }

    void plant(int x, int y) {
      rect(x - 6, y + 1, 13, 2, shadow);
      box(x - 4, y - 4, 9, 6, 0xc06b50);
      rect(x - 3, y - 2, 2, 3, 0xf89c69);
      for (final (dx, dy, c) in [
        (-5, -8, 0x379575),
        (1, -8, 0x419c79),
        (-2, -12, 0x83c762),
        (-3, -6, 0x54b053),
      ]) {
        box(x + dx, y + dy, 6, 5, c, 0x2c6860);
        rect(x + dx + 1, y + dy + 1, 3, 1, 0xcfea73);
      }
    }

    void monitor(int x, int y) {
      box(x, y, 17, 17, 0x7294b8);
      box(x + 2, y + 2, 13, 8, 0x67dbde);
      rect(x + 3, y + 3, 7, 1, 0xd9fbff);
      rect(x + 3, y + 4, 2, 3, 0xa2eef0);
      rect(x + 3, y + 12, 7, 2, outline);
      rect(x + 12, y + 12, 2, 2, 0xffb053);
      box(x - 1, y + 15, 19, 5, 0xdddae2);
    }

    rect(0, 0, 168, 94, 0x18172a);
    // Stepped edges, clapboard walls and tiled floor.
    for (int i = 0; i < 8; i++) {
      rect(12 - i, 2 + i, 144 + 2 * i, 81, 0xe39160);
      rect(13 - i, 3 + i, 142 + 2 * i, 77, cream);
    }
    for (int y = 28; y < 87; y += 2) {
      final edge = y < 36
          ? 7 + (36 - y)
          : y >= 80
          ? 7 + (y - 80)
          : 7;
      rect(edge, y, 168 - 2 * edge, 2, 0xe9bd81);
      for (int x = 8; x < 160; x += 8) {
        if (x < edge || x + 8 > 168 - edge) continue;
        rect(x, y, 7, 2, y % 8 == 4 ? 0xffe2a3 : 0xf7d598);
        if (y % 8 == 6) rect(x + 1, y, 2, 1, 0xffeeb8);
      }
    }
    for (int i = 0; i < 6; i++) {
      rect(6 + i, 10 - i, 1, 29 - i, 0xcb765d);
      rect(161 - i, 10 - i, 1, 29 - i, 0xcb765d);
    }
    box(12, 5, 144, 24, 0xffebbd, 0xbb755a);
    rect(13, 6, 142, 3, red);
    rect(13, 9, 142, 1, 0xff9e6a);
    rect(13, 25, 142, 3, 0xe9ad7d);
    for (final x in [19, 121]) {
      box(x, 12, 28, 12, 0x6096bc);
      for (int j = 0; j < 3; j++) {
        rect(x + 2 + j * 9, 13, 7, 9, 0x94deed);
        rect(x + 2 + j * 9, 14, 4, 2, 0xe3ffff);
      }
      rect(x - 1, 23, 30, 2, 0xb17c69);
    }
    for (final x in [52, 100]) {
      box(x, 11, 16, 16, 0xe2bbb8);
      for (int j = 0; j < 3; j++) {
        rect(x + 2, 13 + j * 4, 12, 3, 0x845f77);
        for (int i = 0; i < 4; i++) {
          rect(
            x + 3 + i * 3,
            13 + j * 4,
            2,
            2,
            [0xf6bb5a, 0x97cee4, 0xee7470, 0x87c77e][i],
          );
        }
      }
    }
    box(70, 6, 28, 22, 0xf6957d);
    box(72, 7, 24, 19, red);
    rect(82, 9, 4, 12, cream);
    rect(78, 13, 12, 4, cream);
    for (final x in [15, 140]) {
      monitor(x, 29);
    }
    plant(39, 34);
    plant(128, 34);
    // Attendant and counter.
    box(80, 27, 8, 8, cream);
    rect(78, 22, 12, 7, outline);
    rect(79, 20, 10, 4, outline);
    rect(79, 22, 10, 6, 0xdd4e63);
    rect(80, 21, 8, 2, 0xff8b88);
    rect(79, 20, 10, 2, cream);
    rect(81, 19, 6, 2, cream);
    rect(83, 19, 2, 2, red);
    rect(81, 25, 6, 5, 0xffcd94);
    rect(81, 25, 1, 2, outline);
    rect(86, 25, 1, 2, outline);
    rect(83, 30, 2, 3, red);
    rect(47, 43, 74, 3, shadow);
    box(48, 34, 72, 10, 0xb84856);
    for (int x = 51; x < 118; x += 4) {
      rect(x, 39, 2, 4, 0xd85b56);
    }
    box(45, 32, 78, 7, 0xff8b6a);
    rect(47, 33, 74, 2, 0xffccb0);
    box(75, 37, 18, 5, cream, 0x994852);
    for (final x in [52, 103]) {
      box(x, 28, 13, 8, 0xc9daeb);
      box(x + 2, 29, 9, 5, 0x4483a0);
      rect(x + 4, 31, 5, 1, 0x83e3cf);
    }
    // Seating, side tables and a central floor medallion.
    for (final x in [17, 125]) {
      rect(x, 66, 26, 2, shadow);
      box(x, 54, 26, 12, 0x6370a3);
      for (int j = 0; j < 3; j++) {
        box(x + 1 + 8 * j, 53, 8, 9, 0x8ac7d5);
        rect(x + 2 + 8 * j, 54, 6, 2, 0xc4f9ee);
        rect(x + 2 + 8 * j, 61, 6, 2, 0x528da7);
      }
      plant(x + 12, 79);
    }
    rect(68, 55, 32, 13, 0xe5b37b);
    rect(71, 52, 26, 19, 0xe5b37b);
    rect(73, 53, 22, 17, 0xffe6ac);
    rect(70, 56, 28, 11, 0xffe6ac);
    rect(82, 55, 4, 13, 0xefbc83);
    rect(77, 59, 14, 4, 0xefbc83);
    box(70, 79, 28, 12, red);
    box(72, 80, 24, 10, 0xf67a63, cream);
    rect(83, 82, 2, 6, cream);
    rect(81, 84, 6, 2, cream);
  }

  @override
  bool shouldRepaint(Clinic old) => false;
}
