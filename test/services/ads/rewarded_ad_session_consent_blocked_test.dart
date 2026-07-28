import 'package:flutter_test/flutter_test.dart';
import 'package:lucky_round/services/ads/ad_unit_resolver.dart';
import 'package:lucky_round/services/ads/rewarded_ad_session.dart';

import '../../support/fake_gma_platform.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('UMP từ chối thì không bao giờ gọi load', () async {
    final FakeGmaPlatform platform = FakeGmaPlatform(canRequestAds: false);
    platform.install();
    addTearDown(platform.uninstall);

    final RewardedAdSession session = RewardedAdSession.instance;
    await session.prepareOnce(null);

    expect(session.phase.value, RewardedPhase.unavailable);
    expect(session.blockReason, AdBlockReason.accessNotAllowed);
    expect(platform.countOf('loadRewardedAd'), 0);
    expect(platform.countOf('MobileAds#initialize'), 0);
  });
}
