import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lucky_round/services/remote_config/remote_config_models.dart';

/// Payload nguyên văn do `POST https://api.huongnguyenads.com/api/v1/config`
/// trả về ngày 2026-07-29 (app_code=luckyround, platform=android).
/// Server trả `ads.units` là ARRAY rỗng `[]` ở environment=release, trong khi
/// `docs/openapi.yaml` khai báo `units` là object — parser phải chịu được.
const String _debugPayload =
    '{"success":true,"schema_version":"1.0","config_version":1,'
    '"server_time":1785261935,"cache_ttl_sec":21600,'
    '"app_update":{"decision":"off","store_url":null,"latest_version_name":null,"message":null},'
    '"ads":{"enabled":true,"access":{"status":"not_required","reason_code":null},'
    '"units":{"rewarded":{"ad_unit_id":"ca-app-pub-3940256099942544/5224354917",'
    '"first_delay_sec":0,"cooldown_sec":0,"daily_cap":null,"session_cap":null,'
    '"max_retry":0,"retry_delay_sec":0,"require_user_action":true}}}}';

const String _releasePayload =
    '{"success":true,"schema_version":"1.0","config_version":1,'
    '"server_time":1785261936,"cache_ttl_sec":21600,'
    '"app_update":{"decision":"off","store_url":null,"latest_version_name":null,"message":null},'
    '"ads":{"enabled":true,"access":{"status":"not_required","reason_code":null},'
    '"units":[]}}';

void main() {
  test(
    'debug payload thật parse đúng và trả về rewarded unit của Google sample',
    () {
      final config = RemoteConfig.fromJson(
        jsonDecode(_debugPayload) as Map<String, dynamic>,
      );

      expect(config.configVersion, 1);
      expect(config.cacheTtlSec, 21600);
      expect(config.appUpdate.decision, AppUpdateDecision.off);
      expect(config.ads.enabled, isTrue);
      expect(config.ads.access.status, AdsAccessStatus.notRequired);
      expect(config.ads.rewarded, isNotNull);
      expect(
        config.ads.rewarded!.adUnitId,
        'ca-app-pub-3940256099942544/5224354917',
      );
      expect(config.ads.rewarded!.requireUserAction, isTrue);
    },
  );

  test('release payload thật: units=[] không ném lỗi, rewarded = null', () {
    final config = RemoteConfig.fromJson(
      jsonDecode(_releasePayload) as Map<String, dynamic>,
    );

    expect(config.ads.enabled, isTrue);
    expect(config.ads.access.status, AdsAccessStatus.notRequired);
    expect(config.ads.units, isEmpty);
    expect(config.ads.rewarded, isNull);
  });
}
