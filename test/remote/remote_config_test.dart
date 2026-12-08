import 'package:flutter_test/flutter_test.dart';
import 'package:lucky_round/remote/remote_config.dart';

Map<String, dynamic> sampleJson() => {
      'schema': 2,
      'app': 'luckyround',
      'platform': 'android',
      'version': 12,
      'published_at': '2026-12-20T08:00:00Z',
      'ttl_sec': 21600,
      'ads': {
        'master_enabled': true,
        'rewarded': {'enabled': true, 'unit_id': 'ca-app-pub-8286460050735630/1111111111'},
        'interstitial': {'enabled': true, 'unit_id': ''},
        'app_open': {'enabled': false, 'unit_id': ''},
        'caps': {
          'interstitial': {'every_n_actions': 4, 'min_interval_sec': 90, 'max_per_day': 8, 'session_grace_sec': 30, 'skip_first_day': false},
          'rewarded': {'max_per_day': 15},
          'app_open': {'min_interval_sec': 7200, 'max_per_day': 2, 'skip_first_session': true},
        },
      },
      'update': {
        'latest_version_code': 12,
        'latest_version_name': '2.1.0',
        'min_version_code': 10,
        'store_url': 'https://play.google.com/store/apps/details?id=com.alotoday.luckyround',
        'notes': {'en': 'Bug fixes', 'vi': 'Sửa lỗi'},
      },
      'maintenance': {'enabled': false, 'message': {'en': '', 'vi': ''}},
      'settings': {'initial_points': 10, 'reward_points': 4, 'daily_free_points': 6, 'spin_cost': 2, 'extra': 'x'},
      'telemetry': {'enabled': true, 'endpoint': 'https://api.example.com/api/v2/events'},
    };

RemoteConfig? parse(Object? json) => RemoteConfig.tryParse(json, appCode: 'luckyround', platform: 'android');

void main() {
  test('defaults match SPEC-APP §6/§7', () {
    const c = RemoteConfig.defaults;
    expect(c.source, ConfigSource.embedded);
    expect(c.ads.masterEnabled, isTrue);
    expect(c.ads.rewarded.enabled, isTrue);
    expect(c.ads.interstitial.enabled, isTrue);
    expect(c.ads.appOpen.enabled, isFalse);
    expect(c.ads.interstitialCaps.everyNActions, 3);
    expect(c.ads.interstitialCaps.minIntervalSec, 60);
    expect(c.ads.interstitialCaps.maxPerDay, 10);
    expect(c.ads.interstitialCaps.sessionGraceSec, 60);
    expect(c.ads.interstitialCaps.skipFirstDay, isTrue);
    expect(c.ads.rewardedCaps.maxPerDay, 20);
    expect(c.economy.initialPoints, 10);
    expect(c.economy.spinCost, 1);
    expect(c.economy.dailyFreePoints, 5);
    expect(c.economy.rewardPoints, 3);
    expect(c.economy.freeCustomWheels, 5);
    expect(c.maintenance.enabled, isFalse);
    expect(c.telemetry.enabled, isTrue);
  });

  test('parses a full schema 2 document', () {
    final c = parse(sampleJson())!;
    expect(c.version, 12);
    expect(c.ads.rewarded.unitId, 'ca-app-pub-8286460050735630/1111111111');
    expect(c.ads.interstitialCaps.everyNActions, 4);
    expect(c.ads.interstitialCaps.skipFirstDay, isFalse);
    expect(c.ads.rewardedCaps.maxPerDay, 15);
    expect(c.ads.appOpenCaps.maxPerDay, 2);
    expect(c.update.minVersionCode, 10);
    expect(c.update.notes['vi'], 'Sửa lỗi');
    expect(c.economy.rewardPoints, 4);
    expect(c.economy.spinCost, 2);
    expect(c.economy.freeCustomWheels, 5, reason: 'missing key → default');
    expect(c.settings['extra'], 'x');
    expect(c.telemetry.endpoint, 'https://api.example.com/api/v2/events');
  });

  test('ignores documents with another schema, app or platform', () {
    expect(parse({...sampleJson(), 'schema': 3}), isNull);
    expect(parse({...sampleJson(), 'schema': '2'}), isNull);
    expect(parse({...sampleJson(), 'app': 'other'}), isNull);
    expect(parse({...sampleJson(), 'platform': 'ios'}), isNull);
    expect(parse('not a map'), isNull);
    expect(parse(null), isNull);
  });

  test('each missing or wrongly typed key falls back to its own default', () {
    final c = parse({
      'schema': 2,
      'ads': {
        'master_enabled': 'yes',
        'rewarded': {'enabled': 0},
        'caps': {
          'interstitial': {'every_n_actions': 0, 'max_per_day': -1, 'min_interval_sec': '60'},
          'rewarded': {'max_per_day': 2.0},
        },
      },
      'update': {'min_version_code': 'x'},
      'settings': {'spin_cost': -5, 'reward_points': 0, 'initial_points': 12.5},
      'ttl_sec': 5,
    })!;
    expect(c.ads.masterEnabled, isTrue);
    expect(c.ads.rewarded.enabled, isTrue);
    expect(c.ads.interstitialCaps.everyNActions, 3);
    expect(c.ads.interstitialCaps.maxPerDay, 10);
    expect(c.ads.interstitialCaps.minIntervalSec, 60);
    expect(c.ads.rewardedCaps.maxPerDay, 2, reason: '2.0 is a whole number');
    expect(c.update.minVersionCode, 0);
    expect(c.economy.spinCost, 1);
    expect(c.economy.rewardPoints, 3);
    expect(c.economy.initialPoints, 10);
    expect(c.ttlSec, 21600, reason: 'ttl below 60s is rejected');
  });
}
