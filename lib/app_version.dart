import 'package:package_info_plus/package_info_plus.dart';

/// 설정 '버전' 줄에 보여 줄 앱 버전(pubspec 의 version 중 + 앞부분, 예: 1.0.0).
/// main 에서 폰에 설치된 앱의 버전으로 채웁니다. 읽지 못하면(위젯 테스트 등) 기본값을 둡니다.
class AppVersion {
  AppVersion._();

  static String current = '1.0.0';

  static Future<void> load() async {
    try {
      final v = (await PackageInfo.fromPlatform()).version;
      if (v.isNotEmpty) current = v;
    } catch (_) {
      // 기본값을 그대로 씁니다.
    }
  }
}
