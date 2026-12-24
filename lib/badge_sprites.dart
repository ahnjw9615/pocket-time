import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Sprites from the supplied chart in gym order. Each frame stores its width
/// and height (one byte each), then the original row-major RGB samples. The
/// one-pixel border supplies a separate colour key for each badge.
class BadgeSprite extends StatelessWidget {
  const BadgeSprite(this.id, {super.key});
  final int id;
  static Future<List<ui.Image>>? _atlas;

  static Future<List<ui.Image>> load() => _atlas ??= _read();

  static Future<List<ui.Image>> _read() async {
    final packed = await rootBundle.load('assets/badges.rgb.gz');
    final data = gzip.decode(Uint8List.sublistView(packed));
    final frames = <Future<ui.Image>>[];
    int pos = 0;
    while (pos < data.length) {
      final w = data[pos++], h = data[pos++];
      final end = pos + w * h * 3;
      if (w < 3 || h < 3 || end > data.length) {
        throw const FormatException('잘못된 배지 데이터');
      }
      final frame = Completer<ui.Image>();
      ui.decodeImageFromPixels(
        _key(data.sublist(pos, end), w, h, frames.length),
        w,
        h,
        ui.PixelFormat.rgba8888,
        frame.complete,
      );
      frames.add(frame.future);
      pos = end;
    }
    final images = await Future.wait(frames);
    _atlas = SynchronousFuture(images);
    return images;
  }

  static Uint8List _key(List<int> rgb, int w, int h, int id) {
    final rgba = Uint8List(w * h * 4);
    final (r, g, b) = (rgb[0], rgb[1], rgb[2]);
    // Several badges share colours with their cell. Only key out pixels
    // connected to its border so matching interior facets stay opaque.
    final outside = Uint8List(w * h);
    final pending = <int>[];
    void visit(int pixel) {
      if (outside[pixel] != 0) return;
      final i = pixel * 3;
      if ((rgb[i] - r).abs() > 12 ||
          (rgb[i + 1] - g).abs() > 12 ||
          (rgb[i + 2] - b).abs() > 12) {
        return;
      }
      outside[pixel] = 1;
      pending.add(pixel);
    }

    visit(0);
    // The Rain Badge has an enclosed triangular opening between the drops.
    if (id == 23) visit(26 * w + 18);
    while (pending.isNotEmpty) {
      final p = pending.removeLast();
      if (p % w > 0) visit(p - 1);
      if (p % w < w - 1) visit(p + 1);
      if (p >= w) visit(p - w);
      if (p + w < w * h) visit(p + w);
    }
    final neighbors = [-w - 1, -w, -w + 1, -1, 1, w - 1, w, w + 1];
    for (int pixel = w; pixel < w * (h - 1); pixel++) {
      if (outside[pixel] != 0 || pixel % w == 0 || pixel % w == w - 1) continue;
      final i = pixel * 3;
      final j = pixel * 4;
      int alpha = 255;
      if (neighbors.any((delta) => outside[pixel + delta] != 0)) {
        // Edge samples are a mix of the badge and the cell colour. Estimate
        // coverage from the channel with the greatest relative contrast.
        alpha = 0;
        for (int c = 0; c < 3; c++) {
          final key = rgb[c], value = rgb[i + c];
          final range = value > key ? 255 - key : key;
          if (range > 0) {
            alpha = math.max(alpha, ((value - key).abs() * 255 / range).ceil());
          }
        }
      }
      for (int c = 0; c < 3; c++) {
        // Flutter consumes premultiplied RGBA.
        final value = rgb[i + c] - (rgb[c] * (255 - alpha) ~/ 255);
        // Soft outer lines can carry a complementary fringe after keying.
        rgba[j + c] = alpha < 160 ? value * alpha ~/ 160 : value;
      }
      rgba[j + 3] = alpha;
    }
    return rgba;
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<ui.Image>>(
    future: load(),
    builder: (context, snapshot) => RawImage(
      image: snapshot.data?[id],
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
    ),
  );
}
