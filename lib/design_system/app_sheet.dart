import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'app_component_metrics.dart';
import 'app_radius.dart';

/// 시안의 아래에서 올라오는 창: 위 모서리 28, 위 테두리, 66% 어두운 뒷배경, 손잡이 36×4.
Future<T?> showFriendSheet<T>(BuildContext context, WidgetBuilder builder) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.sheet,
      barrierColor: const Color(0xA8000000),
      shape: RoundedRectangleBorder(
        side: BorderSide(color: AppColors.borderDefault),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: builder,
    );

/// [showFriendSheet] 창 안쪽 틀: 손잡이와 시안의 여백(좌우 24, 위 10, 아래 50 중 홈 표시줄 몫은 SafeArea).
class FriendSheetFrame extends StatelessWidget {
  const FriendSheetFrame({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(24, 10, 24, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.borderDefault,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
          ...children,
        ],
      ),
    ),
  );
}

/// 바텀 시트 아래쪽의 큰 버튼. [filled]면 흰 바탕, 아니면 테두리만 있습니다.
class FriendSheetButton extends StatelessWidget {
  const FriendSheetButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.filled = false,
    this.height = AppComponentMetrics.whiteButtonMediumHeight,
    this.fontSize = 16,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool filled;
  final double height;

  /// 글자 크기. 받은 요청 카드의 작은 버튼은 시안대로 15입니다.
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final size = Size.fromHeight(height);
    const shape = RoundedRectangleBorder(borderRadius: AppRadius.pillBorder);
    final textStyle = TextStyle(
      fontSize: fontSize,
      fontWeight: FontWeight.w700,
    );
    return filled
        ? FilledButton(
            onPressed: onPressed,
            style: FilledButton.styleFrom(
              minimumSize: size,
              backgroundColor: AppColors.textPrimary,
              foregroundColor: AppColors.background,
              shape: shape,
              textStyle: textStyle,
            ),
            child: Text(label),
          )
        : OutlinedButton(
            onPressed: onPressed,
            style: OutlinedButton.styleFrom(
              minimumSize: size,
              foregroundColor: AppColors.textPrimary,
              side: BorderSide(color: AppColors.borderDefault),
              shape: shape,
              textStyle: textStyle,
            ),
            child: Text(label),
          );
  }
}
