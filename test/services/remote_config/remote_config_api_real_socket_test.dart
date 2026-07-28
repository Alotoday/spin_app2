import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucky_round/services/remote_config/remote_config_api.dart';

/// Khác với `remote_config_api_test.dart` (dùng adapter giả), các test ở đây mở
/// socket thật qua adapter mặc định của Dio để xác nhận timeout và lỗi DNS thật
/// được quy về [RemoteConfigErrorKind.network] — tức là cache đang dùng được giữ
/// nguyên. Không phụ thuộc internet: `.invalid` luôn NXDOMAIN (RFC 2606) và
/// 10.255.255.1 là địa chỉ không định tuyến được.
RemoteConfigApi realSocketApi(String baseUrl, Duration timeout) {
  return RemoteConfigApi(
    dio: Dio(
      BaseOptions(
        baseUrl: baseUrl,
        connectTimeout: timeout,
        sendTimeout: timeout,
        receiveTimeout: timeout,
        validateStatus: (int? status) => status != null && status < 500,
      ),
    ),
  );
}

const ConfigRequestPayload payload = ConfigRequestPayload(
  appCode: 'luckyround',
  platform: 'android',
  applicationIdentifier: 'com.alotoday.luckyround',
  environment: 'release',
  buildNumber: '2',
  versionName: '1.0.1',
  installationId: 'qa-real-socket',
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
  test(
    'connect timeout thật (host không định tuyến) → network, giữ cache',
    () async {
      final RemoteConfigApiException e = await captureError(
        realSocketApi(
          'http://10.255.255.1:81',
          const Duration(milliseconds: 300),
        ),
      );
      expect(e.kind, RemoteConfigErrorKind.network);
      expect(e.invalidatesAdsCache, isFalse);
    },
    timeout: const Timeout(Duration(seconds: 30)),
  );

  test(
    'lỗi phân giải DNS thật → network, giữ cache',
    () async {
      final RemoteConfigApiException e = await captureError(
        realSocketApi(
          'https://config.huongnguyenads.invalid',
          const Duration(seconds: 5),
        ),
      );
      expect(e.kind, RemoteConfigErrorKind.network);
      expect(e.invalidatesAdsCache, isFalse);
    },
    timeout: const Timeout(Duration(seconds: 30)),
  );

  test(
    'kết nối bị từ chối thật (cổng đóng trên loopback) → network',
    () async {
      final RemoteConfigApiException e = await captureError(
        realSocketApi('http://127.0.0.1:1', const Duration(seconds: 5)),
      );
      expect(e.kind, RemoteConfigErrorKind.network);
      expect(e.invalidatesAdsCache, isFalse);
    },
    timeout: const Timeout(Duration(seconds: 30)),
  );
}
