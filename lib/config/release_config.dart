import 'dart:convert';

import 'package:flutter/services.dart';

/// Values from `config/app_release.json` (bundled as an asset). The Owner fills
/// real ad unit ids and links there; the release Gradle build refuses to run
/// while the required ad units are missing (see android/app/build.gradle.kts).
class ReleaseConfig {
  final String rewardedAndroid;
  final String interstitialAndroid;
  final String appOpenAndroid;
  final String privacyPolicyUrl;
  final String supportEmail;

  const ReleaseConfig({
    this.rewardedAndroid = '',
    this.interstitialAndroid = '',
    this.appOpenAndroid = '',
    this.privacyPolicyUrl = '',
    this.supportEmail = '',
  });

  static const String assetPath = 'config/app_release.json';

  static ReleaseConfig _current = const ReleaseConfig();
  static ReleaseConfig get current => _current;

  /// Test hook.
  static set current(ReleaseConfig value) => _current = value;

  factory ReleaseConfig.fromJson(Map<String, dynamic> json) {
    String s(String key) {
      final v = json[key];
      return v is String ? v.trim() : '';
    }

    return ReleaseConfig(
      rewardedAndroid: s('admob_rewarded_android'),
      interstitialAndroid: s('admob_interstitial_android'),
      appOpenAndroid: s('admob_app_open_android'),
      privacyPolicyUrl: s('privacy_policy_url'),
      supportEmail: s('support_email'),
    );
  }

  /// Never throws: a missing or broken file means "no release values".
  static Future<ReleaseConfig> load([AssetBundle? bundle]) async {
    try {
      final raw = await (bundle ?? rootBundle).loadString(assetPath);
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        _current = ReleaseConfig.fromJson(decoded);
      }
    } catch (_) {
      _current = const ReleaseConfig();
    }
    return _current;
  }

  bool get hasPrivacyPolicy =>
      Uri.tryParse(privacyPolicyUrl)?.scheme == 'https';
}
