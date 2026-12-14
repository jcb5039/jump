import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:maplibre_gl/maplibre_gl.dart' show LatLng;

import '../../design_system/app_colors.dart';
import '../../map/jump_map.dart'
    show MapMarker, MapMarkerKind, JumpMap, JumpMapController;
import '../../map/map_tokens.dart' show MapZoom, RouteWidth;
import '../data/route_thumbnails.dart';
import '../models/running_record.dart';
import '../record_style.dart';

/// GPS 경로를 종횡비를 유지해 축소합니다. 지도나 API에 의존하지 않습니다.
class MiniRunningRoute extends StatelessWidget {
  const MiniRunningRoute({
    super.key,
    required this.coordinates,
    this.strokeWidth = 1.8,
  });
  final List<RecordCoordinate> coordinates;
  final double strokeWidth;
  @override
  Widget build(BuildContext context) => Semantics(
    label: '러닝 GPS 경로',
    child: CustomPaint(
      painter: _MiniRoutePainter(coordinates, strokeWidth),
      size: Size.infinite,
    ),
  );
}

List<Offset> _project(List<RecordCoordinate> coordinates, Rect bounds) {
  if (coordinates.isEmpty) return [];
  final latitude =
      coordinates.map((p) => p.latitude).reduce((a, b) => a + b) /
      coordinates.length;
  final points = coordinates
      .map(
        (p) => Offset(
          p.longitude * math.cos(latitude * math.pi / 180),
          -p.latitude,
        ),
      )
      .toList();
  final minX = points.map((p) => p.dx).reduce(math.min),
      maxX = points.map((p) => p.dx).reduce(math.max);
  final minY = points.map((p) => p.dy).reduce(math.min),
      maxY = points.map((p) => p.dy).reduce(math.max);
  final scale = math.min(
    bounds.width / math.max(maxX - minX, .00000001),
    bounds.height / math.max(maxY - minY, .00000001),
  );
  return points
      .map(
        (p) =>
            bounds.center +
            Offset(
              (p.dx - (maxX + minX) / 2) * scale,
              (p.dy - (maxY + minY) / 2) * scale,
            ),
      )
      .toList();
}

Path routePolyline(List<Offset> points, [List<RecordCoordinate>? coordinates]) {
  final path = Path();
  if (points.isNotEmpty) {
    path.moveTo(points.first.dx, points.first.dy);
    for (var i = 1; i < points.length; i++) {
      final p = points[i];
      if (coordinates != null && coordinates[i].startsSegment) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
  }
  return path;
}

class _MiniRoutePainter extends CustomPainter {
  const _MiniRoutePainter(this.coordinates, this.strokeWidth);
  final List<RecordCoordinate> coordinates;
  final double strokeWidth;
  @override
  void paint(Canvas canvas, Size size) {
    final points = _project(
      coordinates,
      (Offset.zero & size).deflate(strokeWidth),
    );
    final paint = Paint()
      ..color = recordOrange
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    if (points.length == 1) {
      canvas.drawCircle(
        points.first,
        strokeWidth,
        Paint()..color = recordOrange,
      );
    } else {
      canvas.drawPath(routePolyline(points, coordinates), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _MiniRoutePainter oldDelegate) =>
      oldDelegate.coordinates != coordinates ||
      oldDelegate.strokeWidth != strokeWidth;
}

/// 저장된 GPS 경로 미리보기. [basemap]이면 실제 지도 위에 경로를 그립니다.
class RecordRouteMap extends StatelessWidget {
  const RecordRouteMap({
    super.key,
    required this.record,
    this.detailed = false,
    this.borderRadius = 20,
    this.basemap = false,
    this.interactive = false,
  });
  final RunningRecord record;
  final bool detailed;
  final double borderRadius;

  /// 큰 카드에서만 true. 작은 썸네일은 지도 엔진 없이 경로만 그립니다.
  final bool basemap;
  final bool interactive;

  /// 앱 시작 시 true로 켭니다. 지도 엔진이 없는 위젯 테스트에서는 꺼 둡니다.
  static bool basemapEnabled = false;

  @override
  Widget build(BuildContext context) {
    // 다른 화면이 위에 덮이면 지도 엔진을 내립니다. 지도는 iOS가 따로 그려서,
    // 화면 전환 효과 없이 덮이면 아래 화면의 지도가 새 화면 위에 잔상으로 남을 수 있습니다.
    final covered = !(ModalRoute.isCurrentOf(context) ?? true);
    return Semantics(
      label: '저장된 GPS 경로 미리보기',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: basemap && basemapEnabled && !covered && record.route.isNotEmpty
            ? _RecordBasemap(route: record.route, interactive: interactive)
            : CustomPaint(
                painter: _RecordMapPainter(record.route, detailed),
                size: Size.infinite,
              ),
      ),
    );
  }
}

/// 기록 목록 썸네일. 저장해 둔 지도 사진을 보여 주고, 아직 없거나 만들 수 없으면 경로 그림을 보여 줍니다.
class RecordRouteThumbnail extends StatefulWidget {
  const RecordRouteThumbnail({
    super.key,
    required this.record,
    this.borderRadius = 17,
  });
  final RunningRecord record;
  final double borderRadius;

  @override
  State<RecordRouteThumbnail> createState() => _RecordRouteThumbnailState();
}

class _RecordRouteThumbnailState extends State<RecordRouteThumbnail> {
  Future<File?>? _photo;
  Brightness? _loadedFor;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(RecordRouteThumbnail old) {
    super.didUpdateWidget(old);
    if (old.record.id != widget.record.id) _load();
  }

  void _load() {
    _loadedFor = AppColors.current.brightness;
    // 위젯 테스트처럼 지도 엔진이 없으면 경로 그림만 씁니다.
    _photo = RecordRouteMap.basemapEnabled
        ? RouteThumbnails.instance.get(widget.record)
        : null;
  }

  @override
  Widget build(BuildContext context) {
    // 화면 모드가 바뀌면 그 모드 색의 지도 사진을 씁니다.
    if (_loadedFor != AppColors.current.brightness) _load();
    return _buildPhoto();
  }

  Widget _buildPhoto() => FutureBuilder<File?>(
    future: _photo,
    builder: (context, snapshot) {
      final file = snapshot.data;
      if (file == null) {
        return RecordRouteMap(
          record: widget.record,
          borderRadius: widget.borderRadius,
        );
      }
      return Semantics(
        label: '저장된 GPS 경로 미리보기',
        child: ClipRRect(
          borderRadius: BorderRadius.circular(widget.borderRadius),
          child: Image.file(file, fit: BoxFit.cover, gaplessPlayback: true),
        ),
      );
    },
  );
}

class _RecordBasemap extends StatefulWidget {
  const _RecordBasemap({required this.route, required this.interactive});
  final List<RecordCoordinate> route;
  final bool interactive;

  @override
  State<_RecordBasemap> createState() => _RecordBasemapState();
}

class _RecordBasemapState extends State<_RecordBasemap> {
  final _controller = JumpMapController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final points = [
      for (final p in widget.route) LatLng(p.latitude, p.longitude),
    ];
    // 일시정지 등으로 끊긴 구간은 이어 그리지 않습니다.
    final segments = <List<LatLng>>[];
    for (var i = 0; i < points.length; i++) {
      if (i == 0 || widget.route[i].startsSegment) segments.add([]);
      segments.last.add(points[i]);
    }
    return JumpMap(
      controller: _controller,
      initialCenter: points.first,
      initialZoom: MapZoom.basic,
      interactive: widget.interactive,
      // 러닝 결과 화면의 지도와 같은 경로 표현: 검은 테두리의 주황 선 + 출발·도착 마커.
      routeWidth: RouteWidth.detail,
      route: segments,
      markers: [
        MapMarker(points.first, MapMarkerKind.start),
        if (points.length >= 2) MapMarker(points.last, MapMarkerKind.finish),
      ],
      fitPoints: points,
      fitPadding: const EdgeInsets.all(28),
    );
  }
}

class _RecordMapPainter extends CustomPainter {
  const _RecordMapPainter(this.route, this.detailed);
  final List<RecordCoordinate> route;
  final bool detailed;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.scale(size.width / 342, size.height / 200);
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 342, 200),
      Paint()
        ..color = AppColors.pick(const Color(0xFF1E2633), AppColors.mapLand),
    );
    final physicalBounds = detailed
        ? Rect.fromLTWH(
            size.width * .14,
            size.height * .34,
            size.width * .72,
            size.height * .49,
          )
        : Rect.fromLTWH(
            size.width * .12,
            size.height * .16,
            size.width * .76,
            size.height * .67,
          );
    final points = _project(route, physicalBounds)
        .map((p) => Offset(p.dx * 342 / size.width, p.dy * 200 / size.height))
        .toList();
    for (final style in [
      (9.0, AppColors.pick(const Color(0xFF163429), Colors.white)),
      (5.5, AppColors.pick(const Color(0xFF8A4300), const Color(0xFFFFD2A8))),
      (2.8, recordOrange),
    ]) {
      canvas.drawPath(
        routePolyline(points, route),
        Paint()
          ..color = style.$2
          ..strokeWidth = style.$1
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round,
      );
    }
    if (points.isNotEmpty) {
      for (final point in [points.first, points.last]) {
        canvas.drawCircle(point, 7, Paint()..color = const Color(0xFF18251F));
        canvas.drawCircle(point, 5.3, Paint()..color = Colors.white);
      }
      canvas.drawPath(
        Path()
          ..moveTo(points.first.dx - 1.5, points.first.dy - 3)
          ..lineTo(points.first.dx + 2.5, points.first.dy)
          ..lineTo(points.first.dx - 1.5, points.first.dy + 3)
          ..close(),
        Paint()..color = recordBackground,
      );
      canvas.drawRect(
        Rect.fromCenter(center: points.last, width: 4, height: 4),
        Paint()..color = recordBackground,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _RecordMapPainter oldDelegate) =>
      oldDelegate.route != route || oldDelegate.detailed != detailed;
}
