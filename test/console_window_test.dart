import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pocket_time/console_window.dart';
import 'package:pocket_time/game.dart';
import 'package:pocket_time/main.dart';
import 'package:pocket_time/storage.dart';
import 'package:sqlite3/sqlite3.dart' show sqlite3;

void main() {
  testWidgets('Curved shell retains fractional coverage at desktop sizes', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final (w, h) in [(321, 500), (430, 670), (538, 838), (645, 1005)]) {
      tester.view.physicalSize = Size(w.toDouble(), h.toDouble());
      final key = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          home: RepaintBoundary(
            key: key,
            child: const ConsoleWindow(child: ColoredBox(color: Colors.white)),
          ),
        ),
      );
      final boundary =
          key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await boundary.toImage();
        final rgba = (await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!;
        image.dispose();
        int alpha(int x, int y) => rgba.getUint8(4 * (y * w + x) + 3);
        expect(alpha(0, 0), 0);
        expect(alpha(w - 1, h - 1), 0);
        expect(alpha(w ~/ 2, h ~/ 2), 255);
        // At least half the columns under the speaker should have a blended
        // edge. A hard clip would produce only fully opaque or clear pixels.
        int blended = 0;
        for (int x = w ~/ 2; x < w; x++) {
          for (int y = h - 1; y >= h * .92; y--) {
            final a = alpha(x, y);
            if (a != 0) {
              if (a < 255) blended++;
              break;
            }
          }
        }
        expect(blended, greaterThan(w ~/ 4), reason: '$w x $h');
      });
    }
  });

  testWidgets(
    'Only the shell is interactive and buttons do not drag the window',
    (tester) async {
      tester.view.physicalSize = const Size(430, 670);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final library = Library(sqlite3.openInMemory());
      addTearDown(library.db.dispose);
      final calls = <String>[];
      final resizePoints = <Object?>[];
      const channel = MethodChannel('pocket_time/window');
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        if (call.method == 'beginResize' || call.method == 'resize') {
          resizePoints.add(call.arguments);
        }
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await tester.pumpWidget(
        PocketTime(library, Game(nowSeconds())..start(0, 0)),
      );
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byType(ConsoleWindow)), const Size(430, 670));
      await tester.tapAt(const Offset(2, 2));
      await tester.tapAt(const Offset(4, 666));
      await tester.tap(find.byTooltip('설정 열기'));
      await tester.pumpAndSettle();
      expect(find.text('본체 색상'), findsOneWidget);
      await tester.tap(find.byTooltip('홈'));
      await tester.pumpAndSettle();
      expect(calls, isEmpty);
      await tester.tapAt(const Offset(210, 12));
      await tester.tap(find.text('포켓타임'));
      await tester.dragFrom(const Offset(382, 622), const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(
        calls,
        containsAllInOrder(['drag', 'drag', 'beginResize', 'resize']),
      );
      expect(resizePoints.first, [382, 622]);
      expect(resizePoints.last, [392, 632]);
      await tester.tap(find.byTooltip('최소화'));
      await tester.tap(find.byTooltip('창 닫기'));
      expect(calls.sublist(calls.length - 2), ['minimize', 'close']);
      expect(library.saved, isNotNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
