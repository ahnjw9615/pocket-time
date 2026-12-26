import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' show sha256;
import 'package:cryptography/cryptography.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_time/desktop.dart';
import 'package:pocket_time/game.dart';
import 'package:pocket_time/i18n.dart';
import 'package:pocket_time/main.dart';
import 'package:pocket_time/storage.dart';
import 'package:pocket_time/updates.dart';
import 'package:sqlite3/sqlite3.dart' show sqlite3;

class _NoResponse implements HttpClient {
  bool closed = false;
  @override
  Future<HttpClientRequest> getUrl(Uri url) =>
      Completer<HttpClientRequest>().future;
  @override
  void close({bool force = false}) => closed = force;
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

Future<({List<int> envelope, String key})> signedFixture(List<int> file) async {
  final ed = Ed25519();
  final key = await ed.newKeyPair();
  final data = utf8.encode(
    jsonEncode({
      'version': '99.1.0',
      'build': '9900',
      'size': file.length,
      'sha256': sha256.convert(file).toString(),
      'macSize': 128,
    }),
  );
  final signature = await ed.sign(data, keyPair: key);
  return (
    key: base64Encode((await key.extractPublicKey()).bytes),
    envelope: utf8.encode(
      jsonEncode({
        'data': base64Encode(data),
        'signature': base64Encode(signature.bytes),
      }),
    ),
  );
}

void main() {
  late UpdateRelease release;
  setUpAll(() async {
    final fixture = await signedFixture([1, 2]);
    release = await UpdateRelease.verify(
      '99.1.0',
      fixture.envelope,
      publicKey: fixture.key,
    );
  });

  for (final lang in AppLanguage.values) {
    testWidgets('Offline play and update controls in ${lang.name}', (
      tester,
    ) async {
      final lib = Library(sqlite3.openInMemory())..languageCode = lang.name;
      final game = Game(nowSeconds())..start(1, 2);
      final messenger = tester.binding.defaultBinaryMessenger;
      const channel = DesktopPartner.channel;
      const window = MethodChannel('pocket_time/window');
      final menus = <Map>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'configure') {
          menus.add(call.arguments['menu'] as Map);
        }
        return null;
      });
      messenger.setMockMethodCallHandler(window, (_) async => null);
      addTearDown(() {
        messenger.setMockMethodCallHandler(channel, null);
        messenger.setMockMethodCallHandler(window, null);
        lib.db.dispose();
      });
      var calls = 0;
      var now = DateTime.utc(2026);
      final updates = Updates(() async {
        if (++calls == 1) throw const SocketException('offline');
        return release;
      }, now: () => now);
      final desktop = DesktopPartner(
        lib,
        updates: updates,
        render: (_) async => (pixels: Uint8List(4), headInset: 0),
      );
      await tester.pumpWidget(PocketTime(lib, game, desktop: desktop));
      await tester.pumpAndSettle();
      expect(updates.status, UpdateStatus.offline);
      expect(find.text(tr('확인 실패 · 연결 후 다시 시도해 주세요')), findsNothing);
      await tester.tap(find.byTooltip(tr('설정 열기')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(tr('업데이트')));
      await tester.pumpAndSettle();
      expect(find.text(tr('확인 실패 · 연결 후 다시 시도해 주세요')), findsOneWidget);
      await tester.tap(find.text(tr('지금 확인')));
      await tester.pumpAndSettle();
      expect(calls, 2);
      expect(menus.last['update'], tr('업데이트 · v{0}', [release.version]));
      expect(find.text(tr('업데이트 후 재실행')), findsOneWidget);
      await tester.tap(find.byTooltip(tr('홈')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(tr('탐험 시작')));
      await tester.pumpAndSettle();
      Future<void> native(String name, Object value) async {
        await messenger.handlePlatformMessage(
          channel.name,
          channel.codec.encodeMethodCall(MethodCall(name, value)),
          null,
        );
      }

      await native('window', false);
      now = now.add(Updates.interval);
      await tester.pump(const Duration(seconds: 1));
      expect(calls, 3);
      await native('action', 'update');
      await tester.pumpAndSettle();
      expect(game.exploring, isTrue);
      expect(Game.read(lib.saved!).exploring, isTrue);
      expect(find.text(tr('업데이트 후 재실행')), findsNothing);
    });
  }

  test('Release constants and Sparkle key match packaging', () {
    expect(
      File('pubspec.yaml').readAsStringSync(),
      contains('version: $appVersion+$appBuild'),
    );
    expect(
      File('macos/Runner/Info.plist').readAsStringSync(),
      contains('<string>$updateKey</string>'),
    );
    expect(base64Decode(updateKey), hasLength(32));
  });

  test('Only newer numeric stable tags are eligible', () {
    expect(newerVersion('0.10.2', '0.9.9'), isTrue);
    expect(newerVersion('1.0.0', '0.99.9'), isTrue);
    expect(newerVersion(appVersion), isFalse);
    expect(newerVersion('0.0.1'), isFalse);
    for (final v in [
      '1.0.1.2',
      '0.5.0-rc.1',
      '01.2.3',
      '../1.2.3',
      '1.2.3?x',
    ]) {
      expect(() => newerVersion(v), throwsFormatException);
    }
  });

  test('Offline at launch, six-hour retry, wake and manual check', () async {
    var now = DateTime.utc(2026);
    var checks = 0;
    final updates = Updates(() async {
      if (++checks == 1) throw const SocketException('offline');
      return null;
    }, now: () => now);
    addTearDown(updates.dispose);
    await updates.check();
    expect(updates.status, UpdateStatus.offline);
    now = now.add(const Duration(hours: 5, minutes: 59, seconds: 59));
    await updates.check();
    expect(checks, 1);
    now = now.add(const Duration(seconds: 1));
    await updates.check();
    expect(updates.status, UpdateStatus.current);
    expect(checks, 2);
    now = now.add(const Duration(days: 3));
    await updates.check();
    await updates.check();
    expect(checks, 3);
    await updates.check(manual: true);
    expect(checks, 4);
  });

  testWidgets(
    'A stuck request times out without blocking the UI or queuing requests',
    (tester) async {
      final client = _NoResponse();
      var attempts = 0;
      final updates = Updates(
        GitHubUpdates(
          clientFactory: () {
            attempts++;
            return client;
          },
        ).latest,
      );
      addTearDown(updates.dispose);
      final pending = updates.check();
      await updates.check(manual: true);
      expect(updates.status, UpdateStatus.checking);
      await tester.pump(const Duration(seconds: 10));
      await pending;
      expect(updates.status, UpdateStatus.offline);
      expect(client.closed, isTrue);
      expect(attempts, 1);
    },
  );

  test('A mismatched tag, signer, altered installer or truncation fails verification', () async {
    final contents = [1, 2, 3, 4];
    final signed = await signedFixture(contents);
    Future<UpdateRelease> verify(String tag) =>
        UpdateRelease.verify(tag, signed.envelope, publicKey: signed.key);
    await expectLater(verify('99.2.0'), throwsFormatException);
    await expectLater(
      UpdateRelease.verify('99.1.0', signed.envelope),
      throwsFormatException,
    );
    final target = await verify('99.1.0');
    final dir = await Directory.systemTemp.createTemp('pt-updates-test-');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/${target.installer}');
    await file.writeAsBytes(contents);
    await target.verifyInstaller(file);
    await file.writeAsBytes([4, 3, 2, 1]);
    await expectLater(target.verifyInstaller(file), throwsFormatException);
    await file.writeAsBytes([1]);
    await expectLater(target.verifyInstaller(file), throwsFormatException);
  });

  test('Checking never installs, backup failure aborts, and a failed download can be retried', () async {
    final signed = await signedFixture([1]);
    final target = await UpdateRelease.verify(
      '99.1.0',
      signed.envelope,
      publicKey: signed.key,
    );
    final updates = Updates(() async => target);
    addTearDown(updates.dispose);
    final events = <String>[];
    await updates.check();
    expect(updates.status, UpdateStatus.available);
    await updates.install(
      backup: () async => throw FileSystemException(),
      launch: (_, _) async => events.add('unexpected'),
    );
    expect(events, isEmpty);
    expect(updates.status, UpdateStatus.backupFailed);
    await updates.install(
      backup: () async => events.add('backup'),
      launch: (release, progress) async {
        events.add('download');
        progress(40);
        expect(updates.progress, 40);
        await updates.install(
          backup: () async => events.add('duplicate'),
          launch: (_, _) async {},
        );
        throw const SocketException('interrupted');
      },
    );
    expect(events, ['backup', 'download']);
    expect(updates.installing, isFalse);
    expect(updates.status, UpdateStatus.failed);
    await updates.install(
      backup: () async => events.add('backup'),
      launch: (_, _) async => throw const FormatException('invalid file'),
    );
    expect(updates.status, UpdateStatus.invalid);
    expect(updates.release, isNull);
  });
}
