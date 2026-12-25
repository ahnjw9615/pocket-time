// Run from the project root with fvm flutter test tools/generate_app_icons.dart.
// App icons use the standalone ball. The README keeps the console artwork.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';

const _windows = [16, 20, 24, 32, 40, 48, 64, 96, 128, 256];
const _mac = [16, 32, 64, 128, 256, 512, 1024];
const _catalog = 'macos/Runner/Assets.xcassets/AppIcon.appiconset';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('Render the Pocket Time application icons', () async {
    final frames = <int, Uint8List>{};
    for (final size in {..._windows, ..._mac}) {
      frames[size] = await _render(size, (canvas) {
        canvas
          ..translate(128, 128)
          ..scale(2.18);
        _drawBall(canvas, size <= 24);
      });
    }
    for (final size in _mac) {
      File('$_catalog/app_icon_$size.png').writeAsBytesSync(frames[size]!);
    }
    File('windows/runner/resources/app_icon.ico')
        .writeAsBytesSync(_ico(frames));
  });

  test('Render the Pocket Time README logo', () async {
    File('design/readme-logo.png')
        .writeAsBytesSync(await _render(256, _drawConsole));
  });
}

Future<Uint8List> _render(int size, void Function(Canvas) draw) async {
  final recorder = PictureRecorder();
  draw(Canvas(recorder)..scale(size / 256));
  final picture = recorder.endRecording();
  final image = await picture.toImage(size, size);
  final data = await image.toByteData(format: ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return Uint8List.sublistView(data!);
}

// Windows accepts PNG payloads in an ICO directory. 256 is encoded as zero.
Uint8List _ico(Map<int, Uint8List> frames) {
  final header = ByteData(6 + 16 * _windows.length)
    ..setUint16(2, 1, Endian.little)
    ..setUint16(4, _windows.length, Endian.little);
  var offset = header.lengthInBytes;
  for (final (index, size) in _windows.indexed) {
    final i = 6 + index * 16;
    final length = frames[size]!.length;
    header
      ..setUint8(i, size % 256)
      ..setUint8(i + 1, size % 256)
      ..setUint16(i + 4, 1, Endian.little)
      ..setUint16(i + 6, 32, Endian.little)
      ..setUint32(i + 8, length, Endian.little)
      ..setUint32(i + 12, offset, Endian.little);
    offset += length;
  }
  final bytes = BytesBuilder()..add(header.buffer.asUint8List());
  for (final size in _windows) {
    bytes.add(frames[size]!);
  }
  return bytes.takeBytes();
}

Paint _ink(int color) => Paint()..color = Color(color);
Paint _fade(double y1, double y2, List<int> colors) =>
    Paint()
      ..shader = Gradient.linear(
        Offset(0, y1),
        Offset(0, y2),
        colors.map(Color.new).toList(),
        List.generate(colors.length, (i) => i / (colors.length - 1)),
      );
RRect _box(double x, double y, double w, double h, double r) =>
    RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r));

void _drawConsole(Canvas c) {
  const dark = 0xff0b0d1c;
  // Bow the lower edge like the playable shell.
  final body = Path()
    ..moveTo(56, 5)
    ..lineTo(200, 5)
    ..quadraticBezierTo(229, 5, 229, 34)
    ..lineTo(229, 213)
    ..quadraticBezierTo(229, 237, 206, 241)
    ..quadraticBezierTo(128, 255, 50, 241)
    ..quadraticBezierTo(27, 237, 27, 213)
    ..lineTo(27, 34)
    ..quadraticBezierTo(27, 5, 56, 5)
    ..close();
  c.drawPath(
    body,
    _ink(dark)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8,
  );
  c.drawPath(
    body,
    _fade(5, 246, [0xffb7c0df, 0xff686e89, 0xff373949, 0xff202130]),
  );
  c.save();
  c.translate(6, 5);
  c.scale(122 / 128, .951);
  c.drawPath(
    body,
    _fade(6, 244, [0xff777b92, 0xff42465b, 0xff54586f, 0xff45465c]),
  );
  c.restore();
  c.drawRRect(_box(37, 18, 182, 163, 18), _ink(0xff8d90a6));
  c.drawRRect(_box(37, 15, 182, 164, 18), _ink(0xff0a0b15));
  c.drawRRect(
    _box(41, 19, 174, 155, 14),
    _fade(20, 174, [0xff252738, 0xff10111d]),
  );
  final screen = _box(48, 26, 160, 137, 10);
  c.drawRRect(
    screen,
    _ink(dark)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5,
  );
  c.drawRRect(screen, _fade(24, 163, [0xff202255, 0xff505dc2, 0xff8cb2ff]));
  c.save();
  c.clipRRect(screen);
  // Fine LCD highlights and a pair of the game's four-point sparkles.
  for (double y = 30; y < 163; y += 5) {
    c.drawRect(Rect.fromLTWH(47, y, 162, 1), _ink(0x18e8f3ff));
  }
  for (final (x, y, s) in [(69.0, 56.0, 10.0), (187.0, 124.0, 8.0)]) {
    c.drawPath(
      Path()
        ..moveTo(x, y - s)
        ..lineTo(x + 2, y - 2)
        ..lineTo(x + s, y)
        ..lineTo(x + 2, y + 2)
        ..lineTo(x, y + s)
        ..lineTo(x - 2, y + 2)
        ..lineTo(x - s, y)
        ..lineTo(x - 2, y - 2)
        ..close(),
      _ink(0xffffed92),
    );
  }
  c.drawOval(const Rect.fromLTWH(82, 144, 92, 12), _ink(0x5534387b));
  c.restore();

  c.save();
  c.translate(128, 93);
  _drawBall(c, false);
  c.restore();

  c.save();
  c.translate(73, 208);
  final pad = Path.combine(
    PathOperation.union,
    Path()..addRRect(_box(-24, -8, 48, 16, 3)),
    Path()..addRRect(_box(-8, -24, 16, 48, 3)),
  );
  c.drawPath(
    pad,
    _ink(dark)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6,
  );
  c.drawPath(pad, _fade(-24, 24, [0xff555a71, 0xff1a1b29, 0xff333648]));
  c.drawCircle(Offset.zero, 5, _ink(0xff151725));
  c.restore();
  for (final center in [const Offset(170, 213), const Offset(203, 198)]) {
    c.drawCircle(center, 14, _ink(dark));
    c.drawCircle(
      center,
      11,
      _fade(center.dy - 11, center.dy + 9, [
        0xff9093a9,
        0xff34364d,
        0xff131422,
      ]),
    );
    c.drawCircle(center + const Offset(-2, -6), 2, _ink(0x88ffffff));
  }
  for (final x in [105.0, 129.0]) {
    c.drawRRect(_box(x, 219, 18, 7, 3.5), _ink(dark));
    c.drawRRect(_box(x + 2, 220, 14, 2, 1), _ink(0xff747990));
  }
  for (var i = 0; i < 3; i++) {
    for (var j = 0; j < 3; j++) {
      c.drawCircle(
        Offset(190 + 7.0 * i, 220 + 5.0 * j - i * 2),
        1.45,
        _ink(0xff191926),
      );
    }
  }
}

// Adapt the red-and-white ball in lib/pixel_art.dart for a smooth app badge.
void _drawBall(Canvas c, bool small) {
  const edge = 0xff0d1125;
  c.drawCircle(Offset.zero, 56, _ink(edge));
  final ball = Path()
    ..addOval(Rect.fromCircle(center: Offset.zero, radius: 50));
  c.save();
  c.clipPath(ball);
  c.drawPaint(_fade(-50, 3, [0xffff7c67, 0xffff383e, 0xffc7113c]));
  final seam = Path()
    ..moveTo(-54, -1)
    ..quadraticBezierTo(0, 12, 54, -1);
  c.drawPath(
    Path.from(seam)
      ..lineTo(54, 52)
      ..lineTo(-54, 52)
      ..close(),
    _fade(4, 51, [0xffffffff, 0xffeef2ff, 0xffa2b4e3]),
  );
  if (!small) {
    c.drawPath(
      Path()
        ..moveTo(28, -43)
        ..quadraticBezierTo(59, 23, -11, 50)
        ..lineTo(55, 52)
        ..lineTo(55, -44)
        ..close(),
      _ink(0x2817165d),
    );
    c.drawArc(
      const Rect.fromLTWH(-39, -39, 78, 78),
      3.64,
      .69,
      false,
      _ink(0xddfff6e6)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7
        ..strokeCap = StrokeCap.round,
    );
  }
  c.drawPath(
    seam,
    _ink(edge)
      ..style = PaintingStyle.stroke
      ..strokeWidth = small ? 12 : 9,
  );
  c.restore();
  const center = Offset(0, 5);
  c.drawCircle(center, small ? 20 : 17, _ink(edge));
  c.drawCircle(center, small ? 12 : 11, _ink(0xfff8fbff));
  if (!small) {
    c.drawCircle(center, 7, _ink(0xffbac5e0));
    c.drawCircle(center, 5.5, _ink(0xffffffff));
  }
}
