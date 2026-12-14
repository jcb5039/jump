// 시각·페이스·걸린 시간을 화면에 보이는 글자로 바꿉니다. 기록·친구·홈이 함께 씁니다.

String clockText(DateTime time) =>
    '${time.hour < 12 ? '오전' : '오후'} ${time.hour % 12 == 0 ? 12 : time.hour % 12}:${time.minute.toString().padLeft(2, '0')}';
String paceText(int seconds) =>
    "${seconds ~/ 60}'${(seconds % 60).toString().padLeft(2, '0')}\"";

/// 말로 쓰는 시간: 1시간 2분 5초, 32분 5초, 1분이 안 되면 35초. 숫자 앞에 0을 붙이지 않습니다.
String durationWords(int seconds) {
  final h = seconds ~/ 3600, m = seconds ~/ 60 % 60, s = seconds % 60;
  if (h > 0) return '$h시간 $m분 $s초';
  return m > 0 ? '$m분 $s초' : '$s초';
}
