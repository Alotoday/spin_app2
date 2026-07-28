import 'package:dio/dio.dart';
import 'package:lucky_round/config/app_config.dart';

/// Phân loại lỗi để repository quyết định giữ hay vô hiệu hoá cache.
enum RemoteConfigErrorKind {
  /// 403 `app_disabled` — server ra lệnh dừng phục vụ quảng cáo.
  appDisabled,

  /// 404 `app_not_found` — sai app_code/package/platform.
  appNotFound,

  /// 422 — lỗi phía client, không retry vòng lặp.
  validation,

  /// 429 — rate limit.
  rateLimit,

  /// 5xx.
  server,

  /// Timeout, mất mạng, DNS…
  network,

  /// Body không parse được hoặc sai contract.
  malformed,
}

class RemoteConfigApiException implements Exception {
  final RemoteConfigErrorKind kind;
  final int? statusCode;
  final String? errorCode;

  const RemoteConfigApiException(this.kind, {this.statusCode, this.errorCode});

  /// Server chủ động từ chối phục vụ → cache ads phải bị vô hiệu hoá.
  bool get invalidatesAdsCache =>
      kind == RemoteConfigErrorKind.appDisabled ||
      kind == RemoteConfigErrorKind.appNotFound;

  @override
  String toString() =>
      'RemoteConfigApiException(${kind.name}, status: $statusCode, code: $errorCode)';
}

class ConfigRequestPayload {
  final String appCode;
  final String platform;
  final String applicationIdentifier;
  final String environment;
  final String buildNumber;
  final String? versionName;
  final String installationId;
  final String locale;

  const ConfigRequestPayload({
    required this.appCode,
    required this.platform,
    required this.applicationIdentifier,
    required this.environment,
    required this.buildNumber,
    required this.versionName,
    required this.installationId,
    required this.locale,
  });

  /// `ConfigRequest` khai báo `additionalProperties: false` — gửi dư field là 422.
  /// `integrity_token` bị bỏ hẳn khoá khi chưa dùng Play Integrity.
  Map<String, dynamic> toJson() {
    return {
      'app_code': appCode,
      'platform': platform,
      'application_identifier': applicationIdentifier,
      'environment': environment,
      'build_number': buildNumber,
      if (versionName != null && versionName!.isNotEmpty)
        'version_name': versionName,
      'installation_id': installationId,
      'locale': locale,
    };
  }
}

class RemoteConfigApi {
  RemoteConfigApi({Dio? dio}) : _dio = dio ?? _createDio();

  final Dio _dio;

  static Dio _createDio() {
    return Dio(
      BaseOptions(
        baseUrl: AppConfig.baseUrl,
        connectTimeout: AppConfig.connectTimeout,
        sendTimeout: AppConfig.sendTimeout,
        receiveTimeout: AppConfig.receiveTimeout,
        responseType: ResponseType.json,
        headers: const {
          'Accept': 'application/json',
          'Content-Type': 'application/json',
        },
        validateStatus: (status) => status != null && status < 500,
      ),
    );
  }

  /// Trả về body JSON thô của response 200. Mọi trường hợp khác ném
  /// [RemoteConfigApiException].
  Future<Map<String, dynamic>> fetchConfig(ConfigRequestPayload payload) async {
    late final Response<dynamic> response;
    try {
      response = await _dio.post<dynamic>(
        AppConfig.configPath,
        data: payload.toJson(),
      );
    } on DioException catch (e) {
      throw _mapDioException(e);
    } catch (_) {
      throw const RemoteConfigApiException(RemoteConfigErrorKind.network);
    }

    final status = response.statusCode ?? 0;
    if (status != 200) {
      throw RemoteConfigApiException(
        _kindFromStatus(status),
        statusCode: status,
        errorCode: _errorCodeOf(response.data),
      );
    }

    final data = response.data;
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return data.map((k, v) => MapEntry(k.toString(), v));
    throw const RemoteConfigApiException(RemoteConfigErrorKind.malformed);
  }

  static RemoteConfigApiException _mapDioException(DioException e) {
    final status = e.response?.statusCode;
    if (status != null) {
      return RemoteConfigApiException(
        _kindFromStatus(status),
        statusCode: status,
        errorCode: _errorCodeOf(e.response?.data),
      );
    }
    return const RemoteConfigApiException(RemoteConfigErrorKind.network);
  }

  static RemoteConfigErrorKind _kindFromStatus(int status) {
    if (status == 403) return RemoteConfigErrorKind.appDisabled;
    if (status == 404) return RemoteConfigErrorKind.appNotFound;
    if (status == 422) return RemoteConfigErrorKind.validation;
    if (status == 429) return RemoteConfigErrorKind.rateLimit;
    if (status >= 500) return RemoteConfigErrorKind.server;
    return RemoteConfigErrorKind.malformed;
  }

  static String? _errorCodeOf(Object? data) {
    if (data is! Map) return null;
    final error = data['error'];
    if (error is! Map) return null;
    final code = error['code'];
    return code is String ? code : null;
  }
}
