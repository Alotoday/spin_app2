import 'package:flutter_test/flutter_test.dart';
import 'package:lucky_round/services/ads/rewarded_ad_session.dart';

import '../../support/fake_gma_platform.dart';

/// `RewardedAdSession` là singleton với cờ một-lần-mỗi-phiên và không có API
/// reset. Mỗi kịch bản vòng đời vì vậy phải nằm ở một file test riêng —
/// `flutter test` chạy mỗi file trong một isolate riêng nên state tĩnh sạch.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('load một lần, show một lần, cộng thưởng đúng một lần', () async {
    final FakeGmaPlatform platform = FakeGmaPlatform();
    platform.install();
    addTearDown(platform.uninstall);

    final RewardedAdSession session = RewardedAdSession.instance;
    expect(session.phase.value, RewardedPhase.idle);

    await session.prepareOnce(null);

    // prepareOnce gọi lại (rebuild widget, resume app) không được load thêm lần nữa.
    await session.prepareOnce(null);
    expect(platform.countOf('loadRewardedAd'), 1);
    expect(platform.countOf('MobileAds#initialize'), 1);
    expect(session.phase.value, RewardedPhase.loading);
    expect(session.canShow, isFalse);

    await platform.emitAdLoaded();
    expect(session.phase.value, RewardedPhase.ready);
    expect(session.canShow, isTrue);

    int rewardCount = 0;
    final bool shown = await session.showOnce(
      onReward: () async => rewardCount++,
    );
    expect(shown, isTrue);
    expect(session.phase.value, RewardedPhase.showing);
    expect(platform.countOf('showAdWithoutView'), 1);

    // Double-tap: lần show thứ hai phải bị từ chối, không phát lệnh show mới.
    final bool shownAgain = await session.showOnce(
      onReward: () async => rewardCount++,
    );
    expect(shownAgain, isFalse);
    expect(platform.countOf('showAdWithoutView'), 1);

    await platform.emitUserEarnedReward();
    // Callback lặp lại từ native không được cộng thưởng lần hai.
    await platform.emitUserEarnedReward();
    await pumpEventQueue();
    expect(rewardCount, 1);

    await platform.emitAdDismissed();
    expect(session.phase.value, RewardedPhase.consumed);
    expect(session.canShow, isFalse);

    // Hết lượt của phiên: không load lại, không show lại.
    await session.prepareOnce(null);
    final bool shownAfterConsumed = await session.showOnce(
      onReward: () async => rewardCount++,
    );
    expect(shownAfterConsumed, isFalse);
    expect(platform.countOf('loadRewardedAd'), 1);
    expect(platform.countOf('showAdWithoutView'), 1);
    expect(rewardCount, 1);
  });
}
