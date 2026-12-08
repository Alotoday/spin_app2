import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lucky_round/remote/remote_config.dart';
import 'package:lucky_round/remote/remote_config_client.dart';
import 'package:lucky_round/remote/remote_config_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'remote_config_test.dart' show sampleJson;

/// A real HTTP server on loopback that behaves like Apache serving the static
/// JSON: ETag + Last-Modified, 304 on If-None-Match, configurable status.
class FakeAdHub {
  late HttpServer server;
  Object? body = sampleJson();
  int status = 200;
  String etag = '"v1"';
  final List<Map<String, String?>> requests = [];

  String get url => 'http://${server.address.host}:${server.port}/cfg/luckyround/android.json';

  Future<void> start() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((req) async {
      requests.add({
        'if-none-match': req.headers.value('if-none-match'),
        'if-modified-since': req.headers.value('if-modified-since'),
      });
      final res = req.response;
      if (status != 200) {
        res.statusCode = status;
      } else if (req.headers.value('if-none-match') == etag) {
        res.statusCode = 304;
      } else {
        res.headers.set('etag', etag);
        res.headers.set('last-modified', 'Mon, 07 Dec 2026 10:00:00 GMT');
        res.headers.contentType = ContentType.json;
        res.write(body is String ? body : jsonEncode(body));
      }
      await res.close();
    });
  }

  Future<void> stop() => server.close(force: true);
}

void main() {
  late FakeAdHub hub;
  late SharedPreferences prefs;
  late DateTime clock;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    hub = FakeAdHub();
    await hub.start();
    clock = DateTime(2026, 12, 20, 9);
  });

  tearDown(() => hub.stop());

  RemoteConfigService service() => RemoteConfigService(
        prefs: prefs,
        client: RemoteConfigClient(timeout: const Duration(seconds: 2)),
        url: hub.url,
        appCode: 'luckyround',
        platform: 'android',
        now: () => clock,
      );

  test('no cache and no server → embedded defaults', () async {
    final s = service()..loadCached();
    await hub.stop();
    await s.refresh();
    expect(s.value.source, ConfigSource.embedded);
    expect(s.value.economy.initialPoints, 10);
    expect(s.lastResult, isA<FetchFailed>());
  });

  test('downloads, caches, and sends ETag next time (304 keeps config)', () async {
    final s = service()..loadCached();
    await s.refresh();
    expect(s.value.source, ConfigSource.remote);
    expect(s.value.version, 12);
    expect(prefs.getString(RemoteConfigService.kEtag), '"v1"');
    expect(hub.requests.single['if-none-match'], isNull);

    // Fresh within ttl: no request at all.
    await s.refresh();
    expect(hub.requests, hasLength(1));

    // After ttl: conditional request → 304.
    clock = clock.add(const Duration(hours: 7));
    await s.refresh();
    expect(hub.requests, hasLength(2));
    expect(hub.requests.last['if-none-match'], '"v1"');
    expect(hub.requests.last['if-modified-since'], 'Mon, 07 Dec 2026 10:00:00 GMT');
    expect(s.lastResult, isA<FetchNotModified>());
    expect(s.value.version, 12);
    expect(s.isStale, isFalse, reason: '304 refreshes fetched_at');
  });

  test('a new process starts from the cache', () async {
    await service().refresh();
    final s2 = service()..loadCached();
    expect(s2.value.source, ConfigSource.cache);
    expect(s2.value.version, 12);
  });

  test('404 / 500 / timeout / bad JSON keep the last-known-good config', () async {
    final s = service()..loadCached();
    await s.refresh();
    for (final status in [404, 500]) {
      hub.status = status;
      await s.refresh(force: true);
      expect(s.lastResult, isA<FetchUnavailable>());
      expect(s.value.version, 12);
    }
    hub.status = 200;
    hub.etag = '"v2"';
    hub.body = '{broken json';
    await s.refresh(force: true);
    expect(s.lastResult, isA<FetchFailed>());
    expect(s.value.version, 12);
  });

  test('schema 3 or another app is ignored, cache kept', () async {
    final s = service()..loadCached();
    await s.refresh();
    hub.etag = '"v2"';
    hub.body = {...sampleJson(), 'schema': 3, 'version': 99};
    await s.refresh(force: true);
    expect(s.value.version, 12);
    expect(prefs.getString(RemoteConfigService.kEtag), '"v1"');
  });

  test('a changed document replaces the cache', () async {
    final s = service()..loadCached();
    await s.refresh();
    hub.etag = '"v2"';
    hub.body = {...sampleJson(), 'version': 13, 'maintenance': {'enabled': true, 'message': {'en': 'Down', 'vi': 'Bảo trì'}}};
    await s.refresh(force: true);
    expect(s.value.version, 13);
    expect(s.value.maintenance.enabled, isTrue);
    expect(prefs.getString(RemoteConfigService.kEtag), '"v2"');
  });

  test('corrupt cache is ignored', () async {
    SharedPreferences.setMockInitialValues({RemoteConfigService.kJson: '{nope'});
    prefs = await SharedPreferences.getInstance();
    final s = service()..loadCached();
    expect(s.value.source, ConfigSource.embedded);
  });

  test('times out quickly when the server hangs', () async {
    final slow = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    slow.listen((req) async {
      await Future<void>.delayed(const Duration(seconds: 5));
      await req.response.close();
    });
    final s = RemoteConfigService(
      prefs: prefs,
      client: RemoteConfigClient(timeout: const Duration(milliseconds: 500)),
      url: 'http://127.0.0.1:${slow.port}/cfg.json',
      appCode: 'luckyround',
      platform: 'android',
    );
    final sw = Stopwatch()..start();
    await s.refresh();
    expect(sw.elapsed, lessThan(const Duration(seconds: 3)));
    expect(s.lastResult, isA<FetchFailed>());
    await slow.close(force: true);
  });
}
