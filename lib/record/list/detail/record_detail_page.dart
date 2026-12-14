import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../design_system/app_colors.dart';

import '../../../design_system/app_text_styles.dart';
import '../../../design_system/inline_notice.dart';
import '../../models/running_record.dart';
import '../../../common/run_format.dart';
import '../../record_style.dart';
import '../../widgets/record_route_map.dart';
export '../../models/running_record.dart';

/// 기록 삭제 전 확인 창. 목록 스와이프와 상세 메뉴가 함께 씁니다.
/// [count]가 2 이상이면 선택한 기록 여러 개를 지울지 묻습니다.
Future<bool> confirmRecordDelete(BuildContext context, {int count = 1}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.pick(
          const Color(0xFF171818),
          AppColors.background,
        ),
        title: const Text('기록 삭제'),
        content: Text(
          count > 1
              ? '선택한 러닝 기록 $count개를 삭제할까요?\n삭제한 기록은 되돌릴 수 없어요.'
              : '이 러닝 기록을 삭제할까요?\n삭제한 기록은 되돌릴 수 없어요.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('취소'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: recordDelete),
            child: const Text('삭제'),
          ),
        ],
      ),
    ) ??
    false;

class RecordDetailPage extends StatefulWidget {
  const RecordDetailPage({
    super.key,
    this.record,
    this.onMemoChanged,
    this.onSaveMemo,
    this.onDelete,
  });
  final Future<void> Function(String)? onSaveMemo;

  /// 메뉴의 '기록 삭제'. 없으면 메뉴에 표시하지 않습니다.
  final Future<void> Function()? onDelete;
  final RunningRecord? record;

  /// 저장소 연결 시 메모 변경 내용을 영속화하는 콜백.
  final ValueChanged<String>? onMemoChanged;
  @override
  State<RecordDetailPage> createState() => _RecordDetailPageState();
}

class _RecordDetailPageState extends State<RecordDetailPage> {
  RunningRecord get record => widget.record!;
  late String memo = widget.record?.memo ?? '';

  /// 안 되면 누른 곳 바로 아래에 빨간 글씨로 알립니다.
  /// 자리: 'top' 오른쪽 위 메뉴(⋮)가 있는 제목 줄 아래, 'memo' 메모 칸 아래.
  final _notices = Notices();

  @override
  void dispose() {
    _notices.dispose();
    super.dispose();
  }

  /// [at]은 누른 곳('top' 위쪽 메뉴, 'memo' 메모 칸)입니다.
  Future<void> _editMemo({String at = 'memo'}) async {
    final controller = TextEditingController(text: memo);
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.pick(
          const Color(0xFF171818),
          AppColors.background,
        ),
        title: const Text('메모'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 5,
          maxLength: 500,
          decoration: const InputDecoration(hintText: '오늘의 러닝을 기록해보세요'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('취소'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('저장'),
          ),
        ],
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 300));
    controller.dispose();
    if (result != null && mounted) {
      try {
        await widget.onSaveMemo?.call(result);
        if (!mounted) return;
        setState(() => memo = result);
        widget.onMemoChanged?.call(result);
      } catch (_) {
        if (mounted) _notices.show(at, '메모를 저장하지 못했어요. 다시 시도해주세요');
      }
    }
  }

  /// 지도 위쪽 제목 줄: 뒤로, '기록 상세', 메뉴(메모 수정·기록 삭제).
  Widget _titleRow() => Row(
    children: [
      _mapButton(Icons.chevron_left, () => Navigator.maybePop(context), '뒤로'),
      Expanded(
        child: Text(
          '기록 상세',
          textAlign: TextAlign.center,
          style: recordText(14, weight: FontWeight.w700),
        ),
      ),
      PopupMenuButton<String>(
        tooltip: '기록 메뉴',
        icon: const Icon(Icons.more_horiz),
        color: AppColors.pick(const Color(0xFF202323), AppColors.background),
        onSelected: (value) =>
            value == 'delete' ? _delete() : _editMemo(at: 'top'),
        itemBuilder: (_) => [
          const PopupMenuItem(value: 'memo', child: Text('메모 수정')),
          if (widget.onDelete != null)
            PopupMenuItem(
              value: 'delete',
              child: Text('기록 삭제', style: TextStyle(color: recordDelete)),
            ),
        ],
      ),
    ],
  );

  Future<void> _delete() async {
    if (!await confirmRecordDelete(context) || !mounted) return;
    try {
      await widget.onDelete!();
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) _notices.show('top', '기록을 삭제하지 못했어요. 다시 시도해주세요');
    }
  }

  void _expandMap() => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => Scaffold(
        backgroundColor: recordBackground,
        appBar: AppBar(
          title: const Text('러닝 경로'),
          backgroundColor: recordBackground,
        ),
        body: RecordRouteMap.basemapEnabled
            ? SizedBox.expand(
                child: RecordRouteMap(
                  record: record,
                  detailed: true,
                  borderRadius: 0,
                  basemap: true,
                  interactive: true,
                ),
              )
            : InteractiveViewer(
                minScale: 1,
                maxScale: 5,
                child: SizedBox.expand(
                  child: RecordRouteMap(
                    record: record,
                    detailed: true,
                    borderRadius: 0,
                  ),
                ),
              ),
      ),
    ),
  );
  Widget _section(String title, {String? trailing}) => Padding(
    padding: const EdgeInsets.only(top: 38, bottom: 20),
    child: Row(
      children: [
        Text(title, style: recordText(14, weight: FontWeight.w700)),
        const SizedBox(width: 12),
        Expanded(child: Divider(color: recordLine)),
        if (trailing != null) ...[
          const SizedBox(width: 12),
          Text(trailing, style: recordText(11, color: recordMuted)),
        ],
      ],
    ),
  );
  Widget _metric(String title, String value, String unit) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: recordText(12, color: recordSecondary)),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text.rich(
            TextSpan(
              children: [
                for (final part in RegExp(
                  r'[0-9.]+|[^0-9.]+',
                ).allMatches(value))
                  TextSpan(
                    text: part.group(0),
                    style: RegExp(r'^[0-9]').hasMatch(part.group(0)!)
                        ? recordNumber(30)
                        : recordText(12, color: recordSecondary),
                  ),
                TextSpan(
                  text: ' $unit',
                  style: recordText(12, color: recordSecondary),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
  Widget _pair(Widget a, Widget b) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: a),
        VerticalDivider(width: 36, color: recordLine),
        Expanded(child: b),
      ],
    ),
  );
  Widget _timeRow(String title, String value) => Container(
    padding: const EdgeInsets.symmetric(vertical: 14),
    decoration: BoxDecoration(
      border: Border(bottom: BorderSide(color: recordLine)),
    ),
    child: Row(
      children: [
        Text(title, style: recordText(12, color: recordSecondary)),
        const Spacer(),
        Text(value, style: recordText(14, weight: FontWeight.w700)),
      ],
    ),
  );
  @override
  Widget build(BuildContext context) {
    if (widget.record == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('기록 상세')),
        body: const Center(child: Text('선택한 러닝 기록이 없어요')),
      );
    }
    final r = record;
    return Scaffold(
      backgroundColor: recordBackground,
      body: SingleChildScrollView(
        child: Column(
          children: [
            SizedBox(
              height: 405,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  RecordRouteMap(
                    record: r,
                    detailed: true,
                    borderRadius: 0,
                    basemap: true,
                  ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.center,
                        colors: [
                          AppColors.pick(
                            const Color(0xB3000000),
                            const Color(0xB3FFFFFF),
                          ),
                          AppColors.pick(
                            Colors.transparent,
                            const Color(0x00FFFFFF),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SafeArea(
                    bottom: false,
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _titleRow(),
                            // 메뉴로 한 일이 안 되면 제목 줄 바로 아래(메뉴 쪽)에 보여 줍니다.
                            NoticeSlot(
                              notices: _notices,
                              id: 'top',
                              textAlign: TextAlign.end,
                              padding: const EdgeInsets.fromLTRB(0, 4, 6, 0),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    right: 16,
                    bottom: 16,
                    child: TextButton.icon(
                      onPressed: _expandMap,
                      style: TextButton.styleFrom(
                        backgroundColor: recordBackground,
                        foregroundColor: AppColors.textPrimary,
                      ),
                      icon: const Icon(Icons.open_in_full, size: 13),
                      label: const Text(
                        '경로 크게 보기',
                        style: TextStyle(fontSize: 11),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 28, 24, 30),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${r.startedAt.year}년 ${r.dateLabel}',
                        style: recordText(22, weight: FontWeight.w800),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${clockText(r.startedAt)} - ${clockText(r.endedAt)}',
                        style: recordText(12, color: recordSecondary),
                      ),
                      if (r.crewName case final crew?) ...[
                        const SizedBox(height: 6),
                        Text(
                          '$crew 크루',
                          style: recordText(12, color: recordOrangeText),
                        ),
                      ],
                      const SizedBox(height: 18),
                      Text(
                        '${r.durationLabel} 동안 ${r.distanceKm.toStringAsFixed(2)} km를 달렸어요.',
                        style: recordText(
                          15,
                          weight: FontWeight.w600,
                        ).copyWith(height: 1.7),
                      ),
                      const SizedBox(height: 26),
                      _endpoint(
                        '출발',
                        r.startPlace,
                        clockText(r.startedAt),
                        Icons.play_arrow,
                      ),
                      Container(
                        margin: const EdgeInsets.only(left: 10),
                        padding: const EdgeInsets.fromLTRB(24, 12, 0, 12),
                        decoration: BoxDecoration(
                          border: Border(
                            left: BorderSide(color: recordOrange, width: 2),
                          ),
                        ),
                        child: Text(
                          '${r.distanceKm.toStringAsFixed(2)} km · ${r.durationLabel} 동안 달린 길',
                          style: recordText(11, color: recordMuted),
                        ),
                      ),
                      _endpoint(
                        '도착',
                        r.endPlace,
                        clockText(r.endedAt),
                        Icons.stop,
                      ),
                      const SizedBox(height: 34),
                      Divider(color: recordLine),
                      const SizedBox(height: 14),
                      Text(
                        '총 거리',
                        style: recordText(12, color: recordSecondary),
                      ),
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: r.distanceKm.toStringAsFixed(2),
                              style: recordNumber(80),
                            ),
                            TextSpan(
                              text: ' km',
                              style: recordText(20, color: recordSecondary),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      Divider(height: 1, color: recordLine),
                      _pair(
                        _metric(
                          '운동 시간',
                          '${r.movingSeconds ~/ 60}분 ${(r.movingSeconds % 60).toString().padLeft(2, '0')}',
                          '초',
                        ),
                        _metric('평균 페이스', r.paceLabel, '/km'),
                      ),
                      Divider(height: 1, color: recordLine),
                      _pair(
                        _metric(
                          '평균 속도',
                          r.averageSpeed.toStringAsFixed(1),
                          'km/h',
                        ),
                        _metric(
                          '최고 속도',
                          r.speeds.isEmpty
                              ? '—'
                              : r.maxSpeed.toStringAsFixed(1),
                          'km/h',
                        ),
                      ),
                      Divider(height: 1, color: recordLine),
                      _pair(
                        _metric(
                          '최고 페이스',
                          r.maxSpeed > 0
                              ? '${(3600 / r.maxSpeed).round() ~/ 60}분 ${(3600 / r.maxSpeed).round() % 60}초'
                              : '—',
                          '/km',
                        ),
                        _metric('소모 칼로리', '${r.calories}', 'kcal'),
                      ),
                      _section(
                        '시간',
                        trailing:
                            '전체 ${durationWords(r.movingSeconds + r.pauseSeconds)}',
                      ),
                      LinearProgressIndicator(
                        value: r.movingSeconds + r.pauseSeconds == 0
                            ? 0
                            : r.movingSeconds /
                                  (r.movingSeconds + r.pauseSeconds),
                        minHeight: 10,
                        color: AppColors.textPrimary,
                        backgroundColor: AppColors.pick(
                          const Color(0xFF37424A),
                          AppColors.divider,
                        ),
                      ),
                      _pair(
                        _metric(
                          '■  이동 시간',
                          '${r.movingSeconds ~/ 60}분 ${r.movingSeconds % 60}',
                          '초',
                        ),
                        _metric(
                          '■  일시정지 시간',
                          '${r.pauseSeconds ~/ 60}분 ${r.pauseSeconds % 60}',
                          '초',
                        ),
                      ),
                      _timeRow('시작 시간', clockText(r.startedAt)),
                      _timeRow('종료 시간', clockText(r.endedAt)),
                      _section(
                        '속도',
                        trailing:
                            '평균 ${r.averageSpeed.toStringAsFixed(1)} km/h · 점선',
                      ),
                      SizedBox(
                        height: 170,
                        width: double.infinity,
                        child: CustomPaint(painter: _SpeedPainter(r)),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'ⓟ  일시정지한 지점',
                        style: recordText(11, color: recordMuted),
                      ),
                      _section('구간 기록', trailing: '1 km 페이스'),
                      if (r.splitSeconds.isEmpty)
                        Text(
                          '구간 기록이 없어요',
                          style: recordText(13, color: recordMuted),
                        )
                      else
                        ..._splits(r),
                      const SizedBox(height: 14),
                      Text(
                        '선이 길수록 빠르게 달린 구간이에요',
                        style: recordText(11, color: recordMuted),
                      ),
                      _section('소모 칼로리'),
                      if (r.weightKg != null)
                        Text(
                          '체중 ${r.weightKg!.toStringAsFixed(0)}kg 기준 추정치',
                          style: recordText(11, color: recordMuted),
                        ),
                      Row(
                        children: [
                          Expanded(
                            child: Text.rich(
                              TextSpan(
                                children: [
                                  TextSpan(
                                    text: '${r.calories}',
                                    style: recordNumber(54),
                                  ),
                                  TextSpan(
                                    text: ' kcal',
                                    style: recordText(
                                      16,
                                      color: recordSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          CircleAvatar(
                            backgroundColor: AppColors.pick(
                              const Color(0xFF161818),
                              AppColors.card,
                            ),
                            child: Icon(
                              Icons.rice_bowl_outlined,
                              color: AppColors.textPrimary,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '즉석밥 약 ${r.hetbahnCount.toStringAsFixed(1)}개',
                                style: recordText(15, weight: FontWeight.w700),
                              ),
                              Text(
                                '1개(210g) = 315 kcal',
                                style: recordText(11, color: recordMuted),
                              ),
                            ],
                          ),
                        ],
                      ),
                      Row(
                        children: [
                          Expanded(child: _section('메모')),
                          Padding(
                            padding: const EdgeInsets.only(top: 18, left: 14),
                            child: IconButton(
                              tooltip: '메모 수정',
                              onPressed: _editMemo,
                              icon: Icon(
                                Icons.edit_outlined,
                                size: 17,
                                color: recordSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      InkWell(
                        onTap: _editMemo,
                        borderRadius: BorderRadius.circular(18),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            color: AppColors.pick(
                              const Color(0xFF151616),
                              AppColors.card,
                            ),
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: Text(
                            memo.isEmpty ? '오늘의 러닝을 기록해보세요' : memo,
                            style: recordText(14).copyWith(height: 1.5),
                          ),
                        ),
                      ),
                      NoticeSlot(notices: _notices, id: 'memo'),
                      const SizedBox(height: 42),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _mapButton(IconData icon, VoidCallback onTap, String tooltip) =>
      IconButton(
        onPressed: onTap,
        tooltip: tooltip,
        style: IconButton.styleFrom(backgroundColor: recordBackground),
        icon: Icon(icon),
      );
  Widget _endpoint(String label, String place, String time, IconData icon) =>
      Row(
        children: [
          CircleAvatar(
            radius: 11,
            backgroundColor: AppColors.textPrimary,
            child: Icon(icon, color: recordBackground, size: 15),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: recordText(11, color: recordMuted)),
                const SizedBox(height: 4),
                Text(place, style: recordText(14, weight: FontWeight.w700)),
              ],
            ),
          ),
          Text(time, style: recordText(12, color: recordSecondary)),
        ],
      );
  List<Widget> _splits(RunningRecord r) {
    final fastest = r.splitSeconds.reduce(math.min);
    return [
      for (var i = 0; i < r.splitSeconds.length; i++)
        Container(
          height: 41,
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: recordLine)),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 54,
                child: Text(
                  '${i + 1} km',
                  style: recordText(12, color: recordMuted),
                ),
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, c) => Row(
                    children: [
                      Container(
                        width:
                            (c.maxWidth -
                                (r.splitSeconds[i] == fastest ? 76 : 0)) *
                            (.55 + (400 - r.splitSeconds[i]) / 100).clamp(
                              .35,
                              1,
                            ),
                        height: r.splitSeconds[i] == fastest ? 3 : 2,
                        color: r.splitSeconds[i] == fastest
                            ? recordOrange
                            : recordSecondary,
                      ),
                      if (r.splitSeconds[i] == fastest) ...[
                        const SizedBox(width: 8),
                        Text(
                          '가장 빠른 구간',
                          style: recordText(10, color: recordOrangeText),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 18),
              Text(
                paceText(r.splitSeconds[i]),
                style: recordNumber(
                  17,
                  color: r.splitSeconds[i] == fastest
                      ? recordOrangeText
                      : AppColors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      if (r.distanceKm % 1 > .001)
        _timeRow(
          '마지막 ${(r.distanceKm % 1).toStringAsFixed(2)} km',
          r.paceLabel,
        ),
    ];
  }
}

class _SpeedPainter extends CustomPainter {
  const _SpeedPainter(this.record);
  final RunningRecord record;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTRB(26, 25, size.width - 24, size.height - 28);
    void label(String text, Offset p, {Color? color}) {
      final tp = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontFamily: AppTextStyles.bodyFontFamily,
            fontSize: 10,
            color: color ?? recordMuted,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, p);
    }

    final ceiling = math.max(
      1.0,
      math.max(record.maxSpeed, record.averageSpeed) * 1.2,
    );
    for (final speed in [0.0, ceiling / 2, ceiling]) {
      final y = rect.bottom - speed / ceiling * rect.height;
      canvas.drawLine(
        Offset(rect.left, y),
        Offset(rect.right, y),
        Paint()..color = recordLine,
      );
      label(speed.toStringAsFixed(1), Offset(0, y - 6));
    }
    final averageY = rect.bottom - record.averageSpeed / ceiling * rect.height;
    for (var x = rect.left; x < rect.right; x += 5) {
      canvas.drawLine(
        Offset(x, averageY),
        Offset(x + 2, averageY),
        Paint()..color = recordMuted,
      );
    }
    final points = <Offset>[];
    for (final fraction in record.pauseFractions) {
      final x = rect.left + fraction.clamp(0, 1) * rect.width;
      for (var y = rect.top; y < rect.bottom; y += 5) {
        canvas.drawLine(
          Offset(x, y),
          Offset(x, y + 2),
          Paint()..color = recordMuted,
        );
      }
      canvas.drawCircle(
        Offset(x, rect.top - 12),
        8,
        Paint()
          ..color = recordMuted
          ..style = PaintingStyle.stroke,
      );
      canvas.drawLine(
        Offset(x - 2, rect.top - 15),
        Offset(x - 2, rect.top - 9),
        Paint()
          ..color = recordMuted
          ..strokeWidth = 1.5,
      );
      canvas.drawLine(
        Offset(x + 2, rect.top - 15),
        Offset(x + 2, rect.top - 9),
        Paint()
          ..color = recordMuted
          ..strokeWidth = 1.5,
      );
    }
    for (var i = 0; i < record.speeds.length; i++) {
      points.add(
        Offset(
          rect.left +
              (record.speedDistancesKm.length == record.speeds.length
                      ? record.speedDistancesKm[i] /
                            math.max(.01, record.distanceKm)
                      : i / math.max(1, record.speeds.length - 1)) *
                  rect.width,
          rect.bottom - record.speeds[i] / ceiling * rect.height,
        ),
      );
    }
    canvas.drawPath(
      routePolyline(points),
      Paint()
        ..color = AppColors.textPrimary
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
    if (points.isNotEmpty) {
      final maxIndex = record.speeds.indexOf(record.maxSpeed);
      canvas.drawCircle(points[maxIndex], 4, Paint()..color = recordOrange);
      label(
        '최고 ${record.maxSpeed.toStringAsFixed(1)} km/h',
        Offset(
          (points[maxIndex].dx - 60).clamp(0, math.max(0, size.width - 90)),
          points[maxIndex].dy - 22,
        ),
        color: AppColors.textPrimary,
      );
    }
    for (
      var i = 0;
      i <= record.distanceKm.floor();
      i += math.max(1, (record.distanceKm / 6).ceil())
    ) {
      label(
        '$i',
        Offset(
          rect.left + i / math.max(.01, record.distanceKm) * rect.width,
          rect.bottom + 13,
        ),
      );
    }
    label('km', Offset(size.width - 16, rect.bottom + 13));
  }

  @override
  bool shouldRepaint(covariant _SpeedPainter oldDelegate) =>
      oldDelegate.record != record;
}
