import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

class ConsentResult {
  final bool canRequestAds;
  final bool privacyOptionsRequired;
  final String? errorMessage;

  const ConsentResult({
    required this.canRequestAds,
    required this.privacyOptionsRequired,
    required this.errorMessage,
  });

  static const ConsentResult blocked = ConsentResult(
    canRequestAds: false,
    privacyOptionsRequired: false,
    errorMessage: null,
  );
}

/// Abstraction used by AdManager (tests pass a fake).
abstract class ConsentProvider {
  Future<ConsentResult> ensureReady();
  Future<String?> showPrivacyOptionsForm();
}

/// Cổng UMP: chạy đúng một lần mỗi phiên, mọi lỗi đều được chặn lại tại đây.
/// Lỗi consent làm tắt quảng cáo, không bao giờ làm app dừng hoặc crash.
class ConsentGateway implements ConsentProvider {
  ConsentGateway._privateConstructor();

  static final ConsentGateway _instance = ConsentGateway._privateConstructor();
  static ConsentGateway get instance => _instance;

  Future<ConsentResult>? _readyFuture;
  ConsentResult? _lastResult;

  ConsentResult? get lastResult => _lastResult;

  /// Memoized: mọi caller cùng await một Future, không thể chạy
  /// `requestConsentInfoUpdate` hai lần trong một phiên.
  @override
  Future<ConsentResult> ensureReady() => _readyFuture ??= _run();

  Future<ConsentResult> _run() async {
    try {
      final updateError = await _requestConsentInfoUpdate();
      if (updateError == null) {
        await _loadAndShowFormIfRequired();
      }

      final canRequestAds = await ConsentInformation.instance.canRequestAds();
      final privacyStatus = await ConsentInformation.instance
          .getPrivacyOptionsRequirementStatus();

      return _lastResult = ConsentResult(
        canRequestAds: canRequestAds,
        privacyOptionsRequired:
            privacyStatus == PrivacyOptionsRequirementStatus.required,
        errorMessage: updateError,
      );
    } catch (e) {
      return _lastResult = ConsentResult(
        canRequestAds: false,
        privacyOptionsRequired: false,
        errorMessage: e.toString(),
      );
    }
  }

  /// QA only: `--dart-define=UMP_DEBUG_GEOGRAPHY=eea` (or `us`) makes the UMP SDK
  /// treat the device as being in that region. Ignored in release builds.
  static const String _debugGeography = String.fromEnvironment('UMP_DEBUG_GEOGRAPHY');

  ConsentDebugSettings? get _debugSettingsOrNull {
    if (kReleaseMode) return null;
    return switch (_debugGeography) {
      'eea' => ConsentDebugSettings(debugGeography: DebugGeography.debugGeographyEea),
      'us' => ConsentDebugSettings(debugGeography: DebugGeography.debugGeographyRegulatedUsState),
      _ => null,
    };
  }

  /// API là callback-based; bọc bằng Completer để await được.
  /// Trả về null nếu thành công, hoặc mô tả lỗi nếu thất bại.
  Future<String?> _requestConsentInfoUpdate() {
    final completer = Completer<String?>();
    try {
      ConsentInformation.instance.requestConsentInfoUpdate(
        ConsentRequestParameters(consentDebugSettings: _debugSettingsOrNull),
        () {
          if (!completer.isCompleted) completer.complete(null);
        },
        (FormError error) {
          if (!completer.isCompleted) {
            completer.complete('${error.errorCode}: ${error.message}');
          }
        },
      );
    } catch (e) {
      if (!completer.isCompleted) completer.complete(e.toString());
    }
    return completer.future;
  }

  Future<void> _loadAndShowFormIfRequired() async {
    if (!await ConsentInformation.instance.isConsentFormAvailable()) return;
    final completer = Completer<void>();
    ConsentForm.loadAndShowConsentFormIfRequired((FormError? _) {
      if (!completer.isCompleted) completer.complete();
    });
    await completer.future;
  }

  /// Entry point "Privacy choices"; chỉ hiển thị khi
  /// [ConsentResult.privacyOptionsRequired] là true.
  @override
  Future<String?> showPrivacyOptionsForm() async {
    final completer = Completer<String?>();
    try {
      ConsentForm.showPrivacyOptionsForm((FormError? error) {
        if (!completer.isCompleted) {
          completer.complete(
            error == null ? null : '${error.errorCode}: ${error.message}',
          );
        }
      });
    } catch (e) {
      if (!completer.isCompleted) completer.complete(e.toString());
    }
    return completer.future;
  }
}
