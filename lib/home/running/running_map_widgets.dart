part of 'running_home_page.dart';

// ── 공통 조각 ─────────────────────────────────────────

/// 지도 위 원형 버튼: 지름 44, 아이콘 22.
class MapCircleButton extends StatelessWidget {
  const MapCircleButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: mapFloatingColor,
        shape: CircleBorder(side: BorderSide(color: AppColors.mapButtonBorder)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: SizedBox.square(
            dimension: AppComponentMetrics.mapButtonSize,
            child: Icon(
              icon,
              size: AppComponentMetrics.mapButtonIconSize,
              color: AppColors.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

/// 칩: 높이 32. 지도 위에서는 떠 있는 바탕, 시트 안에서는 테두리만.
class StatusChip extends StatelessWidget {
  const StatusChip({
    super.key,
    required this.label,
    this.icon,
    this.leading,
    this.trailing,
    this.onTap,
    this.floating = true,
  });

  final String label;
  final IconData? icon;

  /// 아이콘 대신 앞에 둘 위젯. 예: '기록 중'의 주황 점.
  final Widget? leading;

  /// 글자 뒤에 둘 위젯. 예: '쉬는 시간 00:48'의 시간.
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool floating;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: floating ? mapFloatingColor : Colors.transparent,
      shape: StadiumBorder(
        side: BorderSide(
          color: floating ? AppColors.mapButtonBorder : AppColors.borderDefault,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: AppComponentMetrics.chipHeights.last,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.space3),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (leading != null)
                leading!
              else if (icon != null)
                Icon(icon, size: 14, color: AppColors.textPrimary),
              if (leading != null || icon != null) const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              if (trailing != null) ...[const SizedBox(width: 8), trailing!],
            ],
          ),
        ),
      ),
    );
  }
}

/// GPS 정확도 반경으로 신호 상태를 표시합니다. [compact]는 카운트다운의 짧은 표기.
class GpsStatusChip extends StatelessWidget {
  const GpsStatusChip({
    super.key,
    required this.locationState,
    required this.position,
    this.compact = false,
    this.spinWhileSearching = false,
  });

  final RunningLocationState locationState;
  final Position? position;
  final bool compact;

  /// 첫 신호를 기다리는 동안 아이콘 대신 도는 표시(시안 27-9, 러닝 시작 화면만).
  final bool spinWhileSearching;

  @override
  Widget build(BuildContext context) {
    final accuracy = position?.accuracy;
    final (label, icon) = switch (locationState) {
      RunningLocationState.serviceDisabled => (
        '위치 서비스가 꺼져 있어요',
        Icons.location_disabled,
      ),
      RunningLocationState.denied || RunningLocationState.deniedForever => (
        '위치 권한이 필요해요',
        Icons.location_disabled,
      ),
      _ when accuracy == null => (
        'GPS 신호를 찾고 있어요',
        Icons.signal_cellular_alt_1_bar,
      ),
      _ when accuracy <= 10 => (
        compact ? 'GPS 양호' : 'GPS 신호 양호',
        Icons.signal_cellular_alt,
      ),
      _ when accuracy <= 25 => (
        compact ? 'GPS 보통' : 'GPS 신호 보통',
        Icons.signal_cellular_alt_2_bar,
      ),
      _ => (compact ? 'GPS 약함' : 'GPS 신호 약함', Icons.signal_cellular_alt_1_bar),
    };
    // 위치는 쓸 수 있는데 아직 첫 신호를 못 받았으면 도는 표시를 보여 줍니다(시안 27-9).
    final searching =
        spinWhileSearching &&
        locationState == RunningLocationState.ready &&
        accuracy == null;
    return StatusChip(
      label: label,
      icon: searching ? null : icon,
      leading: searching
          ? SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                strokeWidth: 1.6,
                color: AppColors.textPrimary,
              ),
            )
          : null,
    );
  }
}

/// 주황 버튼: 높이 60, 아이콘 18 + 간격 8, 글자 검정. 눌림 #E06B00.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
    this.loading = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;

  /// 아이콘 대신 도는 표시를 보여 줍니다(시안 27-9 'GPS를 잡으면 시작할 수 있어요').
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: AppComponentMetrics.primaryButtonMediumHeight,
      child: FilledButton(
        onPressed: onPressed,
        style: ButtonStyle(
          shape: const WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: AppRadius.pillBorder),
          ),
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) {
              return AppColors.primary.withValues(alpha: 0.4);
            }
            if (states.contains(WidgetState.pressed)) {
              return AppColors.primaryPressed;
            }
            return AppColors.primary;
          }),
          foregroundColor: const WidgetStatePropertyAll(Colors.black),
          overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (loading)
              const SizedBox(
                width: AppComponentMetrics.buttonIconSize,
                height: AppComponentMetrics.buttonIconSize,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.black54,
                ),
              )
            else
              Icon(icon, size: AppComponentMetrics.buttonIconSize),
            const SizedBox(width: AppSpacing.buttonIconGap),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ═════════════════════════════════════════════════════
// 점프 지도: MapLibre + OpenFreeMap 벡터 타일 (API 키 불필요)
// 스타일 출처: '10 지도 · 스타일 가이드 — 어두운 지도, 가장 선명한 길'
// ═════════════════════════════════════════════════════

/// 러닝 시작 화면 지도 가운데의 '현재 위치 찾는 중' 알약(시안 27-9).
class _SearchingPill extends StatelessWidget {
  const _SearchingPill();
  @override
  Widget build(BuildContext context) => Container(
    height: 30,
    constraints: const BoxConstraints(minWidth: 210),
    padding: const EdgeInsets.symmetric(horizontal: 13),
    decoration: BoxDecoration(
      color: mapFloatingColor,
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: AppColors.mapButtonBorder),
      boxShadow: const [
        BoxShadow(
          color: Color(0x80000000),
          blurRadius: 28,
          offset: Offset(0, 10),
        ),
      ],
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        SizedBox(
          width: 13,
          height: 13,
          child: CircularProgressIndicator(
            strokeWidth: 1.5,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(width: 6),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: '현재 위치 ',
                style: TextStyle(
                  fontWeight: FontWeight.w500,
                  color: AppColors.textSecondary,
                ),
              ),
              const TextSpan(text: '찾는 중'),
            ],
          ),
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
          ),
        ),
      ],
    ),
  );
}
