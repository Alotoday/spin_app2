import 'package:flutter_test/flutter_test.dart';
import 'package:lucky_round/ads/ad_ids.dart';
import 'package:lucky_round/ads/ad_unit_resolver.dart';
import 'package:lucky_round/config/release_config.dart';
import 'package:lucky_round/remote/remote_config.dart';

const realEmbedded = 'ca-app-pub-8286460050735630/2222222222';
const realRemote = 'ca-app-pub-8286460050735630/3333333333';
const otherPublisher = 'ca-app-pub-1111111111111111/3333333333';

AdsConfig ads({bool master = true, bool enabled = true, String unit = ''}) =>
    AdsConfig(masterEnabled: master, rewarded: AdFormatConfig(enabled: enabled, unitId: unit));

void main() {
  tearDown(() => AdIds.useTestIds = true);

  test('debug builds always use Google test ids, even if remote sends a real one', () {
    AdIds.useTestIds = true;
    expect(AdUnitResolver.resolve(AdFormat.rewarded, ads(unit: realRemote)), AdIds.googleTestAndroid[AdFormat.rewarded]);
    expect(AdUnitResolver.resolve(AdFormat.interstitial, const AdsConfig()), AdIds.googleTestAndroid[AdFormat.interstitial]);
  });

  test('master or format switch off disables loading', () {
    expect(AdUnitResolver.resolve(AdFormat.rewarded, ads(master: false), embeddedOverride: realEmbedded), isNull);
    expect(AdUnitResolver.resolve(AdFormat.rewarded, ads(enabled: false), embeddedOverride: realEmbedded), isNull);
    expect(AdUnitResolver.resolve(AdFormat.appOpen, const AdsConfig(), embeddedOverride: realEmbedded), isNull, reason: 'app open off by default');
  });

  test('remote id used only when well formed and same publisher', () {
    expect(AdUnitResolver.resolve(AdFormat.rewarded, ads(unit: realRemote), embeddedOverride: realEmbedded), realRemote);
    expect(AdUnitResolver.resolve(AdFormat.rewarded, ads(unit: otherPublisher), embeddedOverride: realEmbedded), realEmbedded);
    expect(AdUnitResolver.resolve(AdFormat.rewarded, ads(unit: 'ca-app-pub-123/4'), embeddedOverride: realEmbedded), realEmbedded);
    expect(AdUnitResolver.resolve(AdFormat.rewarded, ads(unit: ''), embeddedOverride: realEmbedded), realEmbedded);
  });

  test('server down / no config uses embedded ids (ads never switched off by errors)', () {
    expect(AdUnitResolver.resolve(AdFormat.rewarded, RemoteConfig.defaults.ads, embeddedOverride: realEmbedded), realEmbedded);
  });

  test('release build reads ids from app_release.json; empty or malformed → no ad', () {
    AdIds.useTestIds = false;
    ReleaseConfig.current = const ReleaseConfig(rewardedAndroid: realEmbedded, interstitialAndroid: 'bad');
    expect(AdIds.embedded(AdFormat.rewarded), realEmbedded);
    expect(AdIds.embedded(AdFormat.interstitial), '');
    expect(AdUnitResolver.resolve(AdFormat.interstitial, const AdsConfig()), isNull);
    expect(AdUnitResolver.resolve(AdFormat.rewarded, ads(unit: realRemote)), realRemote);
    ReleaseConfig.current = const ReleaseConfig();
  });

  test('ReleaseConfig parses the bundled file format', () {
    final r = ReleaseConfig.fromJson({'admob_rewarded_android': ' $realEmbedded ', 'privacy_policy_url': 'https://huongnguyenads.com/privacy', 'support_email': 3});
    expect(r.rewardedAndroid, realEmbedded);
    expect(r.hasPrivacyPolicy, isTrue);
    expect(r.supportEmail, '');
    expect(const ReleaseConfig(privacyPolicyUrl: 'http://x').hasPrivacyPolicy, isFalse);
  });
}
