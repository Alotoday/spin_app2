/// Model của `POST /api/v1/config` theo `docs/openapi.yaml` (schema_version 1.x).
///
/// Nguyên tắc: parse khoan dung với kiểu số, nghiêm ngặt với enum và contract.
/// Enum lạ luôn rơi về nhánh fail-safe thay vì ném lỗi.
library;

enum AppUpdateDecision { none, optional, force, off }

enum AdsAccessStatus { trusted, limited, blocked, unknown, notRequired }

/// Response không dùng được (sai contract) — giữ nguyên cache cũ.
class RemoteConfigFormatException implements Exception {
  final String reason;
  const RemoteConfigFormatException(this.reason);

  @override
  String toString() => 'RemoteConfigFormatException: $reason';
}

class RemoteConfig {
  final int configVersion;
  final int cacheTtlSec;
  final int? serverTime;
  final AppUpdateConfig appUpdate;
  final AdsConfig ads;

  const RemoteConfig({
    required this.configVersion,
    required this.cacheTtlSec,
    required this.serverTime,
    required this.appUpdate,
    required this.ads,
  });

  static const int defaultCacheTtlSec = 21600;
  static const int minCacheTtlSec = 60;
  static const int maxCacheTtlSec = 86400;

  /// Thực hiện bước 2-8 của quy trình validate (bước 1 là HTTP status, bước 9
  /// là kiểm tra ad unit id, do `AdUnitResolver` thực thi khi quyết định load).
  factory RemoteConfig.fromJson(Map<String, dynamic> json) {
    if (json['success'] != true) {
      throw const RemoteConfigFormatException('success != true');
    }

    final schemaVersion = json['schema_version'];
    if (schemaVersion is! String || _majorOf(schemaVersion) != 1) {
      throw RemoteConfigFormatException(
        'unsupported schema_version: $schemaVersion',
      );
    }

    final ttl = _asInt(json['cache_ttl_sec']);
    final cacheTtlSec = (ttl == null || ttl <= 0)
        ? defaultCacheTtlSec
        : ttl.clamp(minCacheTtlSec, maxCacheTtlSec);

    final configVersion = _asInt(json['config_version']) ?? 0;

    return RemoteConfig(
      configVersion: configVersion < 0 ? 0 : configVersion,
      cacheTtlSec: cacheTtlSec,
      serverTime: _asInt(json['server_time']),
      appUpdate: AppUpdateConfig.fromJson(_asMap(json['app_update'])),
      ads: AdsConfig.fromJson(_asMap(json['ads'])),
    );
  }

  static int? _majorOf(String schemaVersion) {
    final head = schemaVersion.split('.').first;
    return int.tryParse(head);
  }
}

class AppUpdateConfig {
  final AppUpdateDecision decision;
  final String? storeUrl;
  final String? latestVersionName;
  final String? messageTitle;
  final String? messageBody;

  const AppUpdateConfig({
    required this.decision,
    required this.storeUrl,
    required this.latestVersionName,
    required this.messageTitle,
    required this.messageBody,
  });

  factory AppUpdateConfig.fromJson(Map<String, dynamic>? json) {
    if (json == null) {
      return const AppUpdateConfig(
        decision: AppUpdateDecision.none,
        storeUrl: null,
        latestVersionName: null,
        messageTitle: null,
        messageBody: null,
      );
    }
    final message = _asMap(json['message']);
    return AppUpdateConfig(
      decision: _decisionFrom(json['decision']),
      storeUrl: _asNonEmptyString(json['store_url']),
      latestVersionName: _asNonEmptyString(json['latest_version_name']),
      messageTitle: _asNonEmptyString(message?['title']),
      messageBody: _asNonEmptyString(message?['body']),
    );
  }

  /// Enum lạ → `none`: không bao giờ chặn người dùng vì giá trị không nhận diện được.
  static AppUpdateDecision _decisionFrom(Object? raw) {
    switch (raw) {
      case 'none':
        return AppUpdateDecision.none;
      case 'optional':
        return AppUpdateDecision.optional;
      case 'force':
        return AppUpdateDecision.force;
      case 'off':
        return AppUpdateDecision.off;
      default:
        return AppUpdateDecision.none;
    }
  }
}

class AdsAccess {
  final AdsAccessStatus status;
  final String? reasonCode;

  const AdsAccess({required this.status, required this.reasonCode});

  factory AdsAccess.fromJson(Map<String, dynamic>? json) {
    if (json == null) {
      return const AdsAccess(status: AdsAccessStatus.unknown, reasonCode: null);
    }
    return AdsAccess(
      status: _statusFrom(json['status']),
      reasonCode: _asNonEmptyString(json['reason_code']),
    );
  }

  /// Enum lạ → `unknown`: fail-safe theo hướng tắt quảng cáo.
  static AdsAccessStatus _statusFrom(Object? raw) {
    switch (raw) {
      case 'trusted':
        return AdsAccessStatus.trusted;
      case 'limited':
        return AdsAccessStatus.limited;
      case 'blocked':
        return AdsAccessStatus.blocked;
      case 'not_required':
        return AdsAccessStatus.notRequired;
      default:
        return AdsAccessStatus.unknown;
    }
  }

  bool get allowsServing =>
      status == AdsAccessStatus.trusted ||
      status == AdsAccessStatus.notRequired ||
      status == AdsAccessStatus.limited;

  /// Response đủ tin cậy để đánh dấu cache là last-known-good cho nhánh `unknown`.
  bool get isTrustedSource =>
      status == AdsAccessStatus.trusted ||
      status == AdsAccessStatus.notRequired;
}

class AdsConfig {
  final bool enabled;
  final AdsAccess access;
  final Map<String, AdUnitConfig> units;

  const AdsConfig({
    required this.enabled,
    required this.access,
    required this.units,
  });

  static const String rewardedKey = 'rewarded';

  factory AdsConfig.fromJson(Map<String, dynamic>? json) {
    if (json == null) {
      return const AdsConfig(
        enabled: false,
        access: AdsAccess(status: AdsAccessStatus.unknown, reasonCode: null),
        units: {},
      );
    }
    final rawUnits = _asMap(json['units']) ?? const {};
    final units = <String, AdUnitConfig>{};
    rawUnits.forEach((key, value) {
      final unit = _asMap(value);
      if (unit != null) units[key] = AdUnitConfig.fromJson(unit);
    });
    return AdsConfig(
      enabled: json['enabled'] == true,
      access: AdsAccess.fromJson(_asMap(json['access'])),
      units: units,
    );
  }

  AdUnitConfig? get rewarded => units[rewardedKey];
}

class AdUnitConfig {
  final String adUnitId;
  final int firstDelaySec;
  final int cooldownSec;
  final int? dailyCap;
  final int? sessionCap;
  final int maxRetry;
  final int retryDelaySec;
  final bool requireUserAction;

  const AdUnitConfig({
    required this.adUnitId,
    required this.firstDelaySec,
    required this.cooldownSec,
    required this.dailyCap,
    required this.sessionCap,
    required this.maxRetry,
    required this.retryDelaySec,
    required this.requireUserAction,
  });

  factory AdUnitConfig.fromJson(Map<String, dynamic> json) {
    return AdUnitConfig(
      adUnitId: _asNonEmptyString(json['ad_unit_id']) ?? '',
      firstDelaySec: _asNonNegativeInt(json['first_delay_sec']),
      cooldownSec: _asNonNegativeInt(json['cooldown_sec']),
      dailyCap: _asNullableCap(json['daily_cap']),
      sessionCap: _asNullableCap(json['session_cap']),
      maxRetry: _asNonNegativeInt(json['max_retry']),
      retryDelaySec: _asNonNegativeInt(json['retry_delay_sec']),
      requireUserAction: json['require_user_action'] == true,
    );
  }
}

Map<String, dynamic>? _asMap(Object? raw) {
  if (raw is Map<String, dynamic>) return raw;
  if (raw is Map) return raw.map((k, v) => MapEntry(k.toString(), v));
  return null;
}

int? _asInt(Object? raw) {
  if (raw is int) return raw;
  if (raw is double) return raw.round();
  if (raw is String) return int.tryParse(raw);
  return null;
}

int _asNonNegativeInt(Object? raw) {
  final value = _asInt(raw) ?? 0;
  return value < 0 ? 0 : value;
}

int? _asNullableCap(Object? raw) {
  final value = _asInt(raw);
  if (value == null) return null;
  return value < 0 ? 0 : value;
}

String? _asNonEmptyString(Object? raw) {
  if (raw is! String) return null;
  final trimmed = raw.trim();
  return trimmed.isEmpty ? null : trimmed;
}
