import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:sqlite3/sqlite3.dart' show SqliteException;

import 'ai_usage.dart';
import 'art.dart' show Meadow;
import 'game.dart';
import 'i18n.dart';
import 'sprite.dart';
import 'storage.dart';
import 'ui.dart' show appFont, appFontFallback, digits;

typedef PartnerLook = ({
  int id,
  int form,
  bool shiny,
  bool exploring,
  bool finished,
  int? remaining,
  ({String tokens, String bonus})? ai,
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
  static Map<int, String> get sizes => {
    80: tr('작게'),
    100: tr('기본'),
    125: tr('크게'),
  };
  int scale = 100;
  final Library library;
  final Future<Uint8List> Function(PartnerLook) render;
  bool visible = true, pinned = false;
  (int, int)? position;
  bool? _reduced;
  AppLanguage? _menuLanguage;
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
        'menu': {
          'open': tr('게임 열기'),
          'pin': pinned ? tr('고정 해제') : tr('위치 고정'),
          'visibility': visible ? tr('파트너 숨기기') : tr('파트너 표시'),
          'reset': tr('위치 초기화'),
          'quit': tr('앱 종료'),
        },
        'reduced': _reduced ?? false,
        'walking': _walking,
        'reset': reset,
      }),
    );
  }

  void sync(Game game, {required bool reduced, AiUsage? usage}) {
    if (_reduced != reduced || _menuLanguage != language) {
      final initial = _reduced == null;
      // The bitmap can contain text even if the partner and timer are unchanged.
      if (_menuLanguage != language) _look = null;
      _menuLanguage = language;
      _reduced = reduced;
      _walking = game.exploring;
      _configure(initial: initial);
    }
    syncPartner(game, usage: usage);
  }

  void syncPartner(Game game, {AiUsage? usage}) {
    if (_walking != game.exploring) {
      _walking = game.exploring;
      _configure();
    }
    final partner = game.party.firstOrNull;
    final showTime = hovering && game.exploring;
    final PartnerLook? next = partner == null
        ? null
        : (
            id: partner.id,
            form: library.variant(partner.id),
            shiny: partner.shiny,
            exploring: game.exploring,
            finished: game.hasResult,
            remaining: showTime ? game.focus : null,
            ai: showTime && game.aiTools != 0 ? _aiLabel(game, usage) : null,
            custom: library
                .image(partner.id, Pose.select(shiny: partner.shiny))
                ?.$2,
          );
    if (_look == next) return;
    _look = next;
    unawaited(_sendFrame(next, ++_revision));
  }

  ({String tokens, String bonus}) _aiLabel(Game game, AiUsage? usage) {
    if (usage == null) return (tokens: tr('집계 중…'), bonus: 'AI EXP');
    if (usage.unavailable == game.aiTools && usage.total == 0) {
      return (tokens: tr('기록 확인 불가'), bonus: 'AI EXP —');
    }
    final rate = usage.previewLabel(game.focusMinutes);
    return (
      tokens: tr('{0} 토큰', [digits(usage.total)]),
      bonus: 'AI ${usage.unavailable == 0 ? "EXP" : tr('일부')} $rate',
    );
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
  final ai = look.ai;
  final card = RRect.fromRectAndRadius(
    const Rect.fromLTWH(3, 1, 106, 118),
    const Radius.circular(12),
  );
  if (ai != null) {
    // Keep the original hit area opaque when the portrait makes room for
    // the two extra lines. Both native hosts hit-test the alpha channel.
    canvas.save();
    canvas.clipRRect(card);
    canvas.drawColor(const Color(0xff1b1c30), BlendMode.srcOver);
    canvas.save();
    canvas.translate(3, 1);
    const Meadow().paint(canvas, const Size(106, 66));
    canvas.restore();
    canvas.restore();
  }
  final bounds = ai == null
      ? Rect.fromLTWH(12, look.finished ? 30 : 3, 88, 88)
      : const Rect.fromLTWH(27, 4, 58, 58);
  final fitted = applyBoxFit(BoxFit.contain, size, bounds.size);
  canvas.drawImageRect(
    image,
    Offset.zero & size,
    Alignment.bottomCenter.inscribe(fitted.destination, bounds),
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
    final y = ai == null ? 106.0 : 77.0;
    final pill = ai == null
        ? RRect.fromRectAndRadius(
            const Rect.fromLTWH(14, 94, 84, 24),
            const Radius.circular(12),
          )
        : card;
    if (ai == null) {
      canvas.drawRRect(pill, Paint()..color = const Color(0xf51b1c30));
    }
    canvas.drawRRect(
      pill,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = const Color(0xff777daa),
    );
    canvas.drawCircle(
      Offset(26, y),
      3,
      Paint()..color = const Color(0xff87efb3),
    );
    void paintText(String text, Offset center, Color color, double width) {
      final label = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            color: color,
            fontSize: 12,
            fontWeight: FontWeight.w700,
            fontFamily: appFont,
            fontFamilyFallback: appFontFallback,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      canvas.save();
      canvas.translate(center.dx, center.dy);
      if (label.width > width) canvas.scale(width / label.width);
      label.paint(canvas, Offset(-label.width / 2, -label.height / 2));
      canvas.restore();
      label.dispose();
    }

    paintText(
      look.remaining == null ? tr('탐험 중…') : clockText(look.remaining!),
      Offset(61, y),
      const Color(0xfff1f2ff),
      60,
    );
    if (ai != null) {
      paintText(ai.tokens, const Offset(56, 93), const Color(0xffc8d1ff), 96);
      paintText(ai.bonus, const Offset(56, 108), const Color(0xffffdf48), 96);
    }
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
