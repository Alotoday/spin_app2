import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:lucky_round/config/app_config.dart';
import 'package:lucky_round/services/remote_config/installation_id_service.dart';
import 'package:lucky_round/services/remote_config/remote_config_api.dart';
import 'package:lucky_round/services/remote_config/remote_config_cache.dart';
import 'package:lucky_round/services/remote_config/remote_config_models.dart';
import 'package:package_info_plus/package_info_plus.dart';

enum RemoteConfigSource { none, cache, network }

class RemoteConfigSnapshot {
  final RemoteConfig? config;
  final RemoteConfigSource source;

  /// Cache đã quá hạn: được giữ để chẩn đoán nhưng không được dùng cho quảng cáo.
  final bool isStale;

  const RemoteConfigSnapshot({
    required this.config,
    required this.source,
    required this.isStale,
  });

  static const RemoteConfigSnapshot empty = RemoteConfigSnapshot(
    config: null,
    source: RemoteConfigSource.none,
    isStale: false,
  );

  bool get isUsable => config != null && !isStale;
}

/// Điều phối fetch → validate → cache → phát tín hiệu cho phần còn lại của app.
///
/// `main()` không await network: [loadFromCache] chạy đồng bộ trước `runApp()`,
/// [refresh] chạy nền sau đó.
class RemoteConfigRepository {
  RemoteConfigRepository._privateConstructor();

  static final RemoteConfigRepository _instance =
      RemoteConfigRepository._privateConstructor();
  static RemoteConfigRepository get instance => _instance;

  final RemoteConfigApi _api = RemoteConfigApi();
  final ValueNotifier<RemoteConfigSnapshot> snapshot =
      ValueNotifier<RemoteConfigSnapshot>(RemoteConfigSnapshot.empty);

  Future<void>? _refreshFuture;

  /// Nạp cache đồng bộ trước, rồi fetch nền. Không bao giờ ném lỗi ra ngoài.
  Future<void> bootstrap() async {
    loadFromCache();
    await refresh();
  }

  RemoteConfigSnapshot loadFromCache() {
    final cached = RemoteConfigCache.instance.read();
    if (cached == null) {
      snapshot.value = RemoteConfigSnapshot.empty;
      return snapshot.value;
    }
    final parsed = _tryParse(cached.json);
    if (parsed == null) {
      snapshot.value = RemoteConfigSnapshot.empty;
      return snapshot.value;
    }
    snapshot.value = RemoteConfigSnapshot(
      config: parsed,
      source: RemoteConfigSource.cache,
      isStale: cached.isExpired,
    );
    return snapshot.value;
  }

  /// Gọi tối đa một lần mỗi phiên; các lời gọi chồng nhau dùng chung Future.
  Future<void> refresh() => _refreshFuture ??= _refresh();

  Future<void> _refresh() async {
    if (!Platform.isAndroid && !Platform.isIOS) return;

    try {
      final payload = await _buildPayload();
      final raw = await _api.fetchConfig(payload);
      final parsed = RemoteConfig.fromJson(raw);
      await _applyFreshConfig(raw: raw, parsed: parsed);
    } on RemoteConfigApiException catch (e) {
      if (e.invalidatesAdsCache) {
        await RemoteConfigCache.instance.invalidate();
        snapshot.value = RemoteConfigSnapshot.empty;
      }
      // 422/429/5xx/offline: giữ nguyên cache đang dùng.
    } on RemoteConfigFormatException {
      // Server đổi contract hoặc body sai: giữ nguyên cache đang dùng.
    } catch (_) {
      // Không để lỗi cấu hình làm hỏng luồng khởi động.
    }
  }

  Future<void> _applyFreshConfig({
    required Map<String, dynamic> raw,
    required RemoteConfig parsed,
  }) async {
    final access = parsed.ads.access;

    // `unknown`: không suy đoán. Chỉ được phục vụ quảng cáo bằng cache còn hạn
    // đến từ một response đã tin cậy trước đó; phần app_update vẫn lấy bản mới.
    if (access.status == AdsAccessStatus.unknown) {
      final cached = RemoteConfigCache.instance.read();
      if (cached != null && !cached.isExpired && cached.trustedSource) {
        final cachedParsed = _tryParse(cached.json);
        if (cachedParsed != null) {
          snapshot.value = RemoteConfigSnapshot(
            config: RemoteConfig(
              configVersion: parsed.configVersion,
              cacheTtlSec: parsed.cacheTtlSec,
              serverTime: parsed.serverTime,
              appUpdate: parsed.appUpdate,
              ads: cachedParsed.ads,
            ),
            source: RemoteConfigSource.cache,
            isStale: false,
          );
          return;
        }
      }
    }

    await RemoteConfigCache.instance.write(
      json: raw,
      cacheTtlSec: parsed.cacheTtlSec,
      trustedSource: access.isTrustedSource,
    );
    snapshot.value = RemoteConfigSnapshot(
      config: parsed,
      source: RemoteConfigSource.network,
      isStale: false,
    );
  }

  Future<ConfigRequestPayload> _buildPayload() async {
    final packageInfo = await PackageInfo.fromPlatform();
    final installationId = await InstallationIdService.instance.getOrCreate();
    final locale = PlatformDispatcher.instance.locale.toLanguageTag();

    return ConfigRequestPayload(
      appCode: AppConfig.appCode,
      platform: Platform.isAndroid ? 'android' : 'ios',
      applicationIdentifier: packageInfo.packageName,
      environment: kReleaseMode ? 'release' : 'debug',
      buildNumber: packageInfo.buildNumber,
      versionName: packageInfo.version,
      installationId: installationId,
      locale: locale.length > 16 ? locale.substring(0, 16) : locale,
    );
  }

  RemoteConfig? _tryParse(Map<String, dynamic> json) {
    try {
      return RemoteConfig.fromJson(json);
    } on RemoteConfigFormatException {
      return null;
    }
  }
}
