import 'dart:async';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:lucky_round/features/user_point/repositories/user_point_repository.dart';
import 'package:lucky_round/main.dart';
import 'package:lucky_round/services/shared_preferences/system_config_storage.dart';
import 'package:lucky_round/utils/color_util.dart';
import 'package:lucky_round/widgets/dialog_watch_ad_widget.dart';

class AdsManager {
  AdsManager._privateConstructor();
  static AdsManager? _instance;
  static AdsManager get instance => _instance!;

  static Future<void> init() async {
    if (_instance == null) {
      _instance ??= AdsManager._privateConstructor();
      await _instance!.loadRewardedAd();
    }
  }

  ValueNotifier<RewardedAd?> _rewardedAd = ValueNotifier<RewardedAd?>(null);

  Timer? _retryTimer;

  int retryCount = 1;

  // Load Rewarded
  Future<void> loadRewardedAd() async {
    if (_rewardedAd.value != null) {
      _retryTimer?.cancel();
      _retryTimer = null;
      return;
    }
    await RewardedAd.load(
      adUnitId:
          Platform.isAndroid
              ? SystemConfigStorage.instance
                  .getSystemConfigFromStorage()
                  .adIdAndroid
              : SystemConfigStorage.instance
                  .getSystemConfigFromStorage()
                  .adIdIos,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) {
          _rewardedAd.value = ad;
          _retryTimer?.cancel();
          _retryTimer = null;
          retryCount = 1;
        },
        onAdFailedToLoad: (_) {
          _retryTimer?.cancel();
          _retryTimer = Timer(
            Duration(
              seconds:
                  SystemConfigStorage.instance
                      .getSystemConfigFromStorage()
                      .adWaitingTime *
                  retryCount,
            ),
            () {
              loadRewardedAd();
            },
          );
          retryCount++;
        },
      ),
    );
  }

  // Show Rewarded
  void showRewardedAd(Function onReward) {
    if (_rewardedAd.value != null) {
      _rewardedAd.value!.fullScreenContentCallback = FullScreenContentCallback(
        onAdShowedFullScreenContent: (ad) {
          _rewardedAd.value = null;
        },
        onAdDismissedFullScreenContent: (ad) {
          ad.dispose();
          _rewardedAd.value = null;
          Future.delayed(
            Duration(
              seconds:
                  SystemConfigStorage.instance
                      .getSystemConfigFromStorage()
                      .adInterval,
            ),
            () {
              loadRewardedAd();
            },
          );
        },
      );
      _rewardedAd.value!.show(
        onUserEarnedReward: (ad, reward) {
          onReward();
        },
      );
    } else {
      print('Rewarded ad not ready');
    }
  }
}

class ButtonAdsWidget extends StatefulWidget {
  final AsyncCallback onCaculate;
  final bool isReward;
  final EdgeInsetsGeometry? padding;
  const ButtonAdsWidget({
    super.key,
    required this.onCaculate,
    this.isReward = false,
    this.padding,
  });

  @override
  State<ButtonAdsWidget> createState() => _ButtonAdsWidgetState();
}

class _ButtonAdsWidgetState extends State<ButtonAdsWidget> {
  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: UserPointRepository.instance.pointNotifier,
      builder: (context, point, _) {
        final isOutOfPoint = point <= 0;
        return Padding(
          padding:
              widget.padding ??
              const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          child: ValueListenableBuilder<RewardedAd?>(
            valueListenable: AdsManager.instance._rewardedAd,
            builder: (context, ad, _) {
              return Opacity(
                opacity: !checkAvailable(isOutOfPoint) ? 0.6 : 1,
                child: GestureDetector(
                  onTap: () async {
                    if (!checkAvailable(isOutOfPoint)) {
                      return;
                    }
                    if (widget.isReward) {
                      showDialog(
                        context: context,
                        builder:
                            (context) => DialogWatchAdWidget(
                              onWatchAd: () async {
                                Navigator.of(
                                  context,
                                ).pop(); // đóng dialog trước
                                // gọi hàm xem quảng cáo
                                await _watchAds();
                                return;
                              },
                            ),
                      );
                    }

                    if (isOutOfPoint) {
                      // ✅ Tạm thời chỉ cộng 1 điểm khi xem quảng cáo
                      // await _watchAds();
                    } else {
                      await widget.onCaculate.call();
                    }
                  },
                  child: Container(
                    height: 50,
                    decoration: BoxDecoration(
                      color: ColorUtil.fromHex(
                        SystemConfigStorage.instance
                            .getSystemConfigFromStorage()
                            .primaryColor,
                      ),
                      borderRadius: BorderRadius.circular(40),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.1),
                          offset: const Offset(1, 1),
                          blurRadius: 2,
                        ),
                      ],
                    ),
                    child: Center(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            titleButton(isOutOfPoint),
                            style: const TextStyle(
                              fontFamily: 'SF Pro Display',
                              fontSize: 14,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  bool checkAvailable(bool isOutOfPoint) {
    if (widget.isReward) {
      return AdsManager.instance._rewardedAd.value != null;
    }
    if (isOutOfPoint) {
      // return AdsManager.instance._rewardedAd.value != null;
      return false;
    }

    return true;
  }

  String titleButton(bool isOutOfPoint) {
    if (widget.isReward) {
      return 'watch_ad_to_earn_points'.tr();
    }

    // if (isOutOfPoint) {
    //   return 'watch_ad_to_earn_points'.tr();
    // }
    return 'see_result'.tr();
  }

  String formatDuration(int totalSeconds) {
    final duration = Duration(seconds: totalSeconds);
    String twoDigits(int n) => n.toString().padLeft(2, '0');

    final hours = twoDigits(duration.inHours);
    final minutes = twoDigits(duration.inMinutes.remainder(60));
    final seconds = twoDigits(duration.inSeconds.remainder(60));

    return '$hours:$minutes:$seconds';
  }

  Future<void> _watchAds() async {
    AdsManager.instance.showRewardedAd(() async {
      sharedPrefs.setString('LAST_AD_TIME', DateTime.now().toString());

      await UserPointRepository.instance.addPoint(1);
      await widget.onCaculate();
    });
    // //process watch Ads
    // //
    // //if done, update point += 1;
    // await UserPointRepository.instance.addPoint(1);
  }
}
