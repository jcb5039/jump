// 시각·페이스·걸린 시간을 화면에 보이는 글자로 바꿉니다. 기록·친구·홈이 함께 씁니다.

String clockText(DateTime time) =>
    '${time.hour < 12 ? '오전' : '오후'} ${time.hour % 12 == 0 ? 12 : time.hour % 12}:${time.minute.toString().padLeft(2, '0')}';
String paceText(int seconds) =>
    "${seconds ~/ 60}'${(seconds % 60).toString().padLeft(2, '0')}\"";
String durationWords(int seconds) =>
    '${seconds >= 3600 ? '${seconds ~/ 3600}시간 ' : ''}${seconds ~/ 60 % 60}분 ${(seconds % 60).toString().padLeft(2, '0')}초';
