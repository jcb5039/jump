import 'package:flutter/material.dart';

import '../design_system/app_colors.dart';

// 화면 모드가 바뀌면 다시 계산해야 해서 값이 아니라 getter입니다.
Color get mapFloatingColor =>
    AppColors.mapButtonBase.withValues(alpha: AppColors.mapButtonOpacity);

/// 지도 스타일 색. 스타일 JSON에 넣기 위해 HEX 문자열로 둡니다.
/// 라이트('선명'): 흰 땅, 진한 초록 공원, 진한 파랑 강, 하늘빛 큰길, 구역마다 다른 색.
/// 다크('다크 선명 4-E'): 남색 땅에 공원·강·구역 색을 살리고 길을 또렷하게.
/// 빨강·주황·노랑은 넓게 쓰지 않습니다. 주황 경로가 가장 눈에 띄어야 해서요.
abstract final class MapPalette {
  static String get land => AppColors.isDark ? '#1F2738' : '#FAFBF8';
  static String get building => AppColors.isDark ? '#2F3B50' : '#E6E9F0';
  static String get tower => AppColors.isDark ? '#37455E' : '#D9DEEA';
  static String get apartment => AppColors.isDark ? '#433A60' : '#F3E4EC';
  static String get park => AppColors.isDark ? '#2A5E45' : '#9ED99A';
  static String get water => AppColors.isDark ? '#1E66A6' : '#7EC3F4';

  /// 땅 용도 구역: 학교(청록), 병원(장밋빛), 상가(남색·하늘색).
  static String get zoneSchool => AppColors.isDark ? '#1E4F5D' : '#CFEFE3';
  static String get zoneHospital => AppColors.isDark ? '#552D42' : '#FFD7DD';
  static String get zoneShop => AppColors.isDark ? '#2D3E69' : '#D6E6FF';
  static String get expressway => AppColors.isDark ? '#8EA0C4' : '#DDE8FF';
  static String get arterial => AppColors.isDark ? '#6C7A96' : '#FFFFFF';
  static String get collector => AppColors.isDark ? '#525E75' : '#FFFFFF';
  static String get local => AppColors.isDark ? '#404A5D' : '#FFFFFF';
  static String get alley => AppColors.isDark ? '#323A4A' : '#FFFFFF';
  static String get casing => AppColors.isDark ? '#121722' : '#B9C3D3';
  static String get subway5 => AppColors.isDark ? '#A98DF6' : '#8E6CF0';
  static String get subway9 => AppColors.isDark ? '#D6AF55' : '#D6AF55';
  static String get labelDistrict => AppColors.isDark ? '#E6EBF2' : '#1F2933';
  static String get labelPlace => AppColors.isDark ? '#CFD6E0' : '#33404D';
  static String get labelDong => AppColors.isDark ? '#ADB8C8' : '#4A5663';
  static String get labelRoad => AppColors.isDark ? '#A8B3C4' : '#5E6B78';
  static String get labelWater => AppColors.isDark ? '#88C9F8' : '#1E6FB8';
  static String get labelHalo => AppColors.isDark ? '#192030' : '#FFFFFF';

  static const poiPark = Color(0xFF3E9A5C);
  static const poiSchool = Color(0xFF4A7FC4);
  static const poiHospital = Color(0xFFCC5A5A);
  static const poiOther = Color(0xFFB4609A);
  static const poiLandmark = Color(0xFF5C6882);
  static const subwayBadge = Color(0xFF5C6882);
}

/// 확대 단계. 확대할수록 정보가 한 겹씩 늘어납니다. (MapLibre 512px 타일 기준)
abstract final class MapZoom {
  /// 개요: + 보조간선·지하철 노선·구 이름·강 이름
  static const overview = 12.5;

  /// 기본: + 건물·생활도로·역·장소·도로 이름 (결과·상세)
  static const basic = 13.5;

  /// 상세: + 골목·아파트·주차장·쇼핑 (러닝 시작·러닝 중·지도 크게 보기)
  static const detail = 14.5;

  static const start = 14.5;
  static const running = 14.5;
}

/// 경로 두께: 지도 상세·결과·상세 4.5 / 러닝 중 4 / 미리보기 3.
abstract final class RouteWidth {
  static const detail = 4.5;
  static const running = 4.0;
  static const preview = 3.0;

  /// 크루 팀 기록 지도. 여러 사람 길만 보여 주므로(끝난 자리 점은 한 사람을 골랐을 때만) 조금 굵게 그립니다.
  static const team = 5.5;
}
