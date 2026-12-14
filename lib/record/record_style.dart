import 'package:flutter/material.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_text_styles.dart';

// 기록 화면 색. 다크는 기록 시안 값 그대로, 라이트는 앱 라이트 색을 씁니다.
Color get recordBackground =>
    AppColors.pick(const Color(0xFF0A0B0B), AppColors.background);
Color get recordMuted =>
    AppColors.pick(const Color(0xFF7D8890), AppColors.textTertiary);
Color get recordSecondary =>
    AppColors.pick(const Color(0xFF999B9B), AppColors.textSecondary);
Color get recordLine =>
    AppColors.pick(const Color(0xFF202527), AppColors.divider);

/// 경로·막대 같은 주황 면.
Color get recordOrange =>
    AppColors.pick(const Color(0xFFFF8A00), AppColors.primary);

/// 바탕 위 주황 글자.
Color get recordOrangeText =>
    AppColors.pick(const Color(0xFFFF8A00), AppColors.primaryText);
Color get recordDelete =>
    AppColors.pick(const Color(0xFFFF5A4F), AppColors.error);

TextStyle recordText(
  double size, {
  Color? color,
  FontWeight weight = FontWeight.w500,
}) => TextStyle(
  fontSize: size,
  color: color ?? AppColors.textPrimary,
  fontWeight: weight,
  letterSpacing: -.35,
);
TextStyle recordNumber(double size, {Color? color}) =>
    AppTextStyles.statValue.copyWith(
      fontSize: size,
      color: color ?? AppColors.textPrimary,
      fontWeight: FontWeight.w700,
      height: 1.15,
      letterSpacing: -1,
    );
