import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:sqlite3/sqlite3.dart' show SqliteException;

import 'ai_usage.dart';
import 'game.dart';
import 'i18n.dart';
import 'sprite.dart';
import 'storage.dart';
import 'ui.dart' show appFont, appFontFallback, digits;
import 'updates.dart';

typedef PartnerLook = ({
  int id,
  int form,
  bool shiny,
  bool exploring,
  bool finished,
  Uint8List? custom,
});

/// The inset is the extra space above the sprite in logical pixels.
typedef PartnerFrame = ({Uint8List pixels, int headInset});

typedef PartnerBubble = ({
  int remaining,
  ({String tokens, String bonus})? ai,
  bool below,
});

int _bubbleHeight(bool withAi) => withAi ? 72 : 38;

// Logical pixels. Keep the 2x backing dimensions in sync with both hosts.
const _spriteArea = Size(160, 120);
const _frameWidth = 168, _frameHeight = 152;
const _centerX = _frameWidth / 2;

/// The host displays two independent 2x bitmaps. Hovering never changes the
/// partner's frame, including its alpha hit test and drag target.
class DesktopPartner {
  DesktopPartner(
    this.library, {
    this.updates,
    this.render = renderPartner,
    this.renderBubble = renderPartnerBubble,
  }) {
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
  final Updates? updates;
  String? _updateVersion;
  final Future<PartnerFrame> Function(PartnerLook) render;
  final Future<Uint8List> Function(PartnerBubble) renderBubble;
  bool visible = true, pinned = false;
  (int, int)? position;
  bool? _reduced;
  AppLanguage? _menuLanguage;
  bool _walking = false;
  Timer? _hoverDelay;
  int? _spaceAbove;
  int _headInset = 0;
  bool get hovering => _spaceAbove != null;
  PartnerBubble? _bubble;
  int _bubbleRevision = 0;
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
        case 'updateProgress':
          updates?.reportProgress(call.arguments as int);
        case 'hover':
          // Hosts report the available space in logical pixels on entry
          // and null on exit, mouse down or a change to the window layout.
          final space = call.arguments as int?;
          if (space == null) {
            _endHover();
          } else if (visible && _walking && !hovering && _hoverDelay == null) {
            _hoverDelay = Timer(const Duration(milliseconds: 500), () {
              _hoverDelay = null;
              _spaceAbove = space;
              onHover();
            });
          }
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

  void _endHover() {
    _hoverDelay?.cancel();
    _hoverDelay = null;
    _spaceAbove = null;
    if (_bubble == null) return;
    _bubble = null;
    _bubbleRevision++;
    unawaited(channel.invokeMethod<void>('bubble'));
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
    _endHover();
    unawaited(
      channel.invokeMethod<void>('configure', {
        ..._options(includePosition: initial),
        'menu': {
          'open': tr('게임 열기'),
          'pin': pinned ? tr('고정 해제') : tr('위치 고정'),
          'visibility': visible ? tr('파트너 숨기기') : tr('파트너 표시'),
          'reset': tr('위치 초기화'),
          if (_updateVersion != null)
            'update': tr('업데이트 · v{0}', [_updateVersion!]),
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
      _updateVersion = updates?.release?.version;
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
    if (_walking != game.exploring ||
        _updateVersion != updates?.release?.version) {
      _updateVersion = updates?.release?.version;
      _walking = game.exploring;
      _configure();
    }
    final partner = game.party.firstOrNull;
    if (partner == null || _look?.id != partner.id) _endHover();
    if (hovering) {
      final ai = game.aiTools != 0 ? _aiLabel(game, usage) : null;
      final bubble = (
        remaining: game.focus,
        ai: ai,
        below: _spaceAbove! + _headInset < _bubbleHeight(ai != null),
      );
      if (_bubble != bubble) {
        _bubble = bubble;
        unawaited(_sendBubble(bubble, ++_bubbleRevision));
      }
    }
    final PartnerLook? next = partner == null
        ? null
        : (
            id: partner.id,
            form: library.variant(partner.id),
            shiny: partner.shiny,
            exploring: game.exploring,
            finished: game.hasResult,
            custom: library
                .image(partner.id, Pose.select(shiny: partner.shiny))
                ?.$2,
          );
    if (_look == next) return;
    _look = next;
    unawaited(_sendFrame(next, ++_revision));
  }

  Future<void> _sendBubble(PartnerBubble bubble, int revision) async {
    final Uint8List frame;
    try {
      frame = await renderBubble(bubble);
    } catch (error) {
      debugPrint('Partner bubble failed: $error');
      return;
    }
    if (_disposed || revision != _bubbleRevision) return;
    await channel.invokeMethod<void>('bubble', {
      'below': bubble.below,
      'headInset': _headInset,
      'rgba': frame,
    });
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
    PartnerFrame? frame;
    if (look != null) {
      try {
        frame = await render(look);
      } catch (error) {
        debugPrint('Partner image failed: $error');
      }
    }
    // A slow PNG decode can finish after a partner switch or game reset.
    if (_disposed || revision != _revision) return;
    _headInset = frame?.headInset ?? 0;
    await channel.invokeMethod<void>('image', frame?.pixels);
  }

  void dispose() {
    _disposed = true;
    _endHover();
    channel.setMethodCallHandler(null);
  }
}

Future<PartnerFrame> renderPartner(PartnerLook look) async {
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
  // The largest bundled forms are 40 px wide or 30 px tall. Only oversized
  // imports need to be fitted. Keep the original aspect ratio in that case.
  final target = applyBoxFit(
    BoxFit.scaleDown,
    size * 4,
    _spriteArea,
  ).destination;
  final bounds =
      Offset(_centerX - _spriteArea.width / 2, look.finished ? 30 : 3) &
      _spriteArea;
  final destination = Alignment.bottomCenter.inscribe(target, bounds);
  final headInset = (_spriteArea.height - target.height).floor();
  canvas.drawImageRect(
    image,
    Offset.zero & size,
    destination,
    Paint()..filterQuality = FilterQuality.none,
  );
  if (look.finished) {
    canvas.translate(_centerX, headInset.toDouble());
    const center = Offset(0, 14);
    canvas.drawCircle(center, 14, Paint()..color = const Color(0xff29243e));
    canvas.drawCircle(center, 12, Paint()..color = const Color(0xffffdf48));
    final ink = Paint()..color = const Color(0xff29243e);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-2, 6, 4, 10),
        const Radius.circular(2),
      ),
      ink,
    );
    canvas.drawCircle(const Offset(0, 20), 2.2, ink);
  } else if (look.exploring) {
    canvas.translate(_centerX, _frameHeight - 14.0);
    final pill = RRect.fromRectAndRadius(
      const Rect.fromLTWH(-42, -12, 84, 24),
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
      const Offset(-30, 0),
      3,
      Paint()..color = const Color(0xff87efb3),
    );
    _paintText(
      canvas,
      tr('탐험 중…'),
      const Offset(5, 0),
      const Color(0xfff1f2ff),
      60,
    );
  }
  try {
    return (
      pixels: await _pixels(recorder, _frameHeight),
      headInset: headInset,
    );
  } finally {
    custom?.dispose();
  }
}

Future<Uint8List> renderPartnerBubble(PartnerBubble bubble) {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)
    ..scale(2)
    ..translate(_centerX - 56, 0);
  final ai = bubble.ai;
  final height = _bubbleHeight(ai != null);
  final bottom = height - 9.0;
  final left = ai == null ? 15.0 : 2.0;
  final right = 112 - left;
  const radius = 11.0;
  final path = Path()
    ..moveTo(left + radius, 2)
    ..lineTo(right - radius, 2)
    ..quadraticBezierTo(right, 2, right, 2 + radius)
    ..lineTo(right, bottom - radius)
    ..quadraticBezierTo(right, bottom, right - radius, bottom)
    ..lineTo(63, bottom)
    ..lineTo(56, bottom + 7)
    ..lineTo(49, bottom)
    ..lineTo(left + radius, bottom)
    ..quadraticBezierTo(left, bottom, left, bottom - radius)
    ..lineTo(left, 2 + radius)
    ..quadraticBezierTo(left, 2, left + radius, 2)
    ..close();
  canvas.save();
  if (bubble.below) {
    canvas.translate(0, height.toDouble());
    canvas.scale(1, -1);
  }
  canvas.drawPath(path, Paint()..color = const Color(0xff1b1c30));
  canvas.drawPath(
    path,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 1.5
      ..color = const Color(0xffa6add7),
  );
  canvas.restore();
  if (bubble.below) canvas.translate(0, 7);
  _paintText(
    canvas,
    clockText(bubble.remaining),
    const Offset(56, 15.5),
    const Color(0xffffffff),
    72,
    fontSize: 15,
  );
  if (ai != null) {
    _paintText(
      canvas,
      ai.tokens,
      const Offset(56, 33.5),
      const Color(0xffc8d1ff),
      96,
    );
    _paintText(
      canvas,
      ai.bonus,
      const Offset(56, 50),
      const Color(0xffffdf48),
      96,
    );
  }
  return _pixels(recorder, height);
}

void _paintText(
  Canvas canvas,
  String text,
  Offset center,
  Color color,
  double width, {
  double fontSize = 12,
}) {
  final label = TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        color: color,
        fontSize: fontSize,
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

Future<Uint8List> _pixels(ui.PictureRecorder recorder, int height) async {
  final picture = recorder.endRecording();
  try {
    final tile = await picture.toImage(_frameWidth * 2, height * 2);
    try {
      final data = await tile.toByteData(format: ui.ImageByteFormat.rawRgba);
      return Uint8List.sublistView(data!);
    } finally {
      tile.dispose();
    }
  } finally {
    picture.dispose();
  }
}
