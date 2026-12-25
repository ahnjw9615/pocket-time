import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:sqlite3/sqlite3.dart' show SqliteException;

import 'game.dart';
import 'sprite.dart';
import 'storage.dart';

typedef PartnerLook = ({
  int id,
  int form,
  bool shiny,
  bool exploring,
  bool finished,
  int? remaining,
  Uint8List? custom,
});

/// The host only owns a bitmap and a window. It never opens the save or
/// advances a clock. A single frame is 112 x 120 logical pixels at 2x.
class DesktopPartner {
  DesktopPartner(this.library, {this.render = renderPartner}) {
    final saved = library.desktopSettings;
    if (saved == null) return;
    try {
      final options = jsonDecode(saved);
      if (options is! Map) return;
      visible = options['visible'] != false;
      pinned = options['pinned'] == true;
      final size = options['scale'];
      if (size is int && sizes.containsKey(size)) scale = size;
      if (options case {'x': int x, 'y': int y}) {
        position = (x, y);
      }
    } on FormatException {
      // A damaged preference must not block access to the game.
    }
  }

  static const channel = MethodChannel('pocket_time/desktop');
  static const sizes = {80: '작게', 100: '기본', 125: '크게'};
  int scale = 100;
  final Library library;
  final Future<Uint8List> Function(PartnerLook) render;
  bool visible = true, pinned = false;
  (int, int)? position;
  bool? _reduced;
  bool _walking = false, hovering = false;
  PartnerLook? _look;
  int _revision = 0;
  bool _disposed = false;

  void listen({
    required ValueChanged<bool> window,
    required ValueChanged<String> action,
    required VoidCallback onSaveError,
    required VoidCallback onHover,
  }) {
    channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'window':
          window(call.arguments as bool);
        case 'action':
          action(call.arguments as String);
        case 'hover':
          hovering = call.arguments as bool;
          onHover();
        case 'position':
          final point = call.arguments as List;
          position = (point[0] as int, point[1] as int);
          try {
            _save();
          } on SqliteException {
            onSaveError();
          }
      }
    });
  }

  Map<String, Object> _options({bool includePosition = true}) => {
    'visible': visible,
    'pinned': pinned,
    'scale': scale,
    if (includePosition && position != null) ...{
      'x': position!.$1,
      'y': position!.$2,
    },
  };

  void _save() => library.desktopSettings = jsonEncode(_options());

  void change(String action, {int? size}) {
    switch (action) {
      case 'visibility':
        visible = !visible;
      case 'pin':
        pinned = !pinned;
      case 'reset':
        position = null;
      case 'size':
        if (size == null || !sizes.containsKey(size)) return;
        scale = size;
      default:
        return;
    }
    _configure(reset: action == 'reset');
    _save();
  }

  void _configure({bool initial = false, bool reset = false}) {
    unawaited(
      channel.invokeMethod<void>('configure', {
        ..._options(includePosition: initial),
        'reduced': _reduced ?? false,
        'walking': _walking,
        'reset': reset,
      }),
    );
  }

  void sync(Game game, {required bool reduced}) {
    if (_reduced != reduced) {
      final initial = _reduced == null;
      _reduced = reduced;
      _walking = game.exploring;
      _configure(initial: initial);
    }
    syncPartner(game);
  }

  void syncPartner(Game game) {
    if (_walking != game.exploring) {
      _walking = game.exploring;
      _configure();
    }
    final partner = game.party.firstOrNull;
    final PartnerLook? next = partner == null
        ? null
        : (
            id: partner.id,
            form: library.variant(partner.id),
            shiny: partner.shiny,
            exploring: game.exploring,
            finished: game.hasResult,
            remaining: hovering && game.exploring ? game.focus : null,
            custom: library
                .image(partner.id, Pose.select(shiny: partner.shiny))
                ?.$2,
          );
    if (_look == next) return;
    _look = next;
    unawaited(_sendFrame(next, ++_revision));
  }

  Future<void> _sendFrame(PartnerLook? look, int revision) async {
    Uint8List? frame;
    if (look != null) {
      try {
        frame = await render(look);
      } catch (error) {
        debugPrint('Partner image failed: $error');
      }
    }
    // A slow PNG decode can finish after a partner switch or game reset.
    if (_disposed || revision != _revision) return;
    await channel.invokeMethod<void>('image', frame);
  }

  void dispose() {
    _disposed = true;
    channel.setMethodCallHandler(null);
  }
}

Future<Uint8List> renderPartner(PartnerLook look) async {
  ui.Image? custom;
  if (look.custom != null) {
    try {
      final codec = await ui.instantiateImageCodec(look.custom!);
      try {
        custom = (await codec.getNextFrame()).image;
      } finally {
        codec.dispose();
      }
    } catch (_) {
      // Fall back to the same bundled art as the in-game portrait.
    }
  }
  final sprite = custom == null
      ? await Sprite.load(assetPath(look.id, look.form))
      : null;
  final image = custom ?? (look.shiny ? sprite!.shinyImage : sprite!.image);
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..scale(2);
  final size = Size(image.width.toDouble(), image.height.toDouble());
  final fitted = applyBoxFit(BoxFit.contain, size, const Size.square(88));
  canvas.drawImageRect(
    image,
    Offset.zero & size,
    Alignment.bottomCenter.inscribe(
      fitted.destination,
      Rect.fromLTWH(12, look.finished ? 30 : 3, 88, 88),
    ),
    Paint()..filterQuality = FilterQuality.none,
  );
  if (look.shiny) {
    final star = Path()
      ..moveTo(94, 5)
      ..lineTo(97, 12)
      ..lineTo(104, 15)
      ..lineTo(97, 18)
      ..lineTo(94, 25)
      ..lineTo(91, 18)
      ..lineTo(84, 15)
      ..lineTo(91, 12)
      ..close();
    canvas.drawPath(
      star,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0xff382843),
    );
    canvas.drawPath(star, Paint()..color = const Color(0xffffdf58));
  }
  if (look.finished) {
    const center = Offset(56, 14);
    canvas.drawCircle(center, 14, Paint()..color = const Color(0xff29243e));
    canvas.drawCircle(center, 12, Paint()..color = const Color(0xffffdf48));
    final ink = Paint()..color = const Color(0xff29243e);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(54, 6, 4, 10),
        const Radius.circular(2),
      ),
      ink,
    );
    canvas.drawCircle(const Offset(56, 20), 2.2, ink);
  } else if (look.exploring) {
    final pill = RRect.fromRectAndRadius(
      const Rect.fromLTWH(14, 94, 84, 24),
      const Radius.circular(12),
    );
    canvas.drawRRect(pill, Paint()..color = const Color(0xf51b1c30));
    canvas.drawRRect(
      pill,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = const Color(0xff777daa),
    );
    canvas.drawCircle(
      const Offset(26, 106),
      3,
      Paint()..color = const Color(0xff87efb3),
    );
    final label = TextPainter(
      text: TextSpan(
        text: look.remaining == null ? '탐험 중…' : clockText(look.remaining!),
        style: TextStyle(
          color: const Color(0xfff1f2ff),
          fontSize: 12,
          fontWeight: FontWeight.w700,
          fontFamily: Platform.isMacOS
              ? 'Apple SD Gothic Neo'
              : 'Malgun Gothic',
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    label.paint(canvas, Offset(61 - label.width / 2, 106 - label.height / 2));
    label.dispose();
  }
  final picture = recorder.endRecording();
  try {
    final tile = await picture.toImage(224, 240);
    try {
      final data = await tile.toByteData(format: ui.ImageByteFormat.rawRgba);
      return Uint8List.sublistView(data!);
    } finally {
      tile.dispose();
    }
  } finally {
    picture.dispose();
    custom?.dispose();
  }
}
