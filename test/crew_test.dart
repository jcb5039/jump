import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jump/friends/crew/crew_room_page.dart';
import 'package:jump/friends/data/crew_store.dart';
import 'package:jump/friends/data/friend_store.dart';
import 'package:jump/friends/data/together_store.dart';
import 'package:jump/friends/friends_page.dart';
import 'package:jump/friends/widgets/friend_widgets.dart';

import 'support/fake_crew_backend.dart';
import 'support/fake_friend_backend.dart';

/// 크루 3-1: 크루 만들기·초대·채팅·서랍(공지, 내보내기, 나가기).
void main() {
  const minji = PublicProfile(uid: 'u1', name: '김민지', id: 'minji_run');
  const haeun = PublicProfile(uid: 'u2', name: '박하은', id: 'haeun_run');
  const seojun = PublicProfile(uid: 'u3', name: '이서준', id: 'seojun_k');

  /// 아무와도 친구가 아닌 사람.
  const stranger = PublicProfile(uid: 'u9', name: '정우진', id: 'woojin_9');

  late FakeFriendBackend server;
  late FakeCrewBackend crews;
  var tick = DateTime(2026, 10, 24, 18);
  DateTime now() => tick = tick.add(const Duration(minutes: 1));

  CrewStore storeFor(PublicProfile me) =>
      CrewStore(backend: crews, me: () => me, clock: () => tick);

  setUp(() {
    tick = DateTime(2026, 10, 24, 18);
    server = FakeFriendBackend()
      ..profilesByUid[minji.uid] = minji
      ..profilesByUid[haeun.uid] = haeun
      ..profilesByUid[seojun.uid] = seojun
      ..profilesByUid[stranger.uid] = stranger
      ..friends[minji.uid] = {haeun.uid, seojun.uid}
      ..friends[haeun.uid] = {minji.uid}
      ..friends[seojun.uid] = {minji.uid};
    crews = FakeCrewBackend(server)..clock = now;
  });

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  group('저장소', () {
    test('만들고 초대하면, 초대받은 친구가 수락해 들어와요', () async {
      final a = storeFor(minji), b = storeFor(haeun);
      final id = await a.create('  여의도 퇴근런 ', [haeun]);
      await settle();
      expect(a.crews.single.name, '여의도 퇴근런');
      expect(a.crews.single.owner, minji.uid);

      b.start();
      await settle();
      expect(b.invites.single.crewName, '여의도 퇴근런');
      await b.accept(b.invites.single);
      await settle();
      expect(b.invites, isEmpty);
      expect(b.crews.single.id, id);
      expect(crews.crewById[id]!.members, [minji.uid, haeun.uid]);
      expect(crews.messagesById[id]!.last.kind, CrewMessageKind.join);
    });

    test('바로 만들기는 초대 코드를 기다리지 않고 돌아오고, 코드와 초대는 뒤에서 이어져요', () async {
      // 초대 코드 만들기(서버 함수)가 늦게 끝나는 서버.
      final slow = _SlowCodeBackend(server)
        ..clock = now
        ..actor = minji.uid;
      final a = CrewStore(backend: slow, me: () => minji, clock: () => tick);
      final id = await a.createQuick('여의도 퇴근런', [haeun]);
      await settle();
      // 코드가 아직 없어도 크루는 만들어져 목록에 보여요.
      expect(a.crews.single.id, id);
      expect(slow.crewById[id]!.code, isNull);
      expect(slow.invitesById, isEmpty);

      slow.gate.complete();
      await settle();
      expect(slow.crewById[id]!.code, isNotNull);
      expect(slow.invitesById.keys.single, '${id}_${haeun.uid}');
    });

    test('이름은 비우거나 20자를 넘길 수 없어요', () async {
      final a = storeFor(minji);
      expect(() => a.create('  ', const []), throwsA(isA<FriendException>()));
      expect(
        () => a.create('가' * 21, const []),
        throwsA(isA<FriendException>()),
      );
    });

    test('서버가 연결을 끊은 뒤(로그아웃 후 다시 로그인) 다시 열면 새 메시지가 목록에 와요', () async {
      final a = storeFor(minji), b = storeFor(haeun);
      final id = await a.create('반포 저녁런', [haeun]);
      b.start();
      await settle();
      await b.accept(b.invites.single);
      await settle();

      crews.dropWatches();
      await settle();
      await a.send(id, '끊긴 동안 보낸 메시지');
      await settle();
      expect(b.crews.single.lastMessage, isNull);

      // 크루 탭을 다시 열면 연결을 새로 잇고, 그 뒤에 오는 메시지도 바로 받습니다.
      await b.refresh();
      await settle();
      expect(b.crews.single.lastMessage!.text, '끊긴 동안 보낸 메시지');
      expect(b.unread(id), 1);
      await a.send(id, '다시 이은 뒤 보낸 메시지');
      await settle();
      await settle();
      expect(b.crews.single.lastMessage!.text, '다시 이은 뒤 보낸 메시지');
      expect(b.unread(id), 2);
    });

    test('메시지를 보내면 다른 멤버에게 안 읽은 수가 생기고, 읽으면 0이 돼요', () async {
      final a = storeFor(minji), b = storeFor(haeun);
      final id = await a.create('반포 저녁런', [haeun]);
      b.start();
      await settle();
      await b.accept(b.invites.single);
      await a.send(id, '오늘 8시 어때요?');
      await a.send(id, '물빛광장에서 만나요');
      await b.refresh();
      await settle();
      expect(b.unread(id), 2);
      expect(b.crews.single.lastMessage!.text, '물빛광장에서 만나요');

      await b.markRead(id);
      await b.refresh();
      expect(b.unread(id), 0);
      // 내가 보낸 메시지는 세지 않아요.
      expect(a.unread(id), 0);
    });

    test('공지와 내보내기는 크루장만 해요', () async {
      final a = storeFor(minji), b = storeFor(haeun);
      final id = await a.create('주말 LSD', [haeun]);
      b.start();
      await settle();
      await b.accept(b.invites.single);
      await settle();

      expect(
        () => b.setNotice(b.byId(id)!, '공지'),
        throwsA(isA<FriendException>()),
      );
      await a.setNotice(a.byId(id)!, '매주 토요일 7시');
      expect(crews.crewById[id]!.notice!.text, '매주 토요일 7시');

      expect(
        () => b.kick(b.byId(id)!, minji.uid),
        throwsA(isA<FriendException>()),
      );
      await a.kick(a.byId(id)!, haeun.uid);
      await settle();
      expect(crews.crewById[id]!.members, [minji.uid]);
      expect(b.crews, isEmpty);
    });

    test('크루장이 나가면 가장 오래된 멤버가 크루장이 되고, 혼자면 크루가 지워져요', () async {
      final a = storeFor(minji), b = storeFor(haeun);
      final id = await a.create('초보 모임', [haeun]);
      b.start();
      await settle();
      await b.accept(b.invites.single);
      await settle();

      await a.leave(a.byId(id)!);
      await settle();
      expect(crews.crewById[id]!.owner, haeun.uid);
      expect(crews.crewById[id]!.members, [haeun.uid]);

      await b.leave(b.byId(id)!);
      await settle();
      expect(crews.crewById[id], isNull);
    });
  });

  group('초대 코드', () {
    /// 서버 함수처럼, 부르는 사람을 정한 뒤 그 사람의 저장소를 돌려줍니다.
    CrewStore as(PublicProfile who) {
      crews.actor = who.uid;
      return storeFor(who);
    }

    test('크루를 만들면 6자리 코드가 생기고, 친구가 아니어도 코드로 들어와요', () async {
      final id = await as(minji).create('주말 LSD', const []);
      final code = crews.crewById[id]!.code!;
      expect(Crew.normalizeCode(code), code);
      expect(code, hasLength(6));

      // 소문자로 쳐도 들어가요.
      expect(await as(stranger).joinByCode(code.toLowerCase()), id);
      expect(crews.crewById[id]!.members, [minji.uid, stranger.uid]);
      expect(crews.messagesById[id]!.last.kind, CrewMessageKind.join);
      // 이미 멤버면 그대로예요.
      expect(await as(stranger).joinByCode(code), id);
      expect(crews.crewById[id]!.members, hasLength(2));
    });

    test('틀린 코드·모양이 다른 코드는 들어갈 수 없어요', () async {
      await as(minji).create('주말 LSD', const []);
      await expectLater(
        as(stranger).joinByCode('ZZZZZZ'),
        throwsA(
          isA<FriendException>().having(
            (e) => e.message,
            'message',
            '코드를 다시 확인해주세요',
          ),
        ),
      );
      await expectLater(
        as(stranger).joinByCode('AB0'),
        throwsA(
          isA<FriendException>().having(
            (e) => e.message,
            'message',
            '코드 6자리를 확인해주세요',
          ),
        ),
      );
    });

    test('크루장이 코드를 바꾸면 예전 코드는 막혀요. 크루장만 바꿀 수 있어요', () async {
      final id = await as(minji).create('주말 LSD', const []);
      final old = crews.crewById[id]!.code!;
      final fresh = await as(minji).issueCode(crews.crewById[id]!);
      expect(fresh, isNot(old));
      expect(crews.crewById[id]!.code, fresh);

      await expectLater(
        as(stranger).joinByCode(old),
        throwsA(isA<FriendException>()),
      );
      expect(await as(stranger).joinByCode(fresh), id);
      await expectLater(
        as(stranger).issueCode(crews.crewById[id]!),
        throwsA(isA<FriendException>()),
      );
    });

    test('내보낸 사람은 코드로 못 들어와요. 다시 초대받아 들어오면 풀리고, 다시 내보내면 또 막혀요', () async {
      final id = await as(minji).create('주말 LSD', [haeun]);
      final code = crews.crewById[id]!.code!;
      final b = as(haeun)..start();
      await settle();
      await b.accept(b.invites.single);

      // 1. 내보내면 코드로 못 들어와요.
      await as(minji).kick(crews.crewById[id]!, haeun.uid);
      await expectLater(
        as(haeun).joinByCode(code),
        throwsA(
          isA<FriendException>().having(
            (e) => e.message,
            'message',
            '이 크루에는 코드로 들어갈 수 없어요',
          ),
        ),
      );

      // 2. 크루장이 다시 초대해 수락하면 막힘이 풀려요.
      await as(minji).invite(crews.crewById[id]!, haeun);
      final again = as(haeun)..start();
      await settle();
      await again.accept(again.invites.single);
      expect(crews.bannedById[id], isNot(contains(haeun.uid)));

      // 3. 스스로 나간 뒤에는 코드로 다시 들어올 수 있어요.
      await again.leave(crews.crewById[id]!);
      expect(await as(haeun).joinByCode(code), id);

      // 4. 다시 내보내면 또 막혀요.
      await as(minji).kick(crews.crewById[id]!, haeun.uid);
      await expectLater(
        as(haeun).joinByCode(code),
        throwsA(isA<FriendException>()),
      );
    });

    test('새로 들어온 사람은 들어온 뒤의 채팅만 보고, 다시 들어오면 그때부터 봐요', () async {
      final a = as(minji);
      final id = await a.create('주말 LSD', const []);
      final code = crews.crewById[id]!.code!;
      await a.send(id, '들어오기 전 이야기');

      final b = as(stranger);
      await b.joinByCode(code);
      await settle();
      var seen = await b.messages(id).first;
      expect(seen.map((m) => m.kind), [CrewMessageKind.join]);
      // 목록 미리보기에도 들어오기 전 메시지는 안 보여요.
      await b.refresh();
      await settle();
      expect(b.lastMessageOf(b.byId(id)!), isNull);

      await a.send(id, '어서 와요');
      seen = await b.messages(id).first;
      expect(seen.map((m) => m.text), ['', '어서 와요']);
      await b.refresh();
      await settle();
      expect(b.lastMessageOf(b.byId(id)!)?.text, '어서 와요');

      // 나갔다가 다시 들어오면 다시 들어온 때부터예요.
      await b.leave(b.byId(id)!);
      await a.send(id, '나간 동안 이야기');
      await as(stranger).joinByCode(code);
      seen = await b.messages(id).first;
      expect(seen.map((m) => m.kind), [CrewMessageKind.join]);
    });

    test('크루장과 차단 관계면 코드로 못 들어와요', () async {
      final id = await as(minji).create('주말 LSD', const []);
      server.blocks[minji.uid] = {stranger.uid};
      await expectLater(
        as(stranger).joinByCode(crews.crewById[id]!.code!),
        throwsA(isA<FriendException>()),
      );
    });
  });

  group('화면', () {
    late FriendStore friends;
    late CrewStore crewStore;

    setUp(() {
      friends = FriendStore(
        backend: server,
        me: () => minji,
        clock: () => tick,
      );
      crewStore = storeFor(minji);
      // 서버 함수(코드 만들기·코드로 들어가기)를 부르는 사람은 김민지예요.
      crews.actor = minji.uid;
    });

    Future<void> open(WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: FriendsPage(
            store: friends,
            crew: crewStore,
            together: TogetherStore(
              backend: server,
              me: () => minji,
              records: () async => const [],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('크루'));
      await tester.pumpAndSettle();
    }

    testWidgets('크루를 만들면 채팅방이 열리고, 메시지를 보낼 수 있어요', (tester) async {
      await open(tester);
      expect(find.text('아직 크루가 없어요'), findsOneWidget);

      await tester.tap(find.text('크루 만들기'));
      await tester.pumpAndSettle();
      // 한 화면: 크루 이름과 크루원 초대만 있어요(소개·활동·공개 설정은 없음).
      expect(find.text('크루원 초대하기'), findsOneWidget);
      expect(find.text('크루를 만든 뒤 초대 코드로도 참여할 수 있어요'), findsOneWidget);
      expect(find.text('소개'), findsNothing);
      expect(find.text('공개 설정'), findsNothing);
      expect(find.text('1/2'), findsNothing);
      // 이름을 쓰기 전에는 만들 수 없어요.
      final button = find.widgetWithText(FilledButton, '초대 없이 크루 만들기');
      expect(tester.widget<FilledButton>(button).onPressed, isNull);
      await tester.enterText(find.byType(TextField).at(0), '여의도 퇴근런');
      await tester.pump();
      expect(tester.widget<FilledButton>(button).onPressed, isNotNull);

      expect(find.text('골라주세요'), findsOneWidget);
      await tester.tap(find.text('박하은'));
      await tester.pump();
      expect(find.text('1명 골랐어요'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, '1명 초대하고 크루 만들기'));
      await tester.pumpAndSettle();

      expect(find.text('첫 메시지를 보내보세요'), findsOneWidget);
      expect(crews.invitesById.values.single.to, haeun.uid);
      final info = crews.crewById.values.single.info;
      expect(info.intro, isEmpty);
      expect(info.place, isEmpty);
      expect(info.isPublic, isFalse);

      await tester.enterText(find.byType(TextField), '오늘 한강 한 바퀴 어때요?');
      await tester.pump();
      await tester.tap(find.byTooltip('보내기'));
      await tester.pumpAndSettle();
      expect(find.text('오늘 한강 한 바퀴 어때요?'), findsOneWidget);

      await tester.tap(find.byTooltip('크루 목록으로'));
      await tester.pumpAndSettle();
      expect(find.text('여의도 퇴근런'), findsOneWidget);
      expect(find.text('나: 오늘 한강 한 바퀴 어때요?'), findsOneWidget);
    });

    /// 박하은이 '반포 저녁런'에 들어와 [text]를 쓴 채팅방을 엽니다. 크루 번호를 돌려줍니다.
    Future<String> openWithMessage(WidgetTester tester, String text) async {
      late String id;
      await tester.runAsync(() async {
        id = await crewStore.create('반포 저녁런', [haeun]);
        final b = storeFor(haeun)..start();
        await settle();
        await b.accept(b.invites.single);
        await b.send(id, text);
        await settle();
      });
      await open(tester);
      await tester.tap(find.bySemanticsLabel(RegExp('^반포 저녁런 크루 채팅방')));
      await tester.pumpAndSettle();
      return id;
    }

    // 2026-12-16: 채팅 메시지 가리기만 되돌림(모집 참여·초대 코드는 12-08 결정 그대로).
    testWidgets('차단한 사람의 채팅 메시지는 내 화면에서 가려요', (tester) async {
      server.blocks[minji.uid] = {haeun.uid};
      await tester.runAsync(() => friends.refresh());
      await openWithMessage(tester, '광고 링크예요');
      expect(find.text('광고 링크예요'), findsNothing);
      expect(find.text('차단한 사용자의 메시지예요'), findsOneWidget);
      expect(find.text('박하은 님이 들어왔어요'), findsOneWidget);

      // 가린 메시지를 길게 누르면 신고만 할 수 있어요.
      await tester.longPress(find.text('차단한 사용자의 메시지예요'));
      await tester.pumpAndSettle();
      expect(find.text('신고하기'), findsOneWidget);
      expect(find.text('답장하기'), findsNothing);
      expect(find.text('차단하기'), findsNothing);
    });

    testWidgets('남의 말풍선을 길게 누르면 답장·신고·차단, 내 말풍선은 답장만 보여요', (tester) async {
      await openWithMessage(tester, '오늘 몇 시에 모여요?');
      await tester.longPress(find.text('오늘 몇 시에 모여요?'));
      await tester.pumpAndSettle();
      expect(find.text('답장하기'), findsOneWidget);
      expect(find.text('신고하기'), findsOneWidget);
      expect(find.text('차단하기'), findsOneWidget);
      await tester.tap(find.text('닫기'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), '7시요');
      await tester.pump();
      await tester.tap(find.byTooltip('보내기'));
      await tester.pumpAndSettle();
      await tester.longPress(find.text('7시요'));
      await tester.pumpAndSettle();
      expect(find.text('답장하기'), findsOneWidget);
      expect(find.text('신고하기'), findsNothing);
      expect(find.text('차단하기'), findsNothing);
    });

    testWidgets('답장하기를 누르면 입력칸 위에 띠가 뜨고, 보내면 원래 글이 함께 보여요', (tester) async {
      final id = await openWithMessage(tester, '오늘 몇 시에 모여요?');
      await tester.longPress(find.text('오늘 몇 시에 모여요?'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('답장하기'));
      await tester.pumpAndSettle();
      expect(find.text('박하은 님에게 답장'), findsOneWidget);

      // ✕로 취소하면 띠가 사라지고 보통 글로 나가요.
      await tester.tap(find.byTooltip('답장 취소'));
      await tester.pumpAndSettle();
      expect(find.text('박하은 님에게 답장'), findsNothing);

      await tester.longPress(find.text('오늘 몇 시에 모여요?'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('답장하기'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '7시요');
      await tester.pump();
      await tester.tap(find.byTooltip('보내기'));
      await tester.pumpAndSettle();

      final sent = crews.messagesById[id]!.last;
      expect(sent.text, '7시요');
      expect(sent.reply?.uid, haeun.uid);
      expect(sent.reply?.text, '오늘 몇 시에 모여요?');
      // 풍선 안에 인용이 붙고(원래 글이 두 번 보임), 입력칸 위 띠는 사라져요.
      expect(find.text('박하은 님에게 답장'), findsOneWidget);
      expect(find.text('오늘 몇 시에 모여요?'), findsNWidgets(2));
      expect(find.byTooltip('답장 취소'), findsNothing);
    });

    testWidgets('채팅 메시지를 신고하면 크루·메시지와 글이 함께 가고, 이어서 차단하면 가려져요', (tester) async {
      final id = await openWithMessage(tester, '광고 링크예요');
      await tester.longPress(find.text('광고 링크예요'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('신고하기'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('스팸 · 광고'));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, '신고하기'));
      await tester.pumpAndSettle();

      final report = server.reports.single;
      expect(report.target, haeun.uid);
      expect(report.reason, ReportReason.spam);
      expect(report.crewId, id);
      expect(report.messageId, crews.messagesById[id]!.last.id);
      expect(report.messageText, '광고 링크예요');

      await tester.tap(find.text('박하은 님 차단하기'));
      await tester.pumpAndSettle();
      expect(find.text('박하은 님을 차단할까요?'), findsOneWidget);
      await tester.tap(find.text('차단하기').last);
      await tester.pumpAndSettle();
      expect(server.blocks[minji.uid], contains(haeun.uid));
      expect(find.text('광고 링크예요'), findsNothing);
      expect(find.text('차단한 사용자의 메시지예요'), findsOneWidget);
    });

    testWidgets('인용을 누르면 멀리 있는 원래 메시지로 올라가요', (tester) async {
      late String id;
      await tester.runAsync(() async {
        id = await crewStore.create('반포 저녁런', [haeun]);
        final b = storeFor(haeun)..start();
        await settle();
        await b.accept(b.invites.single);
        await b.send(id, '이번 주 토요일 어때요?');
        final first = crews.messagesById[id]!.last;
        // 사이에 다른 글이 많이 쌓여 원래 글이 처음 불러오는 50개 밖으로 밀려요(더 불러와서 찾아야 함).
        for (var i = 1; i <= 70; i++) {
          await b.send(id, '잡담 $i');
        }
        await crewStore.send(id, '좋아요', replyTo: first);
        await settle();
      });
      await open(tester);
      await tester.tap(find.bySemanticsLabel(RegExp('^반포 저녁런 크루 채팅방')));
      await tester.pumpAndSettle();

      // 원래 글의 말풍선(큰 글씨 15)은 아직 그려지지 않았고, 인용(작은 글씨)만 보여요.
      final original = find.byWidgetPredicate(
        (w) =>
            w is Text && w.data == '이번 주 토요일 어때요?' && w.style?.fontSize == 15,
      );
      expect(original, findsNothing);
      await tester.tap(find.text('박하은 님에게 답장'));
      await tester.pumpAndSettle();
      expect(original.hitTestable(), findsOneWidget);
      expect(find.text('원래 메시지를 찾지 못했어요'), findsNothing);
      // 잠깐 밝아졌다 돌아오는 시간이 지나요.
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
    });

    testWidgets('원래 메시지를 볼 수 없으면 인용을 눌렀을 때 알려 줘요', (tester) async {
      late String id;
      await tester.runAsync(() async {
        id = await crewStore.create('반포 저녁런', [haeun]);
        // 내가 볼 수 없는(없어진) 글에 단 답장.
        await crews.sendMessage(
          id,
          minji.uid,
          '좋아요',
          reply: CrewReply(id: '없는 글', uid: haeun.uid, text: '예전 글'),
        );
        await settle();
      });
      await open(tester);
      await tester.tap(find.bySemanticsLabel(RegExp('^반포 저녁런 크루 채팅방')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('예전 글'));
      await tester.pumpAndSettle();
      expect(find.text('원래 메시지를 찾지 못했어요'), findsOneWidget);
      // 안내 글이 저절로 사라지는 시간이 지나요.
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
    });

    // 2026-12-11: 아래 친구 탭 빨간 점이 크루 채팅 때문이면 친구 화면의 '크루' 칸에도 점이 보여요.
    testWidgets('안 읽은 크루 채팅이 있으면 크루 칸에 빨간 점, 읽으면 사라져요', (tester) async {
      late String id;
      await tester.runAsync(() async {
        id = await crewStore.create('반포 저녁런', [haeun]);
        final b = storeFor(haeun)..start();
        await settle();
        await b.accept(b.invites.single);
        await b.send(id, '오늘 8시 어때요?');
        await crewStore.refresh();
        await settle();
      });
      expect(crewStore.hasUnread, isTrue);

      await open(tester);
      expect(find.byKey(const ValueKey('crew-tab-dot')), findsOneWidget);
      // 함께 달리기 칸으로 가도 '크루' 칸의 점은 그대로예요.
      await tester.tap(find.text('함께 달리기'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('crew-tab-dot')), findsOneWidget);

      await tester.runAsync(() async {
        await crewStore.markRead(id);
        await crewStore.refresh();
        await settle();
      });
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('crew-tab-dot')), findsNothing);
    });

    // 2026-12-11: 처음엔 최근 50개만 불러오고, 맨 위까지 올리면 버튼 없이 50개씩 더 불러와요.
    testWidgets('채팅방 맨 위까지 올리면 이전 메시지를 저절로 더 불러와요', (tester) async {
      await tester.runAsync(() async {
        final id = await crewStore.create('반포 저녁런', const []);
        for (var i = 1; i <= 70; i++) {
          await crewStore.send(id, '메시지 $i');
        }
        await settle();
      });

      await open(tester);
      await tester.tap(find.bySemanticsLabel(RegExp('^반포 저녁런 크루 채팅방')));
      await tester.pumpAndSettle();
      expect(find.text('메시지 70'), findsOneWidget);
      expect(find.text('이전 메시지 보기'), findsNothing);
      // 맨 위까지 올립니다(새 메시지가 아래인 목록이라 위로 끌어내림).
      for (var i = 0; i < 30 && find.text('메시지 1').evaluate().isEmpty; i++) {
        await tester.drag(find.byType(ListView).last, const Offset(0, 600));
        await tester.pumpAndSettle();
      }
      expect(find.text('메시지 1'), findsOneWidget);
    });

    testWidgets('나가자마자 서버 소식이 먼저 와도 채팅방만 닫혀요(검은 화면 방지)', (tester) async {
      await tester.runAsync(() async {
        final id = await crewStore.create('주말 LSD', [haeun]);
        final b = storeFor(haeun)..start();
        await settle();
        await b.accept(b.invites.single);
        expect(crews.crewById[id]!.members, hasLength(2));
      });
      crews.notifyBeforeDone = true;
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      // 앱처럼 친구 탭 아래에 다른 화면(바닥)이 깔린 상태에서 시작합니다.
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => FriendsPage(
                        store: friends,
                        crew: crewStore,
                        together: TogetherStore(
                          backend: server,
                          me: () => minji,
                          records: () async => const [],
                        ),
                      ),
                    ),
                  ),
                  child: const Text('바닥 화면'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('바닥 화면'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('크루'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel(RegExp('^주말 LSD 크루 채팅방')));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('채팅방 메뉴'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('나가기'));
      await tester.pumpAndSettle();
      expect(find.textContaining('김민지 님'), findsNothing);
      await tester.tap(find.widgetWithText(FilledButton, '나가기'));
      await tester.pumpAndSettle();
      // 한 번 더 물어봐요.
      expect(find.text('정말 나갈까요?'), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('나가기'),
        ),
      );
      await tester.pumpAndSettle();

      // 직접 나갔으니 강제퇴장 안내는 뜨지 않아요.
      expect(find.text('강제퇴장됐어요'), findsNothing);
      // 크루 목록(친구 탭)으로 돌아오고, 바닥 화면까지 닫히지 않아요.
      expect(find.text('크루 만들기'), findsOneWidget);
      expect(find.text('바닥 화면'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('채팅방을 보는 중에 내보내지면 강제퇴장 안내가 뜨고, 확인하면 크루 목록으로 가요', (
      tester,
    ) async {
      late CrewStore owner;
      late String id;
      await tester.runAsync(() async {
        owner = storeFor(haeun);
        id = await owner.create('주말 LSD', [minji]);
        crewStore.start();
        await settle();
        await crewStore.accept(crewStore.invites.single);
        await settle();
      });
      await open(tester);
      await tester.tap(find.bySemanticsLabel(RegExp('^주말 LSD 크루 채팅방')));
      await tester.pumpAndSettle();
      expect(find.text('강제퇴장됐어요'), findsNothing);

      await tester.runAsync(() async {
        await owner.kick(crews.crewById[id]!, minji.uid);
        await settle();
      });
      await tester.pumpAndSettle();
      expect(find.text('강제퇴장됐어요'), findsOneWidget);
      expect(find.textContaining("'주말 LSD' 크루에서 내보냈어요"), findsOneWidget);

      await tester.tap(find.text('확인'));
      await tester.pumpAndSettle();
      expect(find.text('강제퇴장됐어요'), findsNothing);
      expect(find.text('크루 만들기'), findsOneWidget);
      expect(find.byTooltip('채팅방 메뉴'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('내보내기와 나가기는 한 번 더 묻고, 취소하면 그대로예요', (tester) async {
      late String id;
      await tester.runAsync(() async {
        id = await crewStore.create('주말 LSD', [haeun]);
        final b = storeFor(haeun)..start();
        await settle();
        await b.accept(b.invites.single);
        await settle();
      });
      await open(tester);
      await tester.tap(find.bySemanticsLabel(RegExp('^주말 LSD 크루 채팅방')));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('채팅방 메뉴'));
      await tester.pumpAndSettle();

      // 내보내기: 두 번째 창에서 취소하면 그대로예요.
      await tester.tap(find.byTooltip('박하은 님 내보내기'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '내보내기'));
      await tester.pumpAndSettle();
      expect(find.text('정말 내보낼까요?'), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('취소'),
        ),
      );
      await tester.pumpAndSettle();
      expect(crews.crewById[id]!.members, contains(haeun.uid));

      // 나가기: 두 번째 창에서 취소해도 그대로예요.
      await tester.tap(find.text('나가기'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '나가기'));
      await tester.pumpAndSettle();
      expect(find.text('정말 나갈까요?'), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('취소'),
        ),
      );
      await tester.pumpAndSettle();
      expect(crews.crewById[id]!.members, contains(minji.uid));

      // 두 번 다 누르면 내보내요.
      await tester.tap(find.byTooltip('박하은 님 내보내기'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '내보내기'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('내보내기'),
        ),
      );
      await tester.pumpAndSettle();
      expect(crews.crewById[id]!.members, [minji.uid]);
    });

    testWidgets('알림 버튼은 글자 없이 종 모양으로 지금 상태를 보여 줘요', (tester) async {
      late String id;
      await tester.runAsync(() async {
        id = await crewStore.create('주말 LSD', const []);
      });
      await open(tester);
      await tester.tap(find.bySemanticsLabel(RegExp('^주말 LSD 크루 채팅방')));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('채팅방 메뉴'));
      await tester.pumpAndSettle();
      expect(find.text('알림 끄기'), findsNothing);
      expect(
        find.byWidgetPredicate(
          (w) => w is FriendIcon && w.kind == FriendIconKind.bell,
        ),
        findsOneWidget,
      );

      await tester.tap(find.bySemanticsLabel('크루 알림 켜짐, 눌러서 끄기'));
      await tester.pumpAndSettle();
      expect(crewStore.muted(id), isTrue);
      expect(
        find.byWidgetPredicate(
          (w) => w is FriendIcon && w.kind == FriendIconKind.bellOff,
        ),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('크루 알림 꺼짐, 눌러서 켜기'), findsOneWidget);
    });

    testWidgets('서랍에 초대 코드가 보이고, 코드가 없던 크루는 크루장이 열면 생기고, 바꿀 수 있어요', (
      tester,
    ) async {
      late String id;
      await tester.runAsync(() async {
        // 코드를 못 만든 예전 크루처럼 만듭니다.
        crews.actor = '';
        id = await crewStore.create('주말 LSD', const []);
        crews.actor = minji.uid;
      });
      expect(crews.crewById[id]!.code, isNull);
      await open(tester);
      await tester.tap(find.bySemanticsLabel(RegExp('^주말 LSD 크루 채팅방')));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('채팅방 메뉴'));
      await tester.pumpAndSettle();

      final code = crews.crewById[id]!.code!;
      expect(find.text(code), findsOneWidget);
      expect(find.text('친구가 아니어도 이 코드로 들어올 수 있어요'), findsNothing);
      // 복사한 글자를 받아 둡니다(테스트에는 진짜 클립보드가 없어서).
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String?;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await tester.tap(find.byTooltip('코드 복사'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(copied, code);
      // 복사하면 하단 알림 대신 복사 버튼이 잠깐 체크 표시로 바뀌어요.
      expect(find.byTooltip('복사했어요'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
      await tester.pumpAndSettle(const Duration(seconds: 5));

      await tester.tap(find.byTooltip('코드 바꾸기'));
      await tester.pumpAndSettle();
      expect(find.text('초대 코드를 바꿀까요?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, '바꾸기'));
      await tester.pumpAndSettle();
      final fresh = crews.crewById[id]!.code!;
      expect(fresh, isNot(code));
      expect(find.text(fresh), findsOneWidget);
      await tester.pumpAndSettle(const Duration(seconds: 5));
    });

    testWidgets('크루 탭에서 코드를 넣으면 그 크루 채팅방이 열려요(친구가 아니어도)', (tester) async {
      late String code;
      await tester.runAsync(() async {
        crews.actor = seojun.uid;
        final id = await storeFor(seojun).create('반포 저녁런', const []);
        code = crews.crewById[id]!.code!;
        crews.actor = minji.uid;
      });
      await open(tester);
      await tester.tap(find.text('코드로 참가'));
      await tester.pumpAndSettle();
      // 창 제목과 버튼 두 곳에 같은 이름이 보여요.
      expect(find.text('코드로 참가'), findsNWidgets(2));
      expect(find.text('코드 6자리를 입력해주세요'), findsOneWidget);

      // 틀린 코드면 안내가 떠요.
      await tester.enterText(find.byType(TextField), 'zzzzzz');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, '들어가기'));
      await tester.pumpAndSettle();
      expect(find.text('코드를 다시 확인해주세요'), findsOneWidget);

      // 소문자로 쳐도 대문자로 바뀌어 들어가요.
      await tester.enterText(find.byType(TextField), code.toLowerCase());
      await tester.pump();
      expect(find.text(code), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, '들어가기'));
      await tester.pumpAndSettle();
      expect(find.byType(CrewRoomPage), findsOneWidget);
      expect(find.text('김민지 님이 들어왔어요'), findsOneWidget);
    });

    testWidgets('서랍에서 공지를 쓰고 크루를 나갈 수 있어요', (tester) async {
      await tester.runAsync(() async {
        await crewStore.create('주말 LSD', const []);
        await settle();
      });
      await open(tester);
      await tester.tap(find.bySemanticsLabel(RegExp('^주말 LSD 크루 채팅방')));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('채팅방 메뉴'));
      await tester.pumpAndSettle();
      expect(find.text('멤버 1명'), findsOneWidget);
      expect(find.text('크루장'), findsOneWidget);

      await tester.tap(find.text('아직 공지가 없어요'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, '매주 토요일 7시에 모여요');
      await tester.tap(find.text('저장'));
      await tester.pumpAndSettle();
      expect(find.text('매주 토요일 7시에 모여요'), findsOneWidget);

      await tester.tap(find.text('나가기'));
      await tester.pumpAndSettle();
      expect(find.textContaining('혼자 남은 크루라'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, '나가기'));
      await tester.pumpAndSettle();
      // 한 번 더 물어봐요.
      expect(find.text('정말 나갈까요?'), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('나가기'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('아직 크루가 없어요'), findsOneWidget);
      expect(crews.crewById, isEmpty);
    });
  });
}

/// 초대 코드 만들기가 [gate]를 열 때까지 끝나지 않는 가짜 서버(쉬던 서버 함수가 켜지는 동안을 흉내 냅니다).
class _SlowCodeBackend extends FakeCrewBackend {
  _SlowCodeBackend(super.friends);

  final gate = Completer<void>();

  @override
  Future<String> issueCode(String crewId) async {
    await gate.future;
    return super.issueCode(crewId);
  }
}
