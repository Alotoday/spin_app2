import 'package:flutter_test/flutter_test.dart';
import 'package:lucky_round/config/app_config.dart';
import 'package:lucky_round/services/ads/ad_unit_resolver.dart';

void main() {
  group('publisherOf', () {
    test('trả về đúng 16 chữ số giữa tiền tố và dấu /', () {
      expect(
        AdUnitResolver.publisherOf('ca-app-pub-8286460050735630/1234567890'),
        '8286460050735630',
      );
    });

    test('App ID (dấu ~) không phải Ad Unit ID hợp lệ', () {
      expect(
        AdUnitResolver.publisherOf('ca-app-pub-3671223354020315~4990318161'),
        isNull,
      );
      expect(
        AdUnitResolver.isWellFormedAdUnitId(
          'ca-app-pub-3671223354020315~4990318161',
        ),
        isFalse,
      );
    });

    test('sai số chữ số hoặc rỗng đều bị coi là malformed', () {
      expect(AdUnitResolver.isWellFormedAdUnitId(''), isFalse);
      expect(
        AdUnitResolver.isWellFormedAdUnitId('ca-app-pub-123/456'),
        isFalse,
      );
      expect(
        AdUnitResolver.isWellFormedAdUnitId(
          'ca-app-pub-8286460050735630/12345678901',
        ),
        isFalse,
      );
    });
  });

  test('unit mẫu của Google mang publisher mẫu, khác publisher production', () {
    expect(
      AdUnitResolver.publisherOf(AdUnitResolver.sampleRewardedAndroid),
      AdUnitResolver.samplePublisherId,
    );
    expect(
      AdUnitResolver.samplePublisherId,
      isNot(AppConfig.expectedAdMobPublisherId),
    );
  });

  test('build không phải release luôn dùng unit mẫu, không chạm unit thật', () {
    // `flutter test` luôn chạy ở chế độ debug ⇒ nhánh này là nhánh duy nhất
    // kiểm chứng được. Nhánh release của resolveRewarded (missingConfig,
    // adsDisabled, sampleIdInRelease, publisherMismatch…) KHÔNG thể phủ bằng
    // unit test vì kReleaseMode là hằng số biên dịch — phải kiểm thủ công trên
    // build release.
    final AdUnitDecision decision = AdUnitResolver.resolveRewarded(null);
    expect(decision, isA<UseAdUnit>());
    expect(
      (decision as UseAdUnit).adUnitId,
      AdUnitResolver.sampleRewardedAndroid,
    );
  });
}
