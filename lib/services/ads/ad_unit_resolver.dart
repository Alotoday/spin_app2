import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:lucky_round/config/app_config.dart';
import 'package:lucky_round/services/remote_config/remote_config_models.dart';

enum AdBlockReason {
  adsDisabled,
  accessNotAllowed,
  missingConfig,
  missingUnit,
  malformedId,
  publisherMismatch,
  sampleIdInRelease,
  forceUpdate,
}

sealed class AdUnitDecision {
  const AdUnitDecision();
}

class UseAdUnit extends AdUnitDecision {
  final String adUnitId;
  const UseAdUnit(this.adUnitId);
}

/// BLOCKED_CONFIG: không bao giờ gọi `RewardedAd.load()`.
/// Đây là lỗi nội bộ — UI chỉ hiển thị "quảng cáo không khả dụng".
class AdUnitBlocked extends AdUnitDecision {
  final AdBlockReason reason;
  const AdUnitBlocked(this.reason);
}

/// Quyết định Ad Unit ID được phép dùng. Không có production fallback ID nào
/// được hardcode trong app; thiếu/sai cấu hình luôn dẫn tới BLOCKED_CONFIG.
class AdUnitResolver {
  const AdUnitResolver._();

  /// Google sample rewarded unit — chỉ dùng cho build không phải release.
  static const String sampleRewardedAndroid =
      'ca-app-pub-3940256099942544/5224354917';
  static const String sampleRewardedIos =
      'ca-app-pub-3940256099942544/1712485313';
  static const String samplePublisherId = '3940256099942544';

  static final RegExp _adUnitIdPattern = RegExp(r'^ca-app-pub-\d{16}/\d{10}$');

  static AdUnitDecision resolveRewarded(RemoteConfig? config) {
    // Debug và profile không bao giờ chạm vào ad unit thật (nguy cơ invalid traffic).
    if (!kReleaseMode) {
      return UseAdUnit(
        Platform.isIOS ? sampleRewardedIos : sampleRewardedAndroid,
      );
    }

    if (config == null) return const AdUnitBlocked(AdBlockReason.missingConfig);
    if (config.appUpdate.decision == AppUpdateDecision.force) {
      return const AdUnitBlocked(AdBlockReason.forceUpdate);
    }
    if (!config.ads.enabled) {
      return const AdUnitBlocked(AdBlockReason.adsDisabled);
    }
    if (!config.ads.access.allowsServing) {
      return const AdUnitBlocked(AdBlockReason.accessNotAllowed);
    }

    final unit = config.ads.rewarded;
    if (unit == null || unit.adUnitId.isEmpty) {
      return const AdUnitBlocked(AdBlockReason.missingUnit);
    }
    return _validateId(unit.adUnitId);
  }

  static AdUnitDecision _validateId(String adUnitId) {
    if (!_adUnitIdPattern.hasMatch(adUnitId)) {
      return const AdUnitBlocked(AdBlockReason.malformedId);
    }
    final publisherId = publisherOf(adUnitId);
    if (publisherId == samplePublisherId) {
      return const AdUnitBlocked(AdBlockReason.sampleIdInRelease);
    }
    if (publisherId != AppConfig.expectedAdMobPublisherId) {
      return const AdUnitBlocked(AdBlockReason.publisherMismatch);
    }
    return UseAdUnit(adUnitId);
  }

  /// Publisher là 16 chữ số giữa `ca-app-pub-` và dấu `/`.
  /// Không nhầm với AdMob App ID vốn dùng dấu `~`.
  static String? publisherOf(String adUnitId) {
    if (!_adUnitIdPattern.hasMatch(adUnitId)) return null;
    return adUnitId.substring('ca-app-pub-'.length, adUnitId.indexOf('/'));
  }

  static bool isWellFormedAdUnitId(String adUnitId) =>
      _adUnitIdPattern.hasMatch(adUnitId);
}
