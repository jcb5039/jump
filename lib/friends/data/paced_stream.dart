import 'dart:async';

import 'package:flutter/foundation.dart';

/// 평소에는 [listen]으로 바뀔 때마다 받고, [slow]가 true인 동안에는 듣기를 멈추고 [every]마다
/// [fetch]로 한 번씩만 받아 옵니다. 함께 달리기에서 집중 화면인 사람이 팀원 위치를 덜 자주 받는 데 씁니다
/// (2026-12-15 사용자 결정). [slow]를 주지 않으면 [listen] 그대로입니다.
///
/// 받아 오지 못하면 건너뛰고 다음 차례에 다시 받습니다. [slow]가 false로 돌아오면 다시 듣기 시작하고,
/// 듣기 시작하면 지금 값이 바로 옵니다.
Stream<T> pacedStream<T>({
  required Stream<T> Function() listen,
  required Future<T> Function() fetch,
  ValueListenable<bool>? slow,
  Duration every = const Duration(seconds: 10),
}) {
  if (slow == null) return listen();
  late final StreamController<T> out;
  StreamSubscription<T>? sub;
  Timer? timer;
  var fetching = false, live = false;

  Future<void> poll() async {
    if (fetching) return;
    fetching = true;
    try {
      final value = await fetch().timeout(every);
      if (live && slow.value) out.add(value);
    } catch (_) {
      // 인터넷이 잠깐 끊겼으면 다음 차례에 다시 받습니다.
    } finally {
      fetching = false;
    }
  }

  void apply() {
    if (!live) return;
    if (slow.value) {
      unawaited(sub?.cancel());
      sub = null;
      timer ??= Timer.periodic(every, (_) => poll());
    } else {
      timer?.cancel();
      timer = null;
      sub ??= listen().listen(out.add, onError: out.addError);
    }
  }

  out = StreamController<T>(
    onListen: () {
      live = true;
      slow.addListener(apply);
      apply();
    },
    onCancel: () async {
      live = false;
      slow.removeListener(apply);
      timer?.cancel();
      timer = null;
      final s = sub;
      sub = null;
      await s?.cancel();
    },
  );
  return out.stream;
}
