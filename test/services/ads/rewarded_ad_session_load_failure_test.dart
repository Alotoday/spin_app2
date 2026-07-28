import 'package:flutter_test/flutter_test.dart';
import 'package:lucky_round/services/ads/rewarded_ad_session.dart';

import '../../support/fake_gma_platform.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'load thất bại là trạng thái cuối: không retry trong cùng phiên',
    () async {
      final FakeGmaPlatform platform = FakeGmaPlatform();
      platform.install();
      addTearDown(platform.uninstall);

      final RewardedAdSession session = RewardedAdSession.instance;
      await session.prepareOnce(null);
      expect(platform.countOf('loadRewardedAd'), 1);

      await platform.emitAdFailedToLoad();
      expect(session.phase.value, RewardedPhase.unavailable);
      expect(session.canShow, isFalse);

      // Không có backoff/Timer: gọi lại prepareOnce cũng không phát lệnh load mới.
      await session.prepareOnce(null);
      await pumpEventQueue();
      expect(platform.countOf('loadRewardedAd'), 1);
      expect(session.phase.value, RewardedPhase.unavailable);

      int rewardCount = 0;
      expect(
        await session.showOnce(onReward: () async => rewardCount++),
        isFalse,
      );
      expect(platform.countOf('showAdWithoutView'), 0);
      expect(rewardCount, 0);
    },
  );
}
