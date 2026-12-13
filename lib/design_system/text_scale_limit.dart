import 'package:flutter/widgets.dart';

/// 폰 설정에서 글자를 아무리 키워도 앱 글자는 이 배율까지만 커집니다.
/// 1.35배(아이폰 일반 설정의 가장 큰 글자)부터 아래 탭 바·로그인 버튼 등이 넘쳐서(2026-12-13 점검) 1.2배로 둡니다.
const double maxTextScale = 1.2;

/// MaterialApp 의 builder 로 씁니다. 줄이기만 하고 키우지는 않습니다.
Widget limitTextScale(BuildContext context, Widget? child) {
  final media = MediaQuery.of(context);
  return MediaQuery(
    data: media.copyWith(
      textScaler: media.textScaler.clamp(maxScaleFactor: maxTextScale),
    ),
    child: child ?? const SizedBox.shrink(),
  );
}
