import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jump/design_system/watch_theme_sync.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('test/watch_theme');
  final calls = <MethodCall>[];

  setUp(() {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('화면 모드를 워치에 보내고 같은 값은 다시 보내지 않아요', () async {
    final sync = WatchThemeSync(channel: channel, supported: true);
    await sync.send(Brightness.light);
    await sync.send(Brightness.light);
    await sync.send(Brightness.dark);
    expect(calls.map((c) => '${c.method}:${c.arguments}'), [
      'theme:light',
      'theme:dark',
    ]);
  });

  test('iOS가 아니면 보내지 않아요', () async {
    final sync = WatchThemeSync(channel: channel, supported: false);
    await sync.send(Brightness.light);
    expect(calls, isEmpty);
  });
}
