import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
// ignore: implementation_imports
import 'package:google_mobile_ads/src/ad_instance_manager.dart';
// ignore: implementation_imports
import 'package:google_mobile_ads/src/ump/user_messaging_codec.dart';

/// Giả lập phía nền tảng của `google_mobile_ads`: ghi lại mọi lời gọi Dart →
/// native và cho phép test bơm ngược sự kiện native → Dart, nhờ đó kiểm tra
/// được số lần load/show thật sự phát ra thay vì chỉ tin trạng thái nội bộ.
class FakeGmaPlatform {
  FakeGmaPlatform({this.canRequestAds = true});

  /// Kết quả UMP trả về cho `ConsentInformation#canRequestAds`.
  final bool canRequestAds;

  static const String adsChannelName = 'plugins.flutter.io/google_mobile_ads';
  static const String umpChannelName =
      'plugins.flutter.io/google_mobile_ads/ump';

  final StandardMethodCodec _adsCodec = StandardMethodCodec(AdMessageCodec());

  final List<MethodCall> calls = <MethodCall>[];

  int? _lastLoadedAdId;

  /// Last ad id loaded by each load method (loadRewardedAd, loadInterstitialAd...).
  final Map<String, int> lastAdIdByLoad = <String, int>{};

  /// Ad unit ids requested, in order.
  final List<String> requestedUnits = <String>[];

  int countOf(String method) =>
      calls.where((MethodCall c) => c.method == method).length;

  TestDefaultBinaryMessenger get _messenger =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  void install() {
    _messenger.setMockMethodCallHandler(
      MethodChannel(adsChannelName, _adsCodec),
      _handleAds,
    );
    _messenger.setMockMethodCallHandler(
      MethodChannel(umpChannelName, StandardMethodCodec(UserMessagingCodec())),
      _handleUmp,
    );
  }

  void uninstall() {
    _messenger.setMockMethodCallHandler(
      MethodChannel(adsChannelName, _adsCodec),
      null,
    );
    _messenger.setMockMethodCallHandler(
      MethodChannel(umpChannelName, StandardMethodCodec(UserMessagingCodec())),
      null,
    );
  }

  Future<Object?> _handleAds(MethodCall call) async {
    calls.add(call);
    switch (call.method) {
      case 'MobileAds#initialize':
        return InitializationStatus(<String, AdapterStatus>{});
      case 'loadRewardedAd':
      case 'loadInterstitialAd':
      case 'loadAppOpenAd':
        _lastLoadedAdId = call.arguments['adId'] as int;
        lastAdIdByLoad[call.method] = _lastLoadedAdId!;
        requestedUnits.add(call.arguments['adUnitId'] as String);
        return null;
      default:
        return null;
    }
  }

  Future<Object?> _handleUmp(MethodCall call) async {
    calls.add(call);
    switch (call.method) {
      case 'ConsentInformation#isConsentFormAvailable':
        return false;
      case 'ConsentInformation#canRequestAds':
        return canRequestAds;
      case 'ConsentInformation#getPrivacyOptionsRequirementStatus':
        return 0;
      default:
        return null;
    }
  }

  Future<void> emitAdLoaded({String load = 'loadRewardedAd'}) => _emit('onAdLoaded', const {}, lastAdIdByLoad[load]);

  Future<void> emitAdFailedToLoad({String load = 'loadRewardedAd'}) =>
      _emit('onAdFailedToLoad', <String, Object?>{
        'loadAdError': LoadAdError(3, 'test-domain', 'no fill', null),
      }, lastAdIdByLoad[load]);

  Future<void> emitUserEarnedReward({String load = 'loadRewardedAd'}) => _emit(
    'onRewardedAdUserEarnedReward',
    <String, Object?>{'rewardItem': RewardItem(10, 'coins')},
    lastAdIdByLoad[load],
  );

  Future<void> emitAdShowed({String load = 'loadRewardedAd'}) => _emit('onAdShowedFullScreenContent', const {}, lastAdIdByLoad[load]);

  Future<void> emitAdDismissed({String load = 'loadRewardedAd'}) => _emit('onAdDismissedFullScreenContent', const {}, lastAdIdByLoad[load]);

  Future<void> _emit(
    String eventName, [
    Map<String, Object?> extra = const <String, Object?>{},
    int? adId,
  ]) async {
    final ByteData message = _adsCodec.encodeMethodCall(
      MethodCall('onAdEvent', <dynamic, dynamic>{
        'adId': adId ?? _lastLoadedAdId,
        'eventName': eventName,
        ...extra,
      }),
    );
    await _messenger.handlePlatformMessage(
      adsChannelName,
      message,
      (ByteData? _) {},
    );
  }
}
