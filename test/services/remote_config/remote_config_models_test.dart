import 'package:flutter_test/flutter_test.dart';
import 'package:lucky_round/services/remote_config/remote_config_models.dart';

Map<String, dynamic> validPayload({
  Map<String, dynamic>? ads,
  Map<String, dynamic>? appUpdate,
  Object? cacheTtlSec = 3600,
}) {
  return <String, dynamic>{
    'success': true,
    'schema_version': '1.2',
    'config_version': 7,
    'cache_ttl_sec': cacheTtlSec,
    'server_time': 1700000000,
    'app_update': appUpdate ?? <String, dynamic>{'decision': 'none'},
    'ads':
        ads ??
        <String, dynamic>{
          'enabled': true,
          'access': <String, dynamic>{'status': 'trusted'},
          'units': <String, dynamic>{
            'rewarded': <String, dynamic>{
              'ad_unit_id': 'ca-app-pub-8286460050735630/1234567890',
              'require_user_action': true,
            },
          },
        },
  };
}

void main() {
  group('parse response hợp lệ', () {
    test('đọc đúng các trường chính', () {
      final RemoteConfig config = RemoteConfig.fromJson(validPayload());

      expect(config.configVersion, 7);
      expect(config.cacheTtlSec, 3600);
      expect(config.serverTime, 1700000000);
      expect(config.appUpdate.decision, AppUpdateDecision.none);
      expect(config.ads.enabled, isTrue);
      expect(config.ads.access.status, AdsAccessStatus.trusted);
      expect(
        config.ads.rewarded?.adUnitId,
        'ca-app-pub-8286460050735630/1234567890',
      );
      expect(config.ads.rewarded?.requireUserAction, isTrue);
    });

    test('số dạng chuỗi/double vẫn parse được', () {
      final RemoteConfig config = RemoteConfig.fromJson(
        validPayload(cacheTtlSec: '900'),
      );
      expect(config.cacheTtlSec, 900);
    });
  });

  group('contract sai → RemoteConfigFormatException (giữ nguyên cache cũ)', () {
    test('success != true', () {
      final Map<String, dynamic> json = validPayload()..['success'] = false;
      expect(
        () => RemoteConfig.fromJson(json),
        throwsA(isA<RemoteConfigFormatException>()),
      );
    });

    test('thiếu schema_version', () {
      final Map<String, dynamic> json = validPayload()
        ..remove('schema_version');
      expect(
        () => RemoteConfig.fromJson(json),
        throwsA(isA<RemoteConfigFormatException>()),
      );
    });

    test('schema_version major khác 1', () {
      final Map<String, dynamic> json = validPayload()
        ..['schema_version'] = '2.0';
      expect(
        () => RemoteConfig.fromJson(json),
        throwsA(isA<RemoteConfigFormatException>()),
      );
    });
  });

  group('giá trị bất thường được chuẩn hoá thay vì ném lỗi', () {
    test('cache_ttl_sec bị clamp vào [60, 86400]', () {
      expect(
        RemoteConfig.fromJson(validPayload(cacheTtlSec: 5)).cacheTtlSec,
        60,
      );
      expect(
        RemoteConfig.fromJson(validPayload(cacheTtlSec: 999999)).cacheTtlSec,
        86400,
      );
    });

    test('cache_ttl_sec <= 0 hoặc không đọc được → mặc định', () {
      expect(
        RemoteConfig.fromJson(validPayload(cacheTtlSec: 0)).cacheTtlSec,
        RemoteConfig.defaultCacheTtlSec,
      );
      expect(
        RemoteConfig.fromJson(validPayload(cacheTtlSec: 'abc')).cacheTtlSec,
        RemoteConfig.defaultCacheTtlSec,
      );
    });

    test('ads rỗng → tắt quảng cáo, access unknown', () {
      final RemoteConfig config = RemoteConfig.fromJson(
        validPayload(ads: <String, dynamic>{}),
      );
      expect(config.ads.enabled, isFalse);
      expect(config.ads.access.status, AdsAccessStatus.unknown);
      expect(config.ads.rewarded, isNull);
    });

    test('access status lạ → unknown (fail-safe tắt quảng cáo)', () {
      final RemoteConfig config = RemoteConfig.fromJson(
        validPayload(
          ads: <String, dynamic>{
            'enabled': true,
            'access': <String, dynamic>{'status': 'something_new'},
            'units': <String, dynamic>{},
          },
        ),
      );
      expect(config.ads.access.status, AdsAccessStatus.unknown);
      expect(config.ads.access.allowsServing, isFalse);
      expect(config.ads.access.isTrustedSource, isFalse);
    });

    test('decision lạ → none (không bao giờ tự chặn người dùng)', () {
      final RemoteConfig config = RemoteConfig.fromJson(
        validPayload(
          appUpdate: <String, dynamic>{'decision': 'shutdown_everything'},
        ),
      );
      expect(config.appUpdate.decision, AppUpdateDecision.none);
    });

    test('chuỗi rỗng/khoảng trắng → null thay vì giá trị rác', () {
      final RemoteConfig config = RemoteConfig.fromJson(
        validPayload(
          appUpdate: <String, dynamic>{
            'decision': 'optional',
            'store_url': '   ',
            'latest_version_name': '',
            'message': <String, dynamic>{'title': 'Có bản mới', 'body': ' '},
          },
        ),
      );
      expect(config.appUpdate.decision, AppUpdateDecision.optional);
      expect(config.appUpdate.storeUrl, isNull);
      expect(config.appUpdate.latestVersionName, isNull);
      expect(config.appUpdate.messageTitle, 'Có bản mới');
      expect(config.appUpdate.messageBody, isNull);
    });

    test(
      'access limited được phục vụ nhưng không đủ tin cậy để làm cache gốc',
      () {
        final AdsAccess access = AdsAccess.fromJson(<String, dynamic>{
          'status': 'limited',
        });
        expect(access.allowsServing, isTrue);
        expect(access.isTrustedSource, isFalse);
      },
    );

    test('access blocked không được phục vụ', () {
      final AdsAccess access = AdsAccess.fromJson(<String, dynamic>{
        'status': 'blocked',
      });
      expect(access.allowsServing, isFalse);
    });
  });
}
