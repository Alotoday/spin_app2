import 'dart:convert';

import 'package:lucky_round/main.dart';

class CachedRemoteConfig {
  final Map<String, dynamic> json;
  final int expiresAtMillis;
  final bool trustedSource;

  const CachedRemoteConfig({
    required this.json,
    required this.expiresAtMillis,
    required this.trustedSource,
  });

  bool get isExpired =>
      DateTime.now().millisecondsSinceEpoch >= expiresAtMillis;
}

/// Cache last-known-good. Chỉ được ghi sau khi response đã qua validate.
/// Không bao giờ lưu `integrity_token`.
class RemoteConfigCache {
  const RemoteConfigCache._privateConstructor();

  static const RemoteConfigCache _instance =
      RemoteConfigCache._privateConstructor();
  static RemoteConfigCache get instance => _instance;

  static const String configJsonKey = 'REMOTE_CONFIG_JSON';
  static const String expiresAtKey = 'REMOTE_CONFIG_EXPIRES_AT';
  static const String fetchedAtKey = 'REMOTE_CONFIG_FETCHED_AT';
  static const String trustedKey = 'REMOTE_CONFIG_TRUSTED';

  /// Đọc đồng bộ để `main()` không phải await network trước `runApp()`.
  CachedRemoteConfig? read() {
    final raw = sharedPrefs.getString(configJsonKey);
    if (raw == null || raw.isEmpty) return null;

    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      return null;
    }
    if (decoded is! Map) return null;

    return CachedRemoteConfig(
      json: decoded.map((k, v) => MapEntry(k.toString(), v)),
      expiresAtMillis: sharedPrefs.getInt(expiresAtKey) ?? 0,
      trustedSource: sharedPrefs.getBool(trustedKey) ?? false,
    );
  }

  Future<void> write({
    required Map<String, dynamic> json,
    required int cacheTtlSec,
    required bool trustedSource,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await sharedPrefs.setString(configJsonKey, jsonEncode(json));
    await sharedPrefs.setInt(expiresAtKey, now + cacheTtlSec * 1000);
    await sharedPrefs.setInt(fetchedAtKey, now);
    await sharedPrefs.setBool(trustedKey, trustedSource);
  }

  /// Dùng khi server trả 403/404: cache cũ không được phép tiếp tục phục vụ ads.
  Future<void> invalidate() async {
    await sharedPrefs.remove(configJsonKey);
    await sharedPrefs.remove(expiresAtKey);
    await sharedPrefs.remove(trustedKey);
  }
}
