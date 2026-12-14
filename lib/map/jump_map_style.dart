import 'dart:convert';

import '../design_system/app_colors.dart';
import 'map_tokens.dart';

/// 지도에 올리는 데이터 묶음 이름. 스타일과 지도 화면이 같은 이름을 씁니다.
abstract final class JumpMapSource {
  static const route = 'jump-route';
  static const marker = 'jump-markers';
  static const label = 'jump-labels';
  static const friendRoute = 'jump-friend-route';
  static const friend = 'jump-friends';
  static const friendTail = 'jump-friend-tail';
}

/// 기록 목록 썸네일 지도 사진용 스타일. 작은 칸에서는 글자를 읽을 수 없어 지명·도로명을 뺍니다.
String jumpThumbnailStyle() {
  final style =
      jsonDecode(jumpMapStyle(RouteWidth.preview)) as Map<String, dynamic>;
  style['layers'] = [
    for (final layer in style['layers'] as List)
      if ((layer as Map)['type'] != 'symbol') layer,
  ];
  return jsonEncode(style);
}

String jumpMapStyle(double routeWidth, [double routeOpacity = 1]) {
  const name = [
    'coalesce',
    ['get', 'name:ko'],
    ['get', 'name'],
  ];
  const bold = ['Noto Sans Bold'];
  const regular = ['Noto Sans Regular'];
  const notTunnel = [
    '!=',
    ['get', 'brunnel'],
    'tunnel',
  ];

  // 가이드 두께는 '상세 확대' 기준. 덜 확대하면 가늘게, 더 확대하면 굵게.
  List<Object> width(double w) => [
    'interpolate', ['exponential', 1.5], ['zoom'], //
    10, w * 0.15, 12.5, w * 0.4, MapZoom.detail, w, 17, w * 2.2,
  ];

  Map<String, Object?> fill(
    String id,
    String layer,
    Object color, {
    Object? filter,
    double? minzoom,
  }) => {
    'id': id,
    'type': 'fill',
    'source': 'omt',
    'source-layer': layer,
    'filter': ?filter,
    'minzoom': ?minzoom,
    'paint': {'fill-color': color},
  };

  // 도로 위계: 테두리를 모든 도로 아래에 먼저 깔고 도로 면을 위에 그립니다.
  final roads = [
    (
      'alley',
      ['service', 'track', 'path'],
      MapPalette.alley,
      2.9,
      MapZoom.detail,
    ),
    ('local', ['minor'], MapPalette.local, 5.0, MapZoom.basic),
    (
      'collector',
      ['secondary', 'tertiary'],
      MapPalette.collector,
      7.0,
      MapZoom.overview,
    ),
    ('arterial', ['primary'], MapPalette.arterial, 10.0, 0.0),
    ('expressway', ['motorway', 'trunk'], MapPalette.expressway, 13.0, 0.0),
  ];
  Map<String, Object?> road(
    (String, List<String>, String, double, double) r, {
    required bool casing,
  }) {
    final (id, classes, color, w, minzoom) = r;
    return {
      'id': casing ? 'road-$id-casing' : 'road-$id',
      'type': 'line',
      'source': 'omt',
      'source-layer': 'transportation',
      'minzoom': minzoom,
      'filter': [
        'all',
        [
          'match',
          ['get', 'class'],
          classes,
          true,
          false,
        ],
        notTunnel,
      ],
      'layout': {'line-cap': 'round', 'line-join': 'round'},
      'paint': {
        'line-color': casing ? MapPalette.casing : color,
        'line-width': width(casing ? w + 2.4 : w),
      },
    };
  }

  Map<String, Object?> rail(String id, String cls, String color) => {
    'id': id,
    'type': 'line',
    'source': 'omt',
    'source-layer': 'transportation',
    'minzoom': MapZoom.overview,
    'filter': [
      '==',
      ['get', 'class'],
      cls,
    ],
    'paint': {
      'line-color': color,
      'line-opacity': 0.5,
      'line-width': [
        'interpolate',
        ['linear'],
        ['zoom'],
        12,
        1,
        16,
        2.5,
      ],
    },
  };

  Map<String, Object?> label(
    String id,
    String layer, {
    required String color,
    required Object size,
    Object font = bold,
    Object? filter,
    double? minzoom,
    double spacing = 0,
    String placement = 'point',
  }) => {
    'id': id,
    'type': 'symbol',
    'source': 'omt',
    'source-layer': layer,
    'filter': ?filter,
    'minzoom': ?minzoom,
    'layout': {
      'text-field': name,
      'text-font': font,
      'text-size': size,
      'text-letter-spacing': spacing,
      'symbol-placement': placement,
      'text-max-width': 8,
    },
    'paint': {
      'text-color': color,
      'text-halo-color': MapPalette.labelHalo,
      'text-halo-width': 1.5,
    },
  };

  // 장소: 둥근 사각형 아이콘 + 이름. 지하철은 원형 배지.
  const poiIcon = [
    'match', ['get', 'class'], //
    ['park', 'garden'], 'poi-park',
    ['school', 'college', 'kindergarten'], 'poi-school',
    ['hospital', 'doctors'], 'poi-hospital',
    ['attraction', 'museum', 'town_hall', 'monument', 'castle', 'theatre'],
    'poi-landmark',
    ['parking'], 'poi-parking',
    ['shop', 'grocery', 'clothing_store'], 'poi-shop',
    '',
  ];
  Map<String, Object?> poi(
    String id,
    List<String> classes,
    double minzoom, {
    Object? extraFilter,
  }) => {
    'id': id,
    'type': 'symbol',
    'source': 'omt',
    'source-layer': 'poi',
    'minzoom': minzoom,
    'filter': [
      'all',
      [
        'match',
        ['get', 'class'],
        classes,
        true,
        false,
      ],
      ?extraFilter,
    ],
    'layout': {
      'icon-image': classes.contains('railway') ? 'poi-subway' : poiIcon,
      'text-field': name,
      'text-font': bold,
      'text-size': 11,
      'text-anchor': 'left',
      'text-offset': [0.9, 0],
      'icon-anchor': 'center',
      'text-max-width': 8,
    },
    'paint': {
      'text-color': MapPalette.labelPlace,
      'text-halo-color': MapPalette.labelHalo,
      'text-halo-width': 1.5,
    },
  };

  Map<String, Object?> geojson() => {
    'type': 'geojson',
    'data': {'type': 'FeatureCollection', 'features': <Object>[]},
  };

  return jsonEncode({
    'version': 8,
    'name': 'JUMP Dark',
    'glyphs': 'https://tiles.openfreemap.org/fonts/{fontstack}/{range}.pbf',
    'sources': {
      'omt': {'type': 'vector', 'url': 'https://tiles.openfreemap.org/planet'},
      JumpMapSource.route: geojson(),
      JumpMapSource.marker: geojson(),
      JumpMapSource.label: geojson(),
      JumpMapSource.friendRoute: geojson(),
      JumpMapSource.friend: geojson(),
      JumpMapSource.friendTail: geojson(),
    },
    'layers': [
      {
        'id': 'land',
        'type': 'background',
        'paint': {'background-color': MapPalette.land},
      },
      // 땅 용도 구역은 공원·물·건물보다 아래에 깝니다.
      for (final (id, classes, color) in [
        (
          'school',
          ['school', 'university', 'college', 'kindergarten'],
          MapPalette.zoneSchool,
        ),
        ('hospital', ['hospital'], MapPalette.zoneHospital),
        ('shop', ['commercial', 'retail'], MapPalette.zoneShop),
      ])
        fill(
          'zone-$id',
          'landuse',
          color,
          filter: [
            'match',
            ['get', 'class'],
            classes,
            true,
            false,
          ],
          minzoom: MapZoom.overview,
        ),
      fill('park', 'park', MapPalette.park),
      fill(
        'landcover-green',
        'landcover',
        MapPalette.park,
        filter: [
          'match',
          ['get', 'class'],
          ['grass', 'wood'],
          true,
          false,
        ],
      ),
      fill('water', 'water', MapPalette.water, filter: notTunnel),
      {
        'id': 'waterway',
        'type': 'line',
        'source': 'omt',
        'source-layer': 'waterway',
        'filter': notTunnel,
        'paint': {
          'line-color': MapPalette.water,
          'line-width': [
            'interpolate',
            ['linear'],
            ['zoom'],
            10,
            1,
            16,
            4,
          ],
        },
      },
      for (final r in roads) road(r, casing: true),
      for (final r in roads) road(r, casing: false),
      rail('rail', 'rail', MapPalette.subway9),
      rail('subway', 'transit', MapPalette.subway5),
      fill('building', 'building', [
        'case',
        [
          '>=',
          [
            'coalesce',
            ['get', 'render_height'],
            0,
          ],
          60,
        ],
        MapPalette.tower,
        [
          '>=',
          [
            'coalesce',
            ['get', 'render_height'],
            0,
          ],
          24,
        ],
        MapPalette.apartment,
        MapPalette.building,
      ], minzoom: MapZoom.basic),
      label(
        'label-road',
        'transportation_name',
        color: MapPalette.labelRoad,
        size: 10.5,
        font: regular,
        minzoom: MapZoom.basic,
        placement: 'line',
      ),
      label(
        'label-waterway',
        'waterway',
        color: MapPalette.labelWater,
        size: 13,
        font: regular,
        minzoom: MapZoom.overview,
        spacing: 0.6,
        placement: 'line',
      ),
      label(
        'label-water',
        'water_name',
        color: MapPalette.labelWater,
        size: [
          'interpolate',
          ['linear'],
          ['zoom'],
          12,
          15,
          16,
          17,
        ],
        font: regular,
        minzoom: MapZoom.overview,
        spacing: 0.6,
      ),
      poi('poi', [
        'park', 'garden', 'school', 'college', 'kindergarten', 'hospital',
        'doctors', 'attraction', 'museum', 'town_hall', 'monument', 'castle',
        'theatre', //
      ], MapZoom.basic),
      // 쇼핑은 백화점·쇼핑몰만. 편의점까지 그리면 지도가 아이콘으로 덮입니다.
      poi(
        'poi-detail',
        ['shop'],
        MapZoom.detail,
        extraFilter: [
          'match',
          ['get', 'subclass'],
          ['department_store', 'mall'],
          true,
          false,
        ],
      ),
      poi('poi-parking', ['parking'], MapZoom.detail + 1),
      poi('poi-subway', ['railway'], MapZoom.basic),
      label(
        'label-dong',
        'place',
        color: MapPalette.labelDong,
        size: 12,
        filter: [
          'match',
          ['get', 'class'],
          ['suburb', 'quarter', 'neighbourhood', 'village'],
          true,
          false,
        ],
        minzoom: MapZoom.basic,
      ),
      label(
        'label-district',
        'place',
        color: MapPalette.labelDistrict,
        size: 13.5,
        filter: [
          'match',
          ['get', 'class'],
          ['city', 'town', 'borough'],
          true,
          false,
        ],
      ),
      // ── 러닝 데이터: 친구 경로 > 경로 > 친구 점·이름 > 내 위치 > 마커 > 지명 칩 ──
      // 친구 지나간 길과, 그 끝에서 움직이는 점까지의 짧은 선(2026-12-11)을 같은 모양으로 그립니다.
      for (final (id, source) in [
        ('friend-route', JumpMapSource.friendRoute),
        ('friend-tail', JumpMapSource.friendTail),
      ]) ...[
        {
          'id': '$id-casing',
          'type': 'line',
          'source': source,
          'layout': {'line-cap': 'round', 'line-join': 'round'},
          'paint': {
            'line-color': '#000000',
            'line-opacity': [
              'case',
              ['has', 'dim'],
              0.1,
              0.6,
            ],
            'line-width': routeWidth + 2,
          },
        },
        {
          'id': id,
          'type': 'line',
          'source': source,
          'layout': {'line-cap': 'round', 'line-join': 'round'},
          'paint': {
            // 팀원이 고른 색이 있으면 그 색, 없으면 흰색(친구 약속).
            'line-color': [
              'coalesce',
              ['get', 'color'],
              '#FFFFFF',
            ],
            'line-opacity': [
              'case',
              ['has', 'dim'],
              0.16,
              ['has', 'color'],
              0.9,
              0.6,
            ],
            'line-width': routeWidth - 1,
          },
        },
      ],
      {
        'id': 'route-casing',
        'type': 'line',
        'source': JumpMapSource.route,
        'layout': {'line-cap': 'round', 'line-join': 'round'},
        'paint': {
          // 경로 아래 테두리: 다크는 검정, 라이트는 흰색.
          'line-color': AppColors.isDark ? '#000000' : '#FFFFFF',
          'line-opacity': routeOpacity < 1 ? 0.25 : 0.85,
          'line-width': routeWidth + 4,
        },
      },
      {
        'id': 'route',
        'type': 'line',
        'source': JumpMapSource.route,
        'layout': {'line-cap': 'round', 'line-join': 'round'},
        'paint': {
          'line-color': '#FF7A00',
          'line-width': routeWidth,
          'line-opacity': routeOpacity,
        },
      },
      {
        'id': 'friend-dots',
        'type': 'symbol',
        'source': JumpMapSource.friend,
        'filter': [
          '!',
          ['has', 'chip'],
        ],
        'layout': {
          'icon-image': ['get', 'icon'],
          'icon-allow-overlap': true,
          'icon-ignore-placement': true,
        },
        'paint': {
          'icon-opacity': [
            'case',
            ['has', 'dim'],
            0.3,
            1,
          ],
        },
      },
      {
        'id': 'friend-chips',
        'type': 'symbol',
        'source': JumpMapSource.friend,
        'filter': ['has', 'chip'],
        'layout': {
          'icon-image': ['get', 'icon'],
          'icon-anchor': 'bottom',
          'icon-offset': [0, -14],
          'icon-allow-overlap': true,
          'icon-ignore-placement': true,
        },
        'paint': {
          'icon-opacity': [
            'case',
            ['has', 'dim'],
            0.3,
            1,
          ],
        },
      },
      {
        'id': 'markers',
        'type': 'symbol',
        'source': JumpMapSource.marker,
        'layout': {
          'icon-image': ['get', 'icon'],
          'icon-allow-overlap': true,
          'icon-ignore-placement': true,
        },
      },
      // 칩은 지점 위(bottom 기준) 또는 아래(top 기준)에 둡니다.
      for (final (id, anchor, dy) in const [
        ('chips-above', 'bottom', -16),
        ('chips-below', 'top', 16),
      ])
        {
          'id': id,
          'type': 'symbol',
          'source': JumpMapSource.label,
          'filter': [
            '==',
            ['get', 'anchor'],
            anchor,
          ],
          'layout': {
            'icon-image': ['get', 'icon'],
            'icon-anchor': anchor,
            'icon-offset': [0, dy],
            'icon-allow-overlap': true,
            'icon-ignore-placement': true,
          },
        },
    ],
  });
}
