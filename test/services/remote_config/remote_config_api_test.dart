import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucky_round/services/remote_config/remote_config_api.dart';

/// Adapter giả: trả về status/body cố định hoặc ném DioException để mô phỏng
/// timeout/mất mạng, không mở kết nối thật.
class FakeAdapter implements HttpClientAdapter {
  FakeAdapter({this.statusCode = 200, this.body, this.throwing});

  final int statusCode;
  final Object? body;
  final DioException? throwing;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (throwing != null) throw throwing!;
    return ResponseBody.fromString(
      body == null ? '' : jsonEncode(body),
      statusCode,
      headers: <String, List<String>>{
        Headers.contentTypeHeader: <String>[Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

RemoteConfigApi apiWith(FakeAdapter adapter) {
  final Dio dio = Dio(
    BaseOptions(
      baseUrl: 'https://example.invalid',
      validateStatus: (int? status) => status != null && status < 500,
    ),
  );
  dio.httpClientAdapter = adapter;
  return RemoteConfigApi(dio: dio);
}

const ConfigRequestPayload payload = ConfigRequestPayload(
  appCode: 'luckyround',
  platform: 'android',
  applicationIdentifier: 'com.alotoday.luckyround',
  environment: 'debug',
  buildNumber: '2',
  versionName: '1.0.1',
  installationId: 'test-installation-id',
  locale: 'vi-VN',
);

Future<RemoteConfigApiException> captureError(RemoteConfigApi api) async {
  try {
    await api.fetchConfig(payload);
  } on RemoteConfigApiException catch (e) {
    return e;
  }
  fail('fetchConfig lẽ ra phải ném RemoteConfigApiException');
}

void main() {
  test('payload không gửi field thừa và bỏ hẳn khoá integrity_token', () {
    final Map<String, dynamic> json = payload.toJson();
    expect(json.containsKey('integrity_token'), isFalse);
    expect(json.keys.toSet(), <String>{
      'app_code',
      'platform',
      'application_identifier',
      'environment',
      'build_number',
      'version_name',
      'installation_id',
      'locale',
    });
  });

  test('200 trả về body JSON thô', () async {
    final RemoteConfigApi api = apiWith(
      FakeAdapter(body: <String, dynamic>{'success': true, 'x': 1}),
    );
    final Map<String, dynamic> raw = await api.fetchConfig(payload);
    expect(raw['success'], true);
  });

  test('403 app_disabled → vô hiệu hoá cache ads', () async {
    final RemoteConfigApiException e = await captureError(
      apiWith(
        FakeAdapter(
          statusCode: 403,
          body: <String, dynamic>{
            'error': <String, dynamic>{'code': 'app_disabled'},
          },
        ),
      ),
    );
    expect(e.kind, RemoteConfigErrorKind.appDisabled);
    expect(e.errorCode, 'app_disabled');
    expect(e.invalidatesAdsCache, isTrue);
  });

  test('404 app_not_found → vô hiệu hoá cache ads', () async {
    final RemoteConfigApiException e = await captureError(
      apiWith(FakeAdapter(statusCode: 404)),
    );
    expect(e.kind, RemoteConfigErrorKind.appNotFound);
    expect(e.invalidatesAdsCache, isTrue);
  });

  test('422/429/5xx/timeout → GIỮ nguyên cache đang dùng', () async {
    final List<RemoteConfigApiException> errors = <RemoteConfigApiException>[
      await captureError(apiWith(FakeAdapter(statusCode: 422))),
      await captureError(apiWith(FakeAdapter(statusCode: 429))),
      await captureError(
        apiWith(
          FakeAdapter(
            throwing: DioException(
              requestOptions: RequestOptions(path: '/'),
              response: Response<dynamic>(
                requestOptions: RequestOptions(path: '/'),
                statusCode: 503,
              ),
              type: DioExceptionType.badResponse,
            ),
          ),
        ),
      ),
      await captureError(
        apiWith(
          FakeAdapter(
            throwing: DioException(
              requestOptions: RequestOptions(path: '/'),
              type: DioExceptionType.connectionTimeout,
            ),
          ),
        ),
      ),
    ];

    expect(
      errors.map((RemoteConfigApiException e) => e.kind).toList(),
      <RemoteConfigErrorKind>[
        RemoteConfigErrorKind.validation,
        RemoteConfigErrorKind.rateLimit,
        RemoteConfigErrorKind.server,
        RemoteConfigErrorKind.network,
      ],
    );
    for (final RemoteConfigApiException e in errors) {
      expect(e.invalidatesAdsCache, isFalse);
    }
  });

  test('200 nhưng body không phải object JSON → malformed', () async {
    final RemoteConfigApiException e = await captureError(
      apiWith(FakeAdapter(body: <int>[1, 2, 3])),
    );
    expect(e.kind, RemoteConfigErrorKind.malformed);
  });
}
