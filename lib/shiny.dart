import 'dart:ui' as ui;
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart' show HSVColor;

import 'shiny_rules.dart';

/// Each target is a shadow and highlight. Interpolating along a ramp keeps
/// local contrast, unlike applying a single hue rotation to the entire sprite.
const _ramps = <String, (int, int)>{
  'g': (0x145835, 0x9bea6a),
  'l': (0x588526, 0xddfa75),
  'm': (0x167564, 0x7bf6b3),
  'a': (0x12636a, 0x57f6eb),
  'b': (0x233b96, 0x78c5ff),
  'i': (0x447fc5, 0xccf7ff),
  'p': (0x57348d, 0xdc9fff),
  'f': (0xa02c70, 0xffabd8),
  'r': (0x95182f, 0xff6958),
  'o': (0xad4722, 0xffad56),
  'y': (0xbb7220, 0xffed53),
  'j': (0xa65612, 0xffcc36),
  'k': (0x181729, 0x555564),
  'w': (0x837e98, 0xf6f6ff),
  's': (0x404557, 0xb0bbce),
  'd': (0x252448, 0x586ba2),
  'c': (0x4294a8, 0x90ecff),
  't': (0x603d36, 0xcf855b),
  'h': (0x756395, 0xe6c9ff),
  'e': (0xbe8f5a, 0xfff4c6),
  'n': (0x32213a, 0x744268),
  'z': (0xe27782, 0xffdfda),
};

String _family(HSVColor hsv) {
  final h = hsv.hue, v = hsv.value, s = hsv.saturation;
  if (s < .135) return v > .70 ? 'L' : 'S';
  if (h < 12 || h >= 350) return 'R';
  if (h < 67 && v > .85 && s < .44) return 'E';
  if (h < 48 && s < .52) return 'T';
  if (h < 38) return 'O';
  if (h < 67) return 'Y';
  if (h < 160) return 'G';
  if (h < 192) return 'C';
  if (h < 245) return 'B';
  return h < 294 ? 'P' : 'F';
}

int shinyRgb(int rgb, String rule) {
  // The shared dark inks and highlights are not body colours.
  if (const {
    0x313131,
    0x525252,
    0x404040,
    0x656565,
    0xffffff,
    0x2b2b2b,
    0,
  }.contains(rgb)) {
    return rgb;
  }
  final hsv = HSVColor.fromColor(ui.Color(0xff000000 | rgb));
  final index = rule.indexOf(_family(hsv));
  if (index < 0) return rgb;
  final (low, high) = _ramps[rule[index + 1]]!;
  final t = ((hsv.value - .28) / .72).clamp(0.0, 1.0);
  int channel(int shift) {
    final a = (low >> shift) & 255;
    return (a + (((high >> shift) & 255) - a) * t).round() << shift;
  }

  return channel(16) | channel(8) | channel(0);
}

String ruleFor(String stem) =>
    formRules[stem] ?? shinyRules[int.parse(stem.substring(0, 3))];

/// Palette swap during drawing, without changing the source PNG or mask.
/// The picture contains only the changed pixels at their native coordinates.
ui.Picture shinyLayer(String stem, ByteData rgba, int width, int height) {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  final paint = ui.Paint()..isAntiAlias = false;
  final palette = <int, int>{};
  final rule = ruleFor(stem);
  for (int y = 0; y < height; y++) {
    for (int x = 0; x < width; x++) {
      final pixel = rgba.getUint32((y * width + x) * 4);
      if (pixel & 255 == 0) continue;
      final rgb = pixel >> 8;
      if (stem == '006' && x >= width * .72 && y < height * .44) continue;
      final target = palette.putIfAbsent(rgb, () => shinyRgb(rgb, rule));
      if (target == rgb) continue;
      paint.color = ui.Color(((pixel & 255) << 24) | target);
      canvas.drawRect(
        ui.Rect.fromLTWH(x.toDouble(), y.toDouble(), 1, 1),
        paint,
      );
    }
  }
  return recorder.endRecording();
}
