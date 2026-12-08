import 'package:lucky_round/ads/ad_ids.dart';
import 'package:lucky_round/remote/remote_config.dart';

/// Which ad unit to load for a format (SPEC-APP §7.1):
///
/// * `master_enabled:false` or `{format}.enabled:false` → do not load.
/// * remote `unit_id` well formed AND same publisher as the embedded id → remote.
/// * otherwise (empty, malformed, other publisher, server down) → embedded id.
///
/// Server errors never turn ads off; only an explicit `enabled:false` does.
class AdUnitResolver {
  const AdUnitResolver._();

  /// Returns the unit id to load, or null when the format must not load.
  static String? resolve(AdFormat format, AdsConfig ads, {String? embeddedOverride}) {
    if (!ads.masterEnabled) return null;
    final cfg = switch (format) {
      AdFormat.rewarded => ads.rewarded,
      AdFormat.interstitial => ads.interstitial,
      AdFormat.appOpen => ads.appOpen,
    };
    if (!cfg.enabled) return null;
    final embedded = embeddedOverride ?? AdIds.embedded(format);
    final remote = cfg.unitId;
    if (AdIds.isWellFormed(remote) && embedded.isNotEmpty && AdIds.publisherOf(remote) == AdIds.publisherOf(embedded)) {
      return remote;
    }
    return embedded.isEmpty ? null : embedded;
  }
}
