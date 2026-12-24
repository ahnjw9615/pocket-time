import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'shiny.dart';
import 'sprite_gaps.dart';

/// Original PNGs are drawn through a pixel-aligned silhouette. Only white
/// connected to the border or a verified gap is removed, preserving highlights.
class Sprite {
  Sprite._(this.image, this.silhouette, this.stem, this.pixels);
  final String stem;
  final ByteData pixels;
  late final ui.Image shinyImage = _rasterize(
    image,
    silhouette,
    overlay: shinyLayer(stem, pixels, image.width, image.height),
  );

  // Clip once at the native pixel grid. Clipping a scaled texture instead can
  // sample a white pixel just outside the mask at fractional display sizes.
  static ui.Image _rasterize(
    ui.Image source,
    Path mask, {
    ui.Picture? overlay,
  }) {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..clipPath(mask, doAntiAlias: false);
    canvas.drawImage(
      source,
      Offset.zero,
      Paint()..filterQuality = FilterQuality.none,
    );
    if (overlay != null) canvas.drawPicture(overlay);
    final picture = recorder.endRecording();
    try {
      return picture.toImageSync(source.width, source.height);
    } finally {
      picture.dispose();
      overlay?.dispose();
    }
  }

  final ui.Image image;
  final Path silhouette;
  static final _cache = <String, Future<Sprite>>{};
  static Future<Sprite> load(String path) => _cache.putIfAbsent(path, () async {
    final file = await rootBundle.load(path);
    final codec = await ui.instantiateImageCodec(
      file.buffer.asUint8List(file.offsetInBytes, file.lengthInBytes),
    );
    try {
      final frame = await codec.getNextFrame();
      final img = frame.image;
      try {
        final pixels = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
        if (pixels == null) throw FormatException(path);
        final stem = path.split('/').last.split('.').first;
        final silhouette = mask(pixels, img.width, img.height, stem: stem);
        final sprite = Sprite._(
          _rasterize(img, silhouette),
          silhouette,
          stem,
          pixels,
        );
        // Re-entering battle or switching tabs should draw cached art on frame one.
        _cache[path] = SynchronousFuture(sprite);
        return sprite;
      } finally {
        img.dispose();
      }
    } finally {
      codec.dispose();
    }
  });

  static Path mask(ByteData pixels, int w, int h, {String? stem}) {
    final outside = Uint8List(w * h);
    final pending = <int>[];
    void visit(int i) {
      if (outside[i] != 0 || pixels.getUint32(i * 4) != 0xffffffff) return;
      outside[i] = 1;
      pending.add(i);
    }

    for (var x = 0; x < w; x++) {
      visit(x);
      visit((h - 1) * w + x);
    }
    for (var y = 0; y < h; y++) {
      visit(y * w);
      visit(y * w + w - 1);
    }
    for (final (x, y) in spriteGaps[stem] ?? const <(int, int)>[]) {
      if (x < w && y < h) visit(y * w + x);
    }
    while (pending.isNotEmpty) {
      final i = pending.removeLast();
      if (i % w > 0) visit(i - 1);
      if (i % w < w - 1) visit(i + 1);
      if (i >= w) visit(i - w);
      if (i + w < w * h) visit(i + w);
    }
    final path = Path();
    for (var y = 0; y < h; y++) {
      var x = 0;
      while (x < w) {
        if (outside[y * w + x] != 0) {
          x++;
          continue;
        }
        final start = x;
        while (x < w && outside[y * w + x] == 0) {
          x++;
        }
        path.addRect(
          Rect.fromLTRB(start.toDouble(), y.toDouble(), x.toDouble(), y + 1.0),
        );
      }
    }
    return path;
  }
}

class SpritePainter extends CustomPainter {
  const SpritePainter(this.sprite, this.alignment, {this.shiny = false});
  final bool shiny;
  final Sprite sprite;
  final Alignment alignment;
  @override
  void paint(Canvas canvas, Size size) {
    final img = shiny ? sprite.shinyImage : sprite.image;
    final source = Size(img.width.toDouble(), img.height.toDouble());
    final fitted = applyBoxFit(BoxFit.contain, source, size).destination;
    final rect = alignment.inscribe(fitted, Offset.zero & size);
    canvas.save();
    canvas.translate(rect.left, rect.top);
    canvas.scale(rect.width / source.width, rect.height / source.height);
    canvas.drawImage(
      img,
      Offset.zero,
      Paint()
        ..filterQuality = FilterQuality.none
        ..isAntiAlias = false,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(SpritePainter old) =>
      sprite != old.sprite || alignment != old.alignment || shiny != old.shiny;
}
