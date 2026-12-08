import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:lucky_round/services/ads/ad_unit_resolver.dart';
import 'package:lucky_round/services/ads/consent_gateway.dart';
import 'package:lucky_round/ads/ad_ids.dart';
import 'package:lucky_round/ads/ad_unit_resolver.dart' as v2;
import 'package:lucky_round/remote/remote_config.dart';

enum RewardedPhase {
  /// Chưa chuẩn bị lần nào trong phiên.
  idle,

  /// Đang chạy consent + initialize.
  preparing,

  /// Đã gọi `RewardedAd.load()`, đang chờ callback.
  loading,

  /// Ad đã sẵn sàng và được giữ cho tới khi người dùng chủ động bấm nút.
  ready,

  /// Ad đang hiển thị.
  showing,

  /// Đã dùng xong lượt quảng cáo của phiên. Trạng thái cuối.
  consumed,

  /// Không thể phục vụ quảng cáo trong phiên này. Trạng thái cuối.
  unavailable,
}

/// Vòng đời rewarded ad theo mô hình một-lần-mỗi-phiên:
/// preload đúng 1 lần khi khởi động, giữ ad cho tới khi người dùng bấm nút,
/// show đúng 1 lần. Không retry, không reload, không Timer/backoff.
///
/// "Phiên" = process/isolate. Singleton `static final` sống tới khi process
/// kết thúc; background → resume KHÔNG tạo phiên mới và KHÔNG reset cờ nào.
class RewardedAdSession {
  RewardedAdSession._privateConstructor();

  static final RewardedAdSession instance =
      RewardedAdSession._privateConstructor();

  final ValueNotifier<RewardedPhase> phase = ValueNotifier<RewardedPhase>(
    RewardedPhase.idle,
  );

  AdBlockReason? _blockReason;
  AdBlockReason? get blockReason => _blockReason;

  bool _prepareAttemptedThisSession = false;
  bool _loadAttemptedThisSession = false;
  bool _showAttemptedThisSession = false;
  bool _rewardGranted = false;

  RewardedAd? _rewardedAd;

  bool get canShow =>
      phase.value == RewardedPhase.ready && !_showAttemptedThisSession;

  /// Bước 3-7 của trình tự khởi động: consent → canRequestAds → kiểm tra cấu
  /// hình → `MobileAds.initialize()` → `RewardedAd.load()`. Mỗi phần đúng một
  /// lần cho cả phiên. Ad được giữ lại, KHÔNG tự động show.
  Future<void> prepareOnce(AdsConfig? ads) async {
    if (_prepareAttemptedThisSession) return;
    _prepareAttemptedThisSession = true;
    phase.value = RewardedPhase.preparing;

    try {
      final consent = await ConsentGateway.instance.ensureReady();
      if (!consent.canRequestAds) {
        _markUnavailable(AdBlockReason.accessNotAllowed);
        return;
      }

      final unitId = v2.AdUnitResolver.resolve(AdFormat.rewarded, ads ?? const AdsConfig());
      if (unitId == null) {
        _markUnavailable(AdBlockReason.adsDisabled);
        return;
      }

      await MobileAds.instance.initialize();
      await _loadOnce(unitId);
    } catch (_) {
      _markUnavailable(AdBlockReason.missingConfig);
    }
  }

  Future<void> _loadOnce(String adUnitId) async {
    if (_loadAttemptedThisSession) return;
    _loadAttemptedThisSession = true;
    phase.value = RewardedPhase.loading;

    await RewardedAd.load(
      adUnitId: adUnitId,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) {
          _rewardedAd = ad;
          phase.value = RewardedPhase.ready;
        },
        // Trạng thái cuối: không retry, không load lại trong phiên này.
        onAdFailedToLoad: (_) => _markUnavailable(null),
      ),
    );
  }

  /// Chỉ được gọi từ thao tác chủ động của người dùng.
  /// Trả về true nếu lệnh show thực sự được phát đi.
  Future<bool> showOnce({required FutureOr<void> Function() onReward}) async {
    if (_showAttemptedThisSession) return false;
    final ad = _rewardedAd;
    if (ad == null || phase.value != RewardedPhase.ready) return false;

    _showAttemptedThisSession = true;
    phase.value = RewardedPhase.showing;
    _rewardedAd = null;

    ad.fullScreenContentCallback = FullScreenContentCallback<RewardedAd>(
      onAdFailedToShowFullScreenContent: (ad, _) {
        ad.dispose();
        _markConsumed();
      },
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        _markConsumed();
      },
    );

    await ad.show(
      onUserEarnedReward: (_, __) {
        // Cờ chặn cộng thưởng trùng: callback gọi lại, widget rebuild, dismiss
        // chạy sau earned hay người dùng bấm nhiều lần đều không cộng thêm.
        if (_rewardGranted) return;
        _rewardGranted = true;
        unawaited(_grantReward(onReward));
      },
    );
    return true;
  }

  Future<void> _grantReward(FutureOr<void> Function() onReward) async {
    try {
      await onReward();
    } catch (_) {
      // Lỗi cộng điểm không được làm hỏng vòng đời quảng cáo.
    }
  }

  void _markConsumed() {
    if (phase.value == RewardedPhase.unavailable) return;
    phase.value = RewardedPhase.consumed;
  }

  void _markUnavailable(AdBlockReason? reason) {
    _blockReason = reason;
    phase.value = RewardedPhase.unavailable;
  }
}
