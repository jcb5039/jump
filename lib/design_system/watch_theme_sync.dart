import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 폰의 화면 모드(라이트·다크)를 애플워치 앱에 알려 워치도 같은 모드로 그리게 합니다.
/// iOS에서만 보내고, 같은 값은 다시 보내지 않습니다. 워치가 없으면 조용히 넘어갑니다.
class WatchThemeSync {
  WatchThemeSync({
    @visibleForTesting MethodChannel? channel,
    @visibleForTesting bool? supported,
  }) : _channel = channel ?? const MethodChannel('jump/watch'),
       _supported =
           supported ??
           (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS);

  static final instance = WatchThemeSync();

  final MethodChannel _channel;
  final bool _supported;
  String? _last;

  Future<void> send(Brightness brightness) async {
    if (!_supported) return;
    final theme = brightness == Brightness.light ? 'light' : 'dark';
    if (theme == _last) return;
    _last = theme;
    try {
      await _channel.invokeMethod<void>('theme', theme);
    } on PlatformException {
      // 워치 연결 문제는 화면 모드에 영향을 주지 않습니다.
    } on MissingPluginException {
      // 위젯 테스트처럼 네이티브가 없을 때.
    }
  }
}
