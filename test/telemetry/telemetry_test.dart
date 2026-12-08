import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lucky_round/ads/ad_ids.dart';
import 'package:lucky_round/ads/ad_session_stats.dart';
import 'package:lucky_round/data/migration.dart';
import 'package:lucky_round/telemetry/telemetry.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeEvents {
  late HttpServer server;
  final List<Map<String, dynamic>> bodies = [];
  final List<String?> contentTypes = [];
  List<int> statuses = [204];
  int _i = 0;

  String get url => 'http://127.0.0.1:${server.port}/api/v2/events';

  Future<void> start() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((req) async {
      contentTypes.add(req.headers.contentType?.mimeType);
      bodies.add(jsonDecode(await utf8.decoder.bind(req).join()) as Map<String, dynamic>);
      req.response.statusCode = statuses[_i < statuses.length ? _i : statuses.length - 1];
      _i++;
      await req.response.close();
    });
  }
}

SessionSummary summary(String date, {int req = 1, int version = 10, String country = 'VN'}) => SessionSummary(
      date: date,
      versionCode: version,
      country: country,
      lang: 'vi',
      firstOpenDate: '2026-12-18',
      ads: {
        'rewarded': {'req': req, 'show': req, 'fail': 0},
        'interstitial': {'req': 0, 'show': 0, 'fail': 0},
        'app_open': {'req': 0, 'show': 0, 'fail': 0},
      },
    );

void main() {
  late SharedPreferences prefs;
  late FakeEvents server;
  var clock = DateTime(2026, 12, 20, 10);
  const iid = '11111111-2222-4333-8444-555555555555';

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    server = FakeEvents();
    await server.start();
    clock = DateTime(2026, 12, 20, 10);
  });

  tearDown(() => server.server.close(force: true));

  Telemetry telemetry() => Telemetry(prefs: prefs, appCode: 'luckyround', platform: 'android', now: () => clock, timeout: const Duration(seconds: 2));

  test('payload matches SPEC-ADHUB §6 and 204 empties the queue', () async {
    final t = telemetry();
    await t.enqueue(summary('2026-12-20', req: 4));
    await t.send(enabled: true, endpoint: server.url, installationId: iid);
    expect(server.bodies, hasLength(1));
    final body = server.bodies.single;
    expect(body.keys.toSet(), {'app', 'platform', 'iid', 'sessions'});
    expect(body['app'], 'luckyround');
    expect(body['platform'], 'android');
    expect(body['iid'], iid);
    final s = (body['sessions'] as List).single as Map<String, dynamic>;
    expect(s.keys.toSet(), {'date', 'app_version_code', 'country', 'lang', 'first_open_date', 'ads'});
    expect(s['ads']['rewarded'], {'req': 4, 'show': 4, 'fail': 0});
    expect(server.contentTypes.single, 'application/json');
    expect(t.queue, isEmpty);
  });

  test('segments of the same day/version/country/lang merge; batches of ≤ 20', () async {
    final t = telemetry();
    await t.enqueue(summary('2026-12-20', req: 1));
    await t.enqueue(summary('2026-12-20', req: 2));
    expect(t.queue.single.ads['rewarded']!['req'], 3);
    for (var i = 0; i < 24; i++) {
      await t.enqueue(summary('2026-12-20', version: i)); // different buckets
    }
    expect(t.queue, hasLength(25));
    await t.send(enabled: true, endpoint: server.url, installationId: iid);
    expect(server.bodies.map((b) => (b['sessions'] as List).length), [20, 5]);
    expect(t.queue, isEmpty);
  });

  test('failure keeps entries for next launch; dropped after 3 attempts', () async {
    server.statuses = [500];
    final t = telemetry();
    await t.enqueue(summary('2026-12-20'));
    for (var i = 1; i <= 2; i++) {
      await t.send(enabled: true, endpoint: server.url, installationId: iid);
      expect(t.queue.single.attempts, i);
    }
    await t.send(enabled: true, endpoint: server.url, installationId: iid);
    expect(t.queue, isEmpty, reason: 'no more than 3 tries');
    expect(server.bodies, hasLength(3));
  });

  test('server down (no AdHub yet) never throws; entries older than 7 days are dropped', () async {
    final t = telemetry();
    await t.enqueue(summary('2026-12-10'));
    await t.enqueue(summary('2026-12-19'));
    await t.send(enabled: true, endpoint: 'http://127.0.0.1:1/api/v2/events', installationId: iid);
    expect(t.queue.map((e) => e.date), ['2026-12-19']);
    expect(t.queue.single.attempts, 1);
  });

  test('400 drops the batch; 429 keeps it without spending attempts on the rest', () async {
    server.statuses = [400];
    final t = telemetry();
    await t.enqueue(summary('2026-12-20'));
    await t.send(enabled: true, endpoint: server.url, installationId: iid);
    expect(t.queue, isEmpty);

    server.statuses = [429];
    for (var i = 0; i < 25; i++) {
      await t.enqueue(summary('2026-12-20', version: i));
    }
    await t.send(enabled: true, endpoint: server.url, installationId: iid);
    expect(t.queue, hasLength(25));
    expect(t.queue.where((e) => e.attempts == 1), hasLength(20));
    expect(t.queue.where((e) => e.attempts == 0), hasLength(5));
  });

  test('telemetry disabled remotely: nothing is sent', () async {
    final t = telemetry();
    await t.enqueue(summary('2026-12-20'));
    await t.send(enabled: false, endpoint: server.url, installationId: iid);
    expect(server.bodies, isEmpty);
  });

  test('only http(s) endpoints are used', () async {
    final t = telemetry();
    await t.enqueue(summary('2026-12-20'));
    await t.send(enabled: true, endpoint: 'file:///etc/passwd', installationId: iid);
    expect(server.bodies, isEmpty);
    expect(t.queue, hasLength(1));
  });

  test('installation id: UUID v4, stable, reuses the id from the old app', () async {
    final a = InstallationId.get(prefs);
    expect(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$').hasMatch(a), isTrue);
    await Future<void>.delayed(Duration.zero);
    expect(InstallationId.get(prefs), a);
    SharedPreferences.setMockInitialValues({Migration.kInstallationId: iid});
    prefs = await SharedPreferences.getInstance();
    expect(InstallationId.get(prefs), iid);
  });

  test('ad stats deltas: each count is reported once', () {
    final stats = AdSessionStats();
    stats.request(AdFormat.rewarded);
    stats.show(AdFormat.rewarded);
    expect(stats.takeDelta()['rewarded'], {'req': 1, 'show': 1, 'fail': 0});
    expect(stats.takeDelta()['rewarded'], {'req': 0, 'show': 0, 'fail': 0});
    stats.fail(AdFormat.interstitial);
    expect(stats.takeDelta()['interstitial'], {'req': 0, 'show': 0, 'fail': 1});
  });
}
