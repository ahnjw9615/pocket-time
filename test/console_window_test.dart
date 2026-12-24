import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pocket_time/console_window.dart';
import 'package:pocket_time/game.dart';
import 'package:pocket_time/main.dart';
import 'package:pocket_time/storage.dart';
import 'package:sqlite3/sqlite3.dart' show sqlite3;

void main() {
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
      const channel = MethodChannel('pocket_time/window');
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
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
      await tester.tap(find.byTooltip('최소화'));
      await tester.tap(find.byTooltip('창 닫기'));
      expect(calls.sublist(calls.length - 2), ['minimize', 'close']);
      expect(library.saved, isNotNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
