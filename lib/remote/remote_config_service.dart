import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:lucky_round/config/app_config.dart';
import 'package:lucky_round/remote/remote_config.dart';
import 'package:lucky_round/remote/remote_config_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Loads the last-known-good config from SharedPreferences at startup, then
/// refreshes it in the background (never blocking the UI). Failures are silent:
/// the app always has a usable [RemoteConfig] (remote → cache → defaults).
class RemoteConfigService {
  static const kJson = 'rc2_json';
  static const kEtag = 'rc2_etag';
  static const kLastModified = 'rc2_last_modified';
  static const kFetchedAt = 'rc2_fetched_at_ms';

  final SharedPreferences prefs;
  final RemoteConfigClient client;
  final String url;
  final String appCode;
  final String platform;
  final DateTime Function() now;

  final ValueNotifier<RemoteConfig> current = ValueNotifier(RemoteConfig.defaults);

  /// Last outcome, for diagnostics/tests.
  FetchResult? lastResult;
  Future<void>? _inFlight;

  RemoteConfigService({
    required this.prefs,
    RemoteConfigClient? client,
    String? url,
    String? appCode,
    String? platform,
    DateTime Function()? now,
  })  : client = client ?? RemoteConfigClient(timeout: AppConfig.configTimeout),
        url = url ?? AppConfig.configUrl,
        appCode = appCode ?? AppConfig.appCode,
        platform = platform ?? AppConfig.platform,
        now = now ?? DateTime.now;

  RemoteConfig get value => current.value;

  /// Synchronous: cache or defaults.
  void loadCached() {
    final raw = prefs.getString(kJson);
    if (raw == null) return;
    try {
      final parsed = RemoteConfig.tryParse(jsonDecode(raw), appCode: appCode, platform: platform, source: ConfigSource.cache);
      if (parsed != null) current.value = parsed;
    } catch (_) {
      // Corrupt cache: ignore, defaults stay.
    }
  }

  bool get isStale {
    final at = prefs.getInt(kFetchedAt);
    if (at == null) return true;
    final age = now().millisecondsSinceEpoch - at;
    return age < 0 || age >= value.ttlSec * 1000;
  }

  /// Fetches unless the cache is still fresh. Concurrent calls share one request.
  Future<void> refresh({bool force = false}) {
    if (!force && !isStale) return Future.value();
    return _inFlight ??= _refresh().whenComplete(() => _inFlight = null);
  }

  Future<void> _refresh() async {
    final hasCache = prefs.getString(kJson) != null;
    final result = await client.fetch(
      url,
      etag: hasCache ? prefs.getString(kEtag) : null,
      lastModified: hasCache ? prefs.getString(kLastModified) : null,
    );
    lastResult = result;
    switch (result) {
      case FetchUpdated(:final json, :final etag, :final lastModified):
        final parsed = RemoteConfig.tryParse(json, appCode: appCode, platform: platform);
        if (parsed == null) return; // wrong schema/app: keep last-known-good
        await prefs.setString(kJson, jsonEncode(json));
        if (etag != null) {
          await prefs.setString(kEtag, etag);
        } else {
          await prefs.remove(kEtag);
        }
        if (lastModified != null) {
          await prefs.setString(kLastModified, lastModified);
        } else {
          await prefs.remove(kLastModified);
        }
        await prefs.setInt(kFetchedAt, now().millisecondsSinceEpoch);
        current.value = parsed;
      case FetchNotModified():
        await prefs.setInt(kFetchedAt, now().millisecondsSinceEpoch);
        if (current.value.source == ConfigSource.cache) {
          current.value = current.value.withSource(ConfigSource.remote);
        }
      case FetchUnavailable():
      case FetchFailed():
        break; // keep cache/defaults, try again next time
    }
  }
}
