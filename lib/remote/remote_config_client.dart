import 'dart:convert';

import 'package:dio/dio.dart';

sealed class FetchResult {
  const FetchResult();
}

class FetchUpdated extends FetchResult {
  final Object? json;
  final String? etag;
  final String? lastModified;
  const FetchUpdated(this.json, {this.etag, this.lastModified});
}

class FetchNotModified extends FetchResult {
  const FetchNotModified();
}

/// 404 or other non-success status: server has no config (AdHub not installed yet,
/// platform disabled...). The app keeps using cache/defaults.
class FetchUnavailable extends FetchResult {
  final int? statusCode;
  const FetchUnavailable(this.statusCode);
}

class FetchFailed extends FetchResult {
  final String reason;
  const FetchFailed(this.reason);
}

/// GET of the static config JSON with conditional request headers.
class RemoteConfigClient {
  final Dio _dio;

  RemoteConfigClient({Dio? dio, Duration timeout = const Duration(seconds: 4)})
      : _dio = dio ??
            Dio(BaseOptions(
              connectTimeout: timeout,
              receiveTimeout: timeout,
              sendTimeout: timeout,
              responseType: ResponseType.plain,
              followRedirects: true,
              validateStatus: (_) => true,
            ));

  Future<FetchResult> fetch(String url, {String? etag, String? lastModified}) async {
    try {
      final headers = <String, String>{'Accept': 'application/json'};
      if (etag != null && etag.isNotEmpty) headers['If-None-Match'] = etag;
      if (lastModified != null && lastModified.isNotEmpty) headers['If-Modified-Since'] = lastModified;
      final res = await _dio.get<String>(url, options: Options(headers: headers, responseType: ResponseType.plain, validateStatus: (_) => true));
      final code = res.statusCode ?? 0;
      if (code == 304) return const FetchNotModified();
      if (code != 200) return FetchUnavailable(code);
      final body = res.data ?? '';
      Object? json;
      try {
        json = jsonDecode(body);
      } on FormatException {
        return const FetchFailed('invalid_json');
      }
      return FetchUpdated(
        json,
        etag: res.headers.value('etag'),
        lastModified: res.headers.value('last-modified'),
      );
    } on DioException catch (e) {
      return FetchFailed(e.type.name);
    } catch (e) {
      return FetchFailed(e.runtimeType.toString());
    }
  }
}
