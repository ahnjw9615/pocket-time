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

// One square per source pixel on the center's tile grid.
class CenterNurse extends CustomPainter {
  const CenterNurse();

  static const _nurse = [
    '       ######',
    '     ##pppppp##',
    '    #pllllllllp#',
    '   #plllllllpllp#',
    '  #plllsssssspllp#',
    '  #pllswwwwwbsllp#',
    ' #pllsbwwwwwbbslpp#',
    ' #plppswwwwwbspppp#',
    ' #plpppsssssspppdp#',
    '  #pplllpllplllpd#',
    ' #dpllpplpplpplppd#',
    ' #ppdpffpeepffpdpd#',
    ' #pdfeffffffffefd#',
    ' #pdfefoffffofefdp#',
    ' #pdfefoffffofefdp#',
    ' #ddpfeffffffefpdd#',
    '  #ddpffeeeeffpdd#',
    '   ##ds#ffff#sd##',
    '   #sbbs#ee#sbbs#',
    '   #bwwbbwwbbwwb#',
    '   #bwwwbwwbwwwb#',
  ];
  static const _colors = {
    '#': 0xff35293d,
    'o': 0xff604462,
    'd': 0xff953c58,
    'p': 0xffdb627e,
    'l': 0xffff93a7,
    'e': 0xffeb9567,
    'f': 0xffffd4a3,
    's': 0xff51547b,
    'b': 0xff9ca4d0,
    'w': 0xfff9faff,
  };

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..isAntiAlias = false;
    for (var y = 0; y < _nurse.length; y++) {
      final row = _nurse[y];
      for (var x = 0; x < row.length; x++) {
        final color = _colors[row[x]];
        if (color == null) continue;
        canvas.drawRect(
          Rect.fromLTWH(x.toDouble(), y.toDouble(), 1, 1),
          paint..color = Color(color),
        );
      }
    }
  }

  @override
  bool shouldRepaint(CenterNurse oldDelegate) => false;
}
