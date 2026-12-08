import 'package:flutter/foundation.dart';
import 'package:lucky_round/config/release_config.dart';

enum AdFormat { rewarded, interstitial, appOpen }

/// Embedded ("built-in") ad unit ids.
///
/// * Debug/profile builds always use Google's public test units, so no real ad is
///   ever requested while developing.
/// * Release builds use the ids from `config/app_release.json`; the release Gradle
///   build fails when rewarded/interstitial are missing (see build.gradle.kts).
class AdIds {
  const AdIds._();

  static const String testPublisher = '3940256099942544';
  static const Map<AdFormat, String> googleTestAndroid = {
    AdFormat.rewarded: 'ca-app-pub-3940256099942544/5224354917',
    AdFormat.interstitial: 'ca-app-pub-3940256099942544/1033173712',
    AdFormat.appOpen: 'ca-app-pub-3940256099942544/9257395921',
  };

  static final RegExp unitPattern = RegExp(r'^ca-app-pub-(\d{16})/\d{10}$');

  /// Overridable in tests.
  static bool useTestIds = !kReleaseMode;

  static String embedded(AdFormat format, [ReleaseConfig? release]) {
    if (useTestIds) return googleTestAndroid[format]!;
    final r = release ?? ReleaseConfig.current;
    final id = switch (format) {
      AdFormat.rewarded => r.rewardedAndroid,
      AdFormat.interstitial => r.interstitialAndroid,
      AdFormat.appOpen => r.appOpenAndroid,
    };
    return isWellFormed(id) ? id : '';
  }

  static bool isWellFormed(String id) => unitPattern.hasMatch(id);

  static String? publisherOf(String id) => unitPattern.firstMatch(id)?.group(1);
}
