import 'dart:async';
import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_time/i18n.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  // The original gameplay fixtures assert Korean copy. Never depend on the
  // host computer's language, and let locale tests override it per case.
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    language = AppLanguage.ko;
    binding.platformDispatcher.localesTestValue = const [Locale('ko', 'KR')];
  });
  await testMain();
}
