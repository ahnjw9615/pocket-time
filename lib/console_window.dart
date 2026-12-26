import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'i18n.dart';
import 'ui.dart';

const _channel = MethodChannel('pocket_time/window');
const explorationSize = Size(328, 392);

void compactWindow(bool compact) {
  final size = compact ? explorationSize : Size.zero;
  _channel.invokeMethod<void>(
    'compact',
    Int32List.fromList([size.width.toInt(), size.height.toInt()]),
  );
}

/// The artwork's screen and buttons use the original 460 x 690 coordinates.
/// Crop the surrounding paper without moving their hit targets.
class ConsoleWindow extends StatelessWidget {
  const ConsoleWindow({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.transparent,
    body: SizedBox.expand(
      child: FittedBox(
        fit: BoxFit.fill,
        child: SizedBox(
          width: 430,
          height: 670,
          child: ClipPath(
            clipper: const ShellOutline(),
            clipBehavior: Clip.antiAliasWithSaveLayer,
            child: Stack(
              children: [
                Positioned(
                  left: -14,
                  top: -8,
                  width: 460,
                  height: 690,
                  child: child,
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class ShellOutline extends CustomClipper<Path> {
  const ShellOutline();

  @override
  Path getClip(Size size) => Path()
    ..moveTo(22, 0)
    ..lineTo(408, 0)
    ..cubicTo(423, 0, 430, 7, 430, 22)
    ..lineTo(430, 625)
    ..cubicTo(430, 644, 421, 652, 402, 655)
    ..cubicTo(298, 675, 132, 675, 28, 655)
    ..cubicTo(9, 652, 0, 644, 0, 625)
    ..lineTo(0, 22)
    ..cubicTo(0, 7, 7, 0, 22, 0)
    ..close();

  @override
  bool shouldReclip(ShellOutline oldClipper) => false;
}

class WindowDragArea extends StatelessWidget {
  const WindowDragArea({super.key, required this.child, this.resize = false});
  final Widget child;
  final bool resize;

  void _resize(BuildContext context, String method, PointerEvent event) {
    final point = event.position * View.of(context).devicePixelRatio;
    _channel.invokeMethod<void>(
      method,
      Int32List.fromList([point.dx.round(), point.dy.round()]),
    );
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: resize
        ? SystemMouseCursors.resizeUpLeftDownRight
        : SystemMouseCursors.grab,
    child: Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (event) {
        if (event.buttons != 1) return;
        if (resize) {
          _resize(context, 'beginResize', event);
        } else {
          _channel.invokeMethod<void>('drag');
        }
      },
      onPointerMove: resize
          ? (event) {
              if (event.buttons == 1) _resize(context, 'resize', event);
            }
          : null,
      child: child,
    ),
  );
}

void closeGame(VoidCallback save) {
  save();
  hideGame();
}

void hideGame() {
  _channel.invokeMethod<void>('close');
}

class WindowActions extends StatelessWidget {
  const WindowActions({super.key, required this.beforeClose});
  final VoidCallback beforeClose;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final (method, tip, icon) in [
        ('minimize', tr('최소화'), Icons.remove_rounded),
        ('close', tr('창 닫기'), Icons.close_rounded),
      ])
        click(
          SizedBox(
            width: 28,
            height: 32,
            child: Icon(icon, size: 17, color: muted),
          ),
          () {
            if (method == 'close') {
              closeGame(beforeClose);
            } else {
              _channel.invokeMethod<void>(method);
            }
          },
          tip: tip,
        ),
    ],
  );
}
