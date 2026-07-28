import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:lucky_round/config/app_defaults.dart';
import 'package:lucky_round/features/user_point/repositories/user_point_repository.dart';
import 'package:lucky_round/services/ads/rewarded_ad_session.dart';
import 'package:lucky_round/widgets/dialog_watch_ad_widget.dart';

class ButtonAdsWidget extends StatefulWidget {
  final AsyncCallback onCaculate;
  final bool isReward;
  final EdgeInsetsGeometry? padding;
  const ButtonAdsWidget({
    super.key,
    required this.onCaculate,
    this.isReward = false,
    this.padding,
  });

  @override
  State<ButtonAdsWidget> createState() => _ButtonAdsWidgetState();
}

class _ButtonAdsWidgetState extends State<ButtonAdsWidget> {
  bool _handlingTap = false;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: UserPointRepository.instance.pointNotifier,
      builder: (context, point, _) {
        final isOutOfPoint = point <= 0;
        return Padding(
          padding:
              widget.padding ??
              const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          child: ValueListenableBuilder<RewardedPhase>(
            valueListenable: RewardedAdSession.instance.phase,
            builder: (context, phase, _) {
              final isEnabled = _isEnabled(phase, isOutOfPoint);
              final isPending = widget.isReward && _isPendingPhase(phase);
              return Semantics(
                button: true,
                enabled: isEnabled,
                label: _titleButton(phase, isOutOfPoint),
                child: Opacity(
                  opacity: isEnabled ? 1 : 0.6,
                  child: GestureDetector(
                    onTap: isEnabled ? () => _onTap(isOutOfPoint) : null,
                    child: Container(
                      height: 50,
                      decoration: BoxDecoration(
                        color: AppDefaults.primaryColor,
                        borderRadius: BorderRadius.circular(40),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.1),
                            offset: const Offset(1, 1),
                            blurRadius: 2,
                          ),
                        ],
                      ),
                      child: Center(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (isPending) ...[
                              const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    Colors.white,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                            ],
                            Flexible(
                              child: Text(
                                _titleButton(phase, isOutOfPoint),
                                textAlign: TextAlign.center,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontFamily: 'SF Pro Display',
                                  fontSize: 14,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  /// Quảng cáo đang trên đường tới trạng thái `ready`; người dùng cần biết là
  /// nút sẽ dùng được, khác hẳn với `consumed`/`unavailable` (trạng thái cuối).
  bool _isPendingPhase(RewardedPhase phase) =>
      phase == RewardedPhase.idle ||
      phase == RewardedPhase.preparing ||
      phase == RewardedPhase.loading ||
      phase == RewardedPhase.showing;

  bool _isEnabled(RewardedPhase phase, bool isOutOfPoint) {
    if (_handlingTap) return false;
    if (widget.isReward) return RewardedAdSession.instance.canShow;
    return !isOutOfPoint;
  }

  String _titleButton(RewardedPhase phase, bool isOutOfPoint) {
    if (!widget.isReward) return 'see_result'.tr();
    if (phase == RewardedPhase.ready) return 'watch_ad_to_earn_points'.tr();
    if (_isPendingPhase(phase)) return 'ad_loading'.tr();
    return 'ad_unavailable'.tr();
  }

  Future<void> _onTap(bool isOutOfPoint) async {
    if (_handlingTap) return;
    setState(() => _handlingTap = true);
    try {
      if (widget.isReward) {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (_) => const DialogWatchAdWidget(),
        );
        if (confirmed == true) await _watchAds();
        return;
      }
      if (!isOutOfPoint) await widget.onCaculate();
    } finally {
      if (mounted) setState(() => _handlingTap = false);
    }
  }

  /// Điểm được cộng **chỉ** trong `onReward` của `RewardedAdSession`, tức là
  /// callback `onUserEarnedReward` đã được chống trùng ở tầng service.
  Future<void> _watchAds() async {
    await RewardedAdSession.instance.showOnce(
      onReward: () async {
        await UserPointRepository.instance.addPoint(1);
        await widget.onCaculate();
      },
    );
  }
}
