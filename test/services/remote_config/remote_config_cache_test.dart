import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lucky_round/main.dart' show sharedPrefs;
import 'package:lucky_round/services/remote_config/remote_config_cache.dart';
import 'package:lucky_round/services/remote_config/remote_config_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> configJson({
  String adUnitId = 'ca-app-pub-8286460050735630/1234567890',
}) {
  return <String, dynamic>{
    'success': true,
    'schema_version': '1.0',
    'config_version': 3,
    'cache_ttl_sec': 3600,
    'app_update': <String, dynamic>{'decision': 'none'},
    'ads': <String, dynamic>{
      'enabled': true,
      'access': <String, dynamic>{'status': 'trusted'},
      'units': <String, dynamic>{
        'rewarded': <String, dynamic>{'ad_unit_id': adUnitId},
      },
    },
  };
}

Future<void> resetPrefs([
  Map<String, Object> initial = const <String, Object>{},
]) async {
  SharedPreferences.setMockInitialValues(initial);
  sharedPrefs = await SharedPreferences.getInstance();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('RemoteConfigCache', () {
    test('ghi rồi đọc lại đúng nội dung, chưa hết hạn', () async {
      await resetPrefs();
      await RemoteConfigCache.instance.write(
        json: configJson(),
        cacheTtlSec: 3600,
        trustedSource: true,
      );

      final CachedRemoteConfig? cached = RemoteConfigCache.instance.read();
      expect(cached, isNotNull);
      expect(cached!.isExpired, isFalse);
      expect(cached.trustedSource, isTrue);
      expect(cached.json['config_version'], 3);
    });

    test('không lưu integrity_token dưới bất kỳ khoá nào', () async {
      await resetPrefs();
      await RemoteConfigCache.instance.write(
        json: configJson(),
        cacheTtlSec: 3600,
        trustedSource: true,
      );
      final String raw =
          sharedPrefs.getString(RemoteConfigCache.configJsonKey) ?? '';
      expect(raw.contains('integrity_token'), isFalse);
    });

    test('ttl đã trôi qua → isExpired', () async {
      await resetPrefs();
      await RemoteConfigCache.instance.write(
        json: configJson(),
        cacheTtlSec: 0,
        trustedSource: true,
      );
      expect(RemoteConfigCache.instance.read()!.isExpired, isTrue);
    });

    test('chuỗi JSON hỏng → read() trả null thay vì ném lỗi', () async {
      await resetPrefs(<String, Object>{
        RemoteConfigCache.configJsonKey: '{not json',
      });
      expect(RemoteConfigCache.instance.read(), isNull);
    });

    test('invalidate xoá cache ads', () async {
      await resetPrefs();
      await RemoteConfigCache.instance.write(
        json: configJson(),
        cacheTtlSec: 3600,
        trustedSource: true,
      );
      await RemoteConfigCache.instance.invalidate();
      expect(RemoteConfigCache.instance.read(), isNull);
    });
  });

  group('RemoteConfigRepository.loadFromCache', () {
    test('không có cache → snapshot rỗng, không dùng được', () async {
      await resetPrefs();
      final RemoteConfigSnapshot snapshot = RemoteConfigRepository.instance
          .loadFromCache();

      expect(snapshot.config, isNull);
      expect(snapshot.source, RemoteConfigSource.none);
      expect(snapshot.isUsable, isFalse);
    });

    test('cache còn hạn → dùng được, nguồn là cache', () async {
      await resetPrefs();
      await RemoteConfigCache.instance.write(
        json: configJson(),
        cacheTtlSec: 3600,
        trustedSource: true,
      );

      final RemoteConfigSnapshot snapshot = RemoteConfigRepository.instance
          .loadFromCache();
      expect(snapshot.source, RemoteConfigSource.cache);
      expect(snapshot.isStale, isFalse);
      expect(snapshot.isUsable, isTrue);
      expect(snapshot.config?.ads.rewarded?.adUnitId, isNotEmpty);
    });

    test(
      'cache hết hạn → giữ lại để chẩn đoán nhưng KHÔNG dùng cho ads',
      () async {
        await resetPrefs();
        await RemoteConfigCache.instance.write(
          json: configJson(),
          cacheTtlSec: 0,
          trustedSource: true,
        );

        final RemoteConfigSnapshot snapshot = RemoteConfigRepository.instance
            .loadFromCache();
        expect(snapshot.config, isNotNull);
        expect(snapshot.isStale, isTrue);
        expect(snapshot.isUsable, isFalse);
      },
    );

    test('cache có JSON hợp lệ nhưng sai contract → snapshot rỗng', () async {
      await resetPrefs(<String, Object>{
        RemoteConfigCache.configJsonKey: jsonEncode(<String, dynamic>{
          'success': false,
        }),
        RemoteConfigCache.expiresAtKey:
            DateTime.now().millisecondsSinceEpoch + 600000,
      });

      final RemoteConfigSnapshot snapshot = RemoteConfigRepository.instance
          .loadFromCache();
      expect(snapshot.config, isNull);
      expect(snapshot.source, RemoteConfigSource.none);
      expect(snapshot.isUsable, isFalse);
    });
  });
}
