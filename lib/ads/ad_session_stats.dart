import 'package:lucky_round/ads/ad_ids.dart';

/// Request / show / fail counters per format for the current session; sent as
/// part of the anonymous session summary (SPEC-ADHUB §6).
class AdSessionStats {
  final Map<AdFormat, List<int>> _c = {for (final f in AdFormat.values) f: [0, 0, 0]};

  void request(AdFormat f) => _c[f]![0]++;
  void show(AdFormat f) => _c[f]![1]++;
  void fail(AdFormat f) => _c[f]![2]++;

  int requests(AdFormat f) => _c[f]![0];
  int shows(AdFormat f) => _c[f]![1];
  int fails(AdFormat f) => _c[f]![2];

  Map<String, Map<String, int>> toJson() => {
        'rewarded': _fmt(AdFormat.rewarded),
        'interstitial': _fmt(AdFormat.interstitial),
        'app_open': _fmt(AdFormat.appOpen),
      };

  Map<String, int> _fmt(AdFormat f) => {'req': requests(f), 'show': shows(f), 'fail': fails(f)};
}
