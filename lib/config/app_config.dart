import 'package:flutter/foundation.dart';

/// The single place for build-time app identity and endpoints.
///
/// `API_BASE_URL` / `APP_CODE` can be overridden per build:
///   flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8090/adhub
class AppConfig {
  const AppConfig._();

  static const String _apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://api.huongnguyenads.com',
  );

  static const String appCode = String.fromEnvironment(
    'APP_CODE',
    defaultValue: 'luckyround',
  );

  /// Base URL without trailing slash.
  static String get apiBaseUrl => _apiBaseUrl.endsWith('/')
      ? _apiBaseUrl.substring(0, _apiBaseUrl.length - 1)
      : _apiBaseUrl;

  static String get platform =>
      defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android';

  /// Static JSON published by AdHub (schema 2).
  static String get configUrl => '$apiBaseUrl/cfg/$appCode/$platform.json';

  /// Used when the remote config has no telemetry endpoint.
  static String get defaultEventsUrl => '$apiBaseUrl/api/v2/events';

  static const Duration configTimeout = Duration(seconds: 4);
  static const Duration eventsTimeout = Duration(seconds: 10);

  static const String androidPackage = 'com.alotoday.luckyround';
  static const String playStoreUrl =
      'https://play.google.com/store/apps/details?id=$androidPackage';
}
