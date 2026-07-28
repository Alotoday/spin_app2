import 'package:flutter_test/flutter_test.dart';
import 'package:lucky_round/services/ads/rewarded_ad_session.dart';

import '../../support/fake_gma_platform.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('đóng quảng cáo trước khi earned thì không cộng thưởng', () async {
    final FakeGmaPlatform platform = FakeGmaPlatform();
    platform.install();
    addTearDown(platform.uninstall);

    final RewardedAdSession session = RewardedAdSession.instance;
    await session.prepareOnce(null);
    await platform.emitAdLoaded();

    int rewardCount = 0;
    expect(await session.showOnce(onReward: () async => rewardCount++), isTrue);

    await platform.emitAdDismissed();
    await pumpEventQueue();

    expect(rewardCount, 0);
    expect(session.phase.value, RewardedPhase.consumed);
    expect(session.canShow, isFalse);
    expect(platform.countOf('loadRewardedAd'), 1);
  });
}
