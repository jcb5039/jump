import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../design_system/app_colors.dart';
import '../../design_system/app_sheet.dart';
import '../../design_system/inline_notice.dart';
import '../../common/run_format.dart';
import '../data/crew_store.dart';
import '../data/friend_store.dart';
import '../feed/feed_menu.dart';
import '../widgets/friend_widgets.dart';
import 'crew_info_drawer.dart';
import 'crew_run_pages.dart';
import 'crew_team_result_page.dart';

/// 17-8 크루 채팅방: 최근 메시지(위로 올리면 더 보기), 글자 보내기. 오른쪽 위 메뉴로 서랍(17-11)을 엽니다.
/// 말풍선·카드를 길게 누르면 답장하기·신고하기·차단하기 창이 뜹니다(2026-12-16, 애플 심사: 채팅에 신고·차단 필요).
/// 차단한 사람의 메시지는 내 화면에서만 가려서 보여 줍니다(모집 참여·초대 코드는 12-08 결정대로 차단을 따지지 않음).
/// 방장이 나를 내보내면 '강제퇴장' 안내를 띄우고, 확인을 누르면 크루 목록으로 돌아갑니다.
/// '함께 시작'으로 함께 달리기 모집을 열고, 채팅방의 모집 카드에서 참여합니다.
class CrewRoomPage extends StatefulWidget {
  const CrewRoomPage({
    super.key,
    required this.id,
    required this.friends,
    this.store,
  });

  final String id;
  final FriendStore friends;

  /// 테스트에서만 넣습니다. 없으면 앱 전체 저장소를 씁니다.
  final CrewStore? store;

  /// 한 번에 불러오는 메시지 수.
  static const pageSize = 50;

  /// 지금 열려 있는 채팅방 화면(크루 번호 → 화면). 크루로 달린 뒤 결과 화면에서 '완료'를 누르면
  /// 이 화면으로 돌아옵니다.
  static final Map<String, Route<dynamic>> _openRoutes = {};

  /// [crewId] 채팅방이 열려 있으면 그 화면. 없으면 null.
  static Route<dynamic>? openRoute(String crewId) {
    final route = _openRoutes[crewId];
    return route != null && route.isActive ? route : null;
  }

  @override
  State<CrewRoomPage> createState() => _CrewRoomPageState();
}

/// 길게 눌러 뜨는 창에서 고르는 일.
enum _MessageAction { reply, report, block }

/// 차단한 사람의 메시지 자리에 보이는 글.
const _hiddenText = '차단한 사용자의 메시지예요';

class _CrewRoomPageState extends State<CrewRoomPage> {
  CrewStore get _store => widget.store ?? CrewStore.instance;

  final _text = TextEditingController();
  final _focus = FocusNode();

  /// 답장할 메시지. 있으면 입력칸 위에 띠가 보이고, 보내면 그 메시지에 단 답장이 됩니다.
  CrewMessage? _replyTo;

  /// 인용을 누르면 원래 메시지로 올라가기 위한 것들(2026-12-16).
  /// 목록은 보이는 줄만 그리므로, 메시지마다 표식([_keys])을 달아 두고 그 줄이 그려질 때까지 조금씩 올라갑니다.
  final _scroll = ScrollController();
  final Map<String, GlobalKey> _keys = {};
  GlobalKey _keyOf(String id) => _keys[id] ??= GlobalKey(debugLabel: id);

  /// 방금 찾아간 메시지. 잠깐 밝게 보여 줍니다.
  String? _flashId;
  Timer? _flashTimer;
  bool _jumping = false;

  /// 이전 메시지를 더 불러오는 동안 기다리는 것. 새 목록이 오면 끝납니다.
  Completer<void>? _olderDone;

  /// 원래 메시지를 찾으려고 이전 메시지를 더 불러오는 횟수 한도(50개씩, 서버 읽기가 한없이 늘지 않게).
  static const _maxJumpLoads = 5;
  final _scaffold = GlobalKey<ScaffoldState>();
  StreamSubscription<Crew?>? _crewSub;
  StreamSubscription<List<CrewMessage>>? _messageSub;
  Crew? _crew;
  bool _gone = false;

  /// 방장이 나를 내보냈으면 true. 안내는 한 번만 띄웁니다([_kickShown]).
  bool _kicked = false, _kickShown = false;

  /// 안내 창에 쓸 크루 이름. 내보내지면 크루를 더 읽을 수 없어서 미리 적어 둡니다.
  String? _name;
  List<CrewMessage> _messages = const [];
  int _limit = CrewRoomPage.pageSize;

  /// 이전 메시지를 더 불러오는 중이면 true(맨 위에 닿을 때마다 한 번만 부르도록).
  bool _loadingOlder = false;
  bool _sending = false;

  /// 안 되면 누른 곳 가까이에 빨간 글씨로 알립니다('send' 입력 칸 바로 위, 'run:번호' 그 모집 카드 아래).
  final _notices = Notices();

  @override
  void initState() {
    super.initState();
    _crew = _store.byId(widget.id);
    _name = _crew?.name;
    _crewSub = _store.watch(widget.id).listen((crew) {
      if (!mounted) return;
      final me = _store.me?.uid;
      final wasMember = _crew?.members.contains(me) ?? false;
      final gone = crew == null || !crew.members.contains(me);
      setState(() {
        _crew = crew;
        _name = crew?.name ?? _name;
        _gone = gone;
        // 멤버였다가 빠졌는데 내가 나간 게 아니면, 방장이 내보낸 것입니다.
        if (gone && wasMember && !_store.leftByMe(widget.id)) _kicked = true;
      });
      if (crew != null) unawaited(_store.loadPeople(crew.members));
    }, onError: (Object _) => setState(() => _gone = true));
    _listen();
    // 차단하거나 풀면 가린 메시지를 바로 다시 그립니다.
    widget.friends.addListener(_onFriends);
    unawaited(_store.markRead(widget.id));
    // 이 방을 보는 동안에는 이 크루의 채팅 알림 띠를 띄우지 않습니다.
    _store.openedRoom(widget.id);
  }

  void _onFriends() {
    if (mounted) setState(() {});
  }

  Set<String> get _blockedIds => {
    for (final p in widget.friends.blocked) p.uid,
  };

  void _listen() {
    _messageSub?.cancel();
    _messageSub = _store
        .messages(widget.id, limit: _limit)
        .listen(
          (list) {
            if (!mounted) return;
            final fresh = list.length != _messages.length;
            setState(() {
              _messages = list;
              _loadingOlder = false;
            });
            _olderDone?.complete();
            _olderDone = null;
            unawaited(_store.loadPeople({for (final m in list) m.uid}));
            if (fresh) unawaited(_store.markRead(widget.id));
          },
          onError: (Object _) {
            _olderDone?.complete();
            _olderDone = null;
          },
        );
  }

  /// 인용을 눌렀을 때: 원래 메시지 [id]가 보이는 곳으로 올라가고 잠깐 밝게 보여 줍니다.
  /// 아직 안 불러온 오래된 글이면 50개씩 더 불러오며 찾고, 그래도 없으면(한도를 넘었거나 내가 들어오기
  /// 전의 글) 입력칸 위에 알립니다.
  Future<void> _jumpTo(String id) async {
    if (_jumping) return;
    _jumping = true;
    _notices.clear('send');
    try {
      var loads = 0;
      while (!_messages.any((m) => m.id == id)) {
        // 불러온 수가 한도보다 적으면 더 오래된 글이 없는 것입니다.
        if (_messages.length < _limit || loads >= _maxJumpLoads) {
          _notices.show('send', '원래 메시지를 찾지 못했어요');
          return;
        }
        loads += 1;
        final done = _olderDone ??= Completer<void>();
        _loadOlder();
        await done.future.timeout(const Duration(seconds: 8), onTimeout: () {});
        if (!mounted) return;
      }
      // 원래 글은 답장보다 먼저 쓴 글이라 늘 위쪽에 있습니다. 그 줄이 그려질 때까지 화면 높이만큼씩 올라갑니다.
      for (var step = 0; step < 400; step++) {
        final target = _keys[id]?.currentContext;
        if (target != null && target.mounted) {
          await Scrollable.ensureVisible(
            target,
            alignment: 0.5,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut,
          );
          if (!mounted) return;
          _flashTimer?.cancel();
          setState(() => _flashId = id);
          _flashTimer = Timer(const Duration(milliseconds: 1200), () {
            if (mounted) setState(() => _flashId = null);
          });
          return;
        }
        if (!_scroll.hasClients) break;
        final pos = _scroll.position;
        if (pos.pixels >= pos.maxScrollExtent) break;
        _scroll.jumpTo(
          math.min(
            pos.pixels + pos.viewportDimension * 0.8,
            pos.maxScrollExtent,
          ),
        );
        await WidgetsBinding.instance.endOfFrame;
        if (!mounted) return;
      }
      _notices.show('send', '원래 메시지를 찾지 못했어요');
    } finally {
      _jumping = false;
    }
  }

  /// 맨 위까지 올리면 저절로 50개씩 더 불러옵니다(2026-12-11, 예전에는 '이전 메시지 보기' 버튼).
  void _loadOlder() {
    if (!mounted || _loadingOlder) return;
    setState(() {
      _loadingOlder = true;
      _limit += CrewRoomPage.pageSize;
    });
    _listen();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
    if (_route case final route?) CrewRoomPage._openRoutes[widget.id] = route;
  }

  /// 이 채팅방 화면(결과 화면의 '완료'가 돌아올 곳).
  Route<dynamic>? _route;

  @override
  void dispose() {
    if (CrewRoomPage._openRoutes[widget.id] == _route) {
      CrewRoomPage._openRoutes.remove(widget.id);
    }
    _store.closedRoom(widget.id);
    widget.friends.removeListener(_onFriends);
    _crewSub?.cancel();
    _messageSub?.cancel();
    _text.dispose();
    _focus.dispose();
    _scroll.dispose();
    _flashTimer?.cancel();
    _notices.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _text.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    _notices.clear('send');
    try {
      await _store.send(widget.id, text, replyTo: _replyTo);
      _text.clear();
      _replyTo = null;
    } on FriendException catch (e) {
      // 쓴 글은 지우지 않고 남겨 다시 보낼 수 있게 합니다.
      if (mounted) _notices.show('send', e.message);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  /// 말풍선·카드를 길게 눌렀을 때: 답장하기 · 신고하기 · 차단하기.
  /// 내 메시지는 답장만, 차단한 사람의 메시지는 신고만 보입니다.
  Future<void> _openMenu(CrewMessage m) async {
    final mine = m.uid == _store.me?.uid;
    final blocked = _blockedIds.contains(m.uid);
    final person =
        _store.person(m.uid) ??
        PublicProfile(uid: m.uid, name: _store.nameOf(m.uid), id: '');
    final action = await showFriendSheet<_MessageAction>(
      context,
      (_) => _MessageMenuSheet(
        person: person,
        text: blocked ? _hiddenText : m.text,
        canReply: !blocked,
        canReport: !mine,
        canBlock: !mine && !blocked,
      ),
    );
    if (!mounted || action == null) return;
    switch (action) {
      case _MessageAction.reply:
        setState(() => _replyTo = m);
        _focus.requestFocus();
      case _MessageAction.report:
        // 친구 목록과 같은 신고 화면. 어느 메시지인지 알 수 있게 크루·메시지 번호와 글을 함께 보냅니다.
        final thenBlock = await Navigator.of(context).push(
          MaterialPageRoute<bool>(
            builder: (_) => ReportPage(
              person: person,
              onSubmit: (reason, detail) => widget.friends.report(
                person,
                reason,
                detail: detail,
                crewId: widget.id,
                messageId: m.id,
                messageText: m.text,
              ),
            ),
          ),
        );
        if (thenBlock == true && mounted) await _block(person);
      case _MessageAction.block:
        await _block(person);
    }
  }

  /// 차단 확인 창(친구 쪽과 같은 것)을 띄우고 차단합니다. 안 되면 입력칸 위에 이유를 보여 줍니다.
  Future<void> _block(PublicProfile person) async {
    final ok = await showFriendSheet<bool>(
      context,
      (_) => BlockConfirmSheet(person: person),
    );
    if (ok != true || !mounted) return;
    _notices.clear('send');
    try {
      await widget.friends.block(person);
      // 차단한 사람에게 쓰던 답장은 거둡니다.
      if (mounted && _replyTo?.uid == person.uid) {
        setState(() => _replyTo = null);
      }
    } on FriendException catch (e) {
      if (mounted) _notices.show('send', e.message);
    }
  }

  /// 17-9 제목 정하기 창을 띄우고, 만들면 바로 대기실을 엽니다.
  Future<void> _openRunTitle() async {
    final id = await showCrewRunTitleSheet(
      context,
      crewId: widget.id,
      store: widget.store,
    );
    if (id == null || !mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CrewLobbyPage(
          crewId: widget.id,
          runId: id,
          friends: widget.friends,
          store: widget.store,
        ),
      ),
    );
  }

  void _openLobby(String runId) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => CrewLobbyPage(
        crewId: widget.id,
        runId: runId,
        friends: widget.friends,
        store: widget.store,
      ),
    ),
  );

  /// 크루를 나간 뒤 채팅방만 닫습니다. 나가자마자 서버 소식으로 서랍이 먼저 사라질 수 있어서,
  /// 몇 번 닫는 대신 이 화면을 콕 집어 닫습니다(아래 화면까지 닫혀 검은 화면이 되지 않게).
  void _closeRoom() {
    final route = ModalRoute.of(context);
    if (route != null && route.isActive) {
      Navigator.of(context).removeRoute(route);
    }
  }

  /// 내보내졌다는 안내. 확인을 눌러야 닫히고, 닫으면 채팅방도 닫혀 크루 목록으로 돌아갑니다.
  Future<void> _showKicked() async {
    final name = _name;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => PopScope(
        canPop: false,
        child: AlertDialog(
          backgroundColor: AppColors.pick(
            const Color(0xFF171818),
            AppColors.background,
          ),
          title: const Text('강제퇴장됐어요'),
          content: Text(
            name == null
                ? '크루장이 크루에서 내보냈어요.\n다시 들어오려면 초대를 받아야 해요.'
                : "크루장이 '$name' 크루에서 내보냈어요.\n다시 들어오려면 초대를 받아야 해요.",
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('확인'),
            ),
          ],
        ),
      ),
    );
    if (mounted) _closeRoom();
  }

  /// 참여·팀 끝내기를 보내는 중인 모집. 카드 버튼을 '들어가는 중'으로 바꾸고 다시 누르지 못하게 합니다.
  final Set<String> _joining = {}, _ending = {};

  Future<void> _join(CrewRun run) async {
    if (!_joining.add(run.id)) return;
    setState(() {});
    _notices.clear('run:${run.id}');
    try {
      await _store.joinRun(run);
      if (mounted) _openLobby(run.id);
    } on FriendException catch (e) {
      if (mounted) _notices.show('run:${run.id}', e.message);
    } finally {
      _joining.remove(run.id);
      if (mounted) setState(() {});
    }
  }

  /// 채팅방 카드의 '팀 끝내기'(B안). 결과 화면과 같은 확인 창을 띄우고, 안 되면 카드 바로 아래에 이유를 보여 줍니다.
  Future<void> _endTeam(CrewRun run) async {
    final me = _store.me?.uid;
    final running = run.stillRunning.where((m) => m != me).length;
    if (!await confirmEndTeam(context, running) || !mounted) return;
    if (!_ending.add(run.id)) return;
    setState(() {});
    _notices.clear('run:${run.id}');
    try {
      await _store.endTeam(run.crewId, run.id);
    } on FriendException catch (e) {
      if (mounted) _notices.show('run:${run.id}', e.message);
    } finally {
      _ending.remove(run.id);
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final crew = _crew;
    // 대기실·러닝 화면이 위에 있으면 닫지 않고, 채팅방으로 돌아왔을 때 안내합니다.
    if (_kicked && !_kickShown && (ModalRoute.of(context)?.isCurrent ?? true)) {
      _kickShown = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_showKicked());
      });
    }
    return Scaffold(
      key: _scaffold,
      backgroundColor: AppColors.background,
      // 17-8: 크루 이름(16 굵게)과 인원(13, 회색), 아래 구분선.
      appBar: friendAppBar(
        context,
        crew?.name ?? '크루',
        backTooltip: '크루 목록으로',
        titleWidget: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Flexible(
              child: Text(
                crew?.name ?? '크루',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.24,
                  height: 1,
                ),
              ),
            ),
            if (crew != null) ...[
              const SizedBox(width: 6),
              Text(
                '${crew.members.length}',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  height: 1,
                  color: AppColors.textTertiary,
                ),
              ),
            ],
          ],
        ),
        actions: [
          if (crew != null && !_gone)
            FriendIconButton(
              icon: FriendIconKind.menu,
              tooltip: '채팅방 메뉴',
              onPressed: () => _scaffold.currentState?.openEndDrawer(),
            )
          else
            const SizedBox(width: 44),
        ],
      ),
      endDrawer: crew == null || _gone
          ? null
          : CrewInfoDrawer(
              crew: crew,
              friends: widget.friends,
              store: widget.store,
              onLeft: _closeRoom,
            ),
      body: SafeArea(
        top: false,
        child: _gone
            ? _goneNote()
            : Column(
                children: [
                  Expanded(child: _list()),
                  NoticeSlot(
                    notices: _notices,
                    id: 'send',
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                  ),
                  if (_replyTo case final to?)
                    _ReplyBar(
                      name: _store.nameOf(to.uid),
                      text: to.text,
                      onCancel: () => setState(() => _replyTo = null),
                    ),
                  _composer(),
                ],
              ),
      ),
    );
  }

  Widget _goneNote() => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Text(
        '이 크루에 더 이상 들어갈 수 없어요',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 15, color: AppColors.textSecondary),
      ),
    ),
  );

  /// 말한 사람의 작은 프로필 사진. 내 것은 이 폰의 사진을 먼저 씁니다(방금 바꾼 사진이 바로 보이게).
  Uint8List? _photoOf(String uid, String? me) {
    final server = _store.person(uid)?.photo;
    return uid == me ? _store.me?.photo ?? server : server;
  }

  Widget _list() {
    final me = _store.me?.uid;
    final blocked = _blockedIds;
    final items = <Widget>[];
    DateTime? lastDay;
    for (final m in _messages) {
      final at = m.createdAt ?? _store.now;
      final day = DateTime(at.year, at.month, at.day);
      if (lastDay != day) {
        items.add(_DayLine(day: day));
        lastDay = day;
      }
      // 모집 카드(run)와, 끝난 모집을 공유한 카드(share)는 같은 카드를 씁니다. 공유 카드는 끝난
      // 모집이라 시안 E 카드로 보입니다(2026-12-05).
      // 차단한 사람이 공유한 카드는 글처럼 가립니다(아래 글자 풍선으로).
      if ((m.kind == CrewMessageKind.run || m.kind == CrewMessageKind.share) &&
          m.runId != null &&
          !(m.kind == CrewMessageKind.share && blocked.contains(m.uid))) {
        // 17-10: 연 사람의 말풍선 자리에 카드가 붙습니다. 참여하지 못하면 카드 바로 아래에 이유가 보입니다.
        items.add(
          Column(
            key: _keyOf(m.id),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Sender(
                mine: m.uid == me,
                name: _store.nameOf(m.uid),
                initial: _store.person(m.uid)?.initial ?? '·',
                photo: _photoOf(m.uid, me),
                at: at,
                onLongPress: () => _openMenu(m),
                child: CrewRunCard(
                  crewId: widget.id,
                  runId: m.runId!,
                  title: m.text,
                  at: at,
                  store: _store,
                  onJoin: _join,
                  joining: _joining.contains(m.runId),
                  onEndTeam: _endTeam,
                  ending: _ending.contains(m.runId),
                  onOpen: (run) => _openLobby(run.id),
                  // 17-6 함께 달린 기록(팀원별 경로·기록).
                  onRecord: (run) => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => CrewTeamResultPage(
                        crewId: widget.id,
                        runId: run.id,
                        crewName: _name,
                        store: widget.store,
                      ),
                    ),
                  ),
                  mine: m.uid == me,
                  opening: m.kind == CrewMessageKind.run,
                ),
              ),
              NoticeSlot(notices: _notices, id: 'run:${m.runId}'),
            ],
          ),
        );
        continue;
      }
      items.add(
        // 모집 번호가 없는 공유(예전 앱)는 글로 보입니다.
        m.kind == CrewMessageKind.text || m.kind == CrewMessageKind.share
            ? _Sender(
                key: _keyOf(m.id),
                mine: m.uid == me,
                name: _store.nameOf(m.uid),
                initial: _store.person(m.uid)?.initial ?? '·',
                photo: _photoOf(m.uid, me),
                at: at,
                onLongPress: () => _openMenu(m),
                child: _BubbleText(
                  text: blocked.contains(m.uid) ? _hiddenText : m.text,
                  mine: m.uid == me,
                  hidden: blocked.contains(m.uid),
                  flash: m.id == _flashId,
                  // 인용을 누르면 원래 메시지로 올라갑니다.
                  onReplyTap: m.reply == null
                      ? null
                      : () => _jumpTo(m.reply!.id),
                  // 답장이면 원래 글을 위에 작게 붙입니다. 차단한 사람의 글은 인용도 가립니다.
                  replyName: m.reply == null || blocked.contains(m.uid)
                      ? null
                      : _store.nameOf(m.reply!.uid),
                  replyText: m.reply == null
                      ? ''
                      : blocked.contains(m.reply!.uid)
                      ? _hiddenText
                      : m.reply!.text,
                ),
              )
            : _Notice(text: _noticeText(m)),
      );
    }
    final children = [
      // 맨 위 칸: 목록이 이 칸을 그리면(맨 위 근처까지 올리면) 이전 메시지를 더 불러옵니다.
      if (_messages.length >= _limit)
        _OlderLoader(key: ValueKey(_limit), onVisible: _loadOlder),
      ...items,
      if (_messages.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 40),
          child: Text(
            '첫 메시지를 보내보세요',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textTertiary),
          ),
        ),
    ];
    // 새 메시지가 아래에 오도록 거꾸로 쌓고, 처음에는 맨 아래를 보여 줍니다. 줄 사이는 시안대로 14.
    return ListView.separated(
      controller: _scroll,
      reverse: true,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      itemCount: children.length,
      separatorBuilder: (_, _) => const SizedBox(height: 14),
      itemBuilder: (_, i) => children[children.length - 1 - i],
    );
  }

  String _noticeText(CrewMessage m) => switch (m.kind) {
    CrewMessageKind.join => '${_store.nameOf(m.uid)} 님이 들어왔어요',
    CrewMessageKind.leave => '${_store.nameOf(m.uid)} 님이 나갔어요',
    CrewMessageKind.kick => '${_store.nameOf(m.target ?? '')} 님을 크루장이 내보냈어요',
    CrewMessageKind.text ||
    CrewMessageKind.run ||
    CrewMessageKind.share => m.text,
  };

  /// 17-8 아래 입력 줄: 주황 '함께 시작', 테두리 입력 칸(높이 44), 둥근 보내기 버튼.
  Widget _composer() => Container(
    padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
    decoration: BoxDecoration(
      color: AppColors.background,
      border: Border(top: BorderSide(color: AppColors.divider)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Semantics(
          button: true,
          label: '함께 시작',
          excludeSemantics: true,
          child: Tooltip(
            message: '함께 시작',
            child: Material(
              color: AppColors.primary,
              shape: const StadiumBorder(),
              child: InkWell(
                customBorder: const StadiumBorder(),
                onTap: _openRunTitle,
                child: const SizedBox(
                  height: 44,
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 14),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        FriendIcon(
                          FriendIconKind.play,
                          size: 16,
                          color: Color(0xFF0B0B0B),
                        ),
                        SizedBox(width: 6),
                        Text(
                          '함께 시작',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.14,
                            height: 1,
                            color: Color(0xFF0B0B0B),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Semantics(
            label: '메시지 입력',
            child: TextField(
              controller: _text,
              focusNode: _focus,
              minLines: 1,
              maxLines: 4,
              maxLength: CrewMessage.maxText,
              buildCounter: (
                _, {
                required currentLength,
                required isFocused,
                maxLength,
              }) => null,
              textInputAction: TextInputAction.newline,
              onChanged: (_) => setState(() {}),
              cursorColor: AppColors.textPrimary,
              style: const TextStyle(fontSize: 15, letterSpacing: -0.15),
              decoration: InputDecoration(
                hintText: '메시지 입력',
                hintStyle: TextStyle(color: AppColors.textTertiary),
                isDense: true,
                constraints: const BoxConstraints(minHeight: 44),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(22),
                  borderSide: BorderSide(color: AppColors.borderDefault),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(22),
                  borderSide: BorderSide(color: AppColors.textPrimary),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        // 보낸 뒤 이어서 칠 수 있게, 보내기 버튼은 입력칸의 일부로 봐서 키보드를 내리지 않습니다.
        TextFieldTapRegion(
          child: Tooltip(
            message: '보내기',
            child: Material(
              color: AppColors.card,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: _text.text.trim().isEmpty || _sending ? null : _send,
                child: SizedBox.square(
                  dimension: 44,
                  child: Center(
                    child: FriendIcon(
                      FriendIconKind.send,
                      size: 20,
                      color: _text.text.trim().isEmpty
                          ? AppColors.textTertiary
                          : AppColors.textPrimary,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

/// 날짜 줄: '10월 24일 토요일'(둥근 회색 칩).
class _DayLine extends StatelessWidget {
  const _DayLine({required this.day});

  final DateTime day;

  @override
  Widget build(BuildContext context) {
    const weekdays = ['월', '화', '수', '목', '금', '토', '일'];
    return Center(
      child: Container(
        height: 26,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          '${day.month}월 ${day.day}일 ${weekdays[day.weekday - 1]}요일',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            height: 1,
            color: AppColors.textTertiary,
          ),
        ),
      ),
    );
  }
}

/// 들어옴·나감·내보냄 안내.
class _Notice extends StatelessWidget {
  const _Notice({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Center(
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        height: 1.4,
        letterSpacing: -0.06,
        color: AppColors.textTertiary,
      ),
    ),
  );
}

/// 17-8 한 사람의 말: 다른 사람은 왼쪽에 얼굴(36)·이름과 함께, 내 것은 오른쪽에 얼굴(36)과 함께. 시각은 풍선 옆 아래에 붙습니다.
/// 글자 풍선과 함께 달리기 카드가 같이 씁니다.
class _Sender extends StatelessWidget {
  const _Sender({
    super.key,
    required this.mine,
    required this.name,
    required this.initial,
    this.photo,
    required this.at,
    this.onLongPress,
    required this.child,
  });

  final bool mine;
  final String name, initial;
  final Uint8List? photo;
  final DateTime at;

  /// 풍선·카드를 길게 눌렀을 때(답장·신고·차단 창).
  final VoidCallback? onLongPress;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final child = onLongPress == null
        ? this.child
        : GestureDetector(onLongPress: onLongPress, child: this.child);
    final time = Text(
      clockText(at),
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w500,
        height: 1,
        color: AppColors.textTertiary,
      ),
    );
    final avatar = FriendAvatar(initial: initial, photo: photo, size: 36);
    if (mine) {
      // 내 말은 오른쪽에, 내 얼굴(36)은 풍선 오른쪽 위에 붙습니다(이름은 보이지 않음).
      return Row(
        mainAxisAlignment: MainAxisAlignment.end,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Flexible(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                time,
                const SizedBox(width: 6),
                Flexible(child: child),
              ],
            ),
          ),
          const SizedBox(width: 8),
          avatar,
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        avatar,
        const SizedBox(width: 8),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  height: 1,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Flexible(child: child),
                  const SizedBox(width: 6),
                  time,
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// 글자 풍선: 최대 폭 236, 안쪽 여백 10×13. 다른 사람은 회색(왼쪽 위만 4), 나는 흰색(오른쪽 위만 4).
class _BubbleText extends StatelessWidget {
  const _BubbleText({
    required this.text,
    required this.mine,
    this.hidden = false,
    this.replyName,
    this.replyText = '',
    this.flash = false,
    this.onReplyTap,
  });

  final String text;
  final bool mine;

  /// 차단한 사람의 메시지라 가린 글이면 true(흐린 기울임 글씨).
  final bool hidden;

  /// 답장이면 원래 글을 쓴 사람과 그 글 앞부분. 풍선 안 위쪽에 작게 붙습니다.
  final String? replyName;
  final String replyText;

  /// 인용을 눌러 방금 찾아온 메시지면 true. 잠깐 밝게 보입니다.
  final bool flash;

  /// 인용 부분을 눌렀을 때(원래 메시지로 이동).
  final VoidCallback? onReplyTap;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 236),
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
      decoration: BoxDecoration(
        // 내 말풍선도 다른 사람 말풍선과 같은 색입니다(2026-12-03). 내 말은 오른쪽에 붙어 구분됩니다.
        // 방금 찾아온 메시지는 글자색을 조금 섞어 잠깐 밝게(라이트에서는 어둡게) 보입니다.
        color: flash
            ? Color.alphaBlend(
                AppColors.textPrimary.withValues(alpha: 0.14),
                AppColors.card,
              )
            : AppColors.card,
        borderRadius: mine
            ? const BorderRadius.only(
                topLeft: Radius.circular(16),
                topRight: Radius.circular(4),
                bottomLeft: Radius.circular(16),
                bottomRight: Radius.circular(16),
              )
            : const BorderRadius.only(
                topLeft: Radius.circular(4),
                topRight: Radius.circular(16),
                bottomLeft: Radius.circular(16),
                bottomRight: Radius.circular(16),
              ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (replyName case final name?) ...[
            // 인용: 왼쪽 세로줄, 닉네임과 원래 글 한 줄(넘치면 '…'). 누르면 원래 메시지로 올라갑니다.
            Semantics(
              button: onReplyTap != null,
              hint: onReplyTap == null ? null : '원래 메시지로 이동',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onReplyTap,
                child: _quote(name),
              ),
            ),
            const SizedBox(height: 8),
          ],
          Text(
            text,
            style: TextStyle(
              fontSize: 15,
              height: 1.4,
              letterSpacing: -0.15,
              fontStyle: hidden ? FontStyle.italic : null,
              color: hidden ? AppColors.textTertiary : AppColors.textPrimary,
            ),
          ),
        ],
      ),
    ),
  );

  Widget _quote(String name) => Container(
    padding: const EdgeInsets.only(left: 8),
    decoration: BoxDecoration(
      border: Border(left: BorderSide(color: AppColors.textTertiary, width: 2)),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$name 님에게 답장',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            height: 1.3,
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          replyText,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 13,
            height: 1.3,
            letterSpacing: -0.13,
            color: AppColors.textTertiary,
          ),
        ),
      ],
    ),
  );
}

/// 입력칸 위 답장 띠: '○○ 님에게 답장'과 원래 글 한 줄, 오른쪽 ✕로 취소.
class _ReplyBar extends StatelessWidget {
  const _ReplyBar({
    required this.name,
    required this.text,
    required this.onCancel,
  });

  final String name, text;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(16, 6, 4, 6),
    decoration: BoxDecoration(
      color: AppColors.background,
      border: Border(top: BorderSide(color: AppColors.divider)),
    ),
    child: Row(
      children: [
        FriendIcon(
          FriendIconKind.reply,
          size: 18,
          color: AppColors.textSecondary,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$name 님에게 답장',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  height: 1.3,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.3,
                  letterSpacing: -0.13,
                  color: AppColors.textTertiary,
                ),
              ),
            ],
          ),
        ),
        // 취소해도 키보드는 내리지 않습니다(입력칸의 일부로 봄).
        TextFieldTapRegion(
          child: FriendIconButton(
            icon: FriendIconKind.close,
            tooltip: '답장 취소',
            onPressed: onCancel,
          ),
        ),
      ],
    ),
  );
}

/// 말풍선을 길게 누르면 뜨는 창: 쓴 사람·글 한 줄, 답장하기 · 신고하기 · 차단하기, 닫기.
/// 친구 쪽 더보기 창(17-16)과 같은 모양입니다.
class _MessageMenuSheet extends StatelessWidget {
  const _MessageMenuSheet({
    required this.person,
    required this.text,
    required this.canReply,
    required this.canReport,
    required this.canBlock,
  });

  final PublicProfile person;
  final String text;
  final bool canReply, canReport, canBlock;

  @override
  Widget build(BuildContext context) => FriendSheetFrame(
    children: [
      const SizedBox(height: 22),
      Row(
        children: [
          FriendAvatar(initial: person.initial, photo: person.photo),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  person.name,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    height: 1,
                    letterSpacing: -0.255,
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    height: 1.2,
                    color: AppColors.textTertiary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      const SizedBox(height: 14),
      if (canReply)
        FriendMenuItem(
          icon: FriendIconKind.reply,
          title: '답장하기',
          subtitle: '이 메시지에 답장을 써요',
          onTap: () => Navigator.pop(context, _MessageAction.reply),
        ),
      if (canReport)
        FriendMenuItem(
          icon: FriendIconKind.report,
          title: '신고하기',
          subtitle: '부적절한 메시지나 행동을 알려주세요',
          onTap: () => Navigator.pop(context, _MessageAction.report),
        ),
      if (canBlock)
        FriendMenuItem(
          icon: FriendIconKind.block,
          title: '차단하기',
          subtitle: '이 사람의 메시지가 보이지 않게 해요',
          onTap: () => Navigator.pop(context, _MessageAction.block),
        ),
      const SizedBox(height: 14),
      FriendSheetButton(
        label: '닫기',
        height: 56,
        onPressed: () => Navigator.pop(context),
      ),
    ],
  );
}

/// 채팅방 맨 위의 작은 로딩 표시. 처음 그려질 때(맨 위 근처까지 올렸을 때) [onVisible]을 한 번 부릅니다.
class _OlderLoader extends StatefulWidget {
  const _OlderLoader({super.key, required this.onVisible});

  final VoidCallback onVisible;

  @override
  State<_OlderLoader> createState() => _OlderLoaderState();
}

class _OlderLoaderState extends State<_OlderLoader> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => widget.onVisible());
  }

  @override
  Widget build(BuildContext context) => Center(
    child: SizedBox(
      width: 20,
      height: 20,
      child: CircularProgressIndicator(
        strokeWidth: 2,
        color: AppColors.textTertiary,
      ),
    ),
  );
}
