# TÀI LIỆU TÍCH HỢP ADMOB REMOTE CONFIG API CHO FLUTTER

**Phiên bản tài liệu:** 1.0  
**Backend API:** v1.0.0  
**Base URL production:** `https://api.huongnguyenads.com`  
**Đối tượng sử dụng:** Lập trình viên Flutter Android/iOS

---

## 1. Mục tiêu

Tài liệu này hướng dẫn tích hợp ứng dụng Flutter với AdMob Remote Config API để:

- lấy cấu hình quảng cáo theo đúng app và nền tảng;
- nhận Ad Unit ID và các giới hạn `first_delay`, `cooldown`, `daily_cap`, `session_cap`;
- nhận quyết định cập nhật ứng dụng `none`, `optional`, `force`, `off`;
- gửi telemetry của app về dashboard;
- hỗ trợ Play Integrity token khi chính sách Integrity được bật;
- vận hành an toàn khi API lỗi hoặc mất mạng.

API không dùng API key tĩnh. Ứng dụng được nhận diện bằng bộ ba:

```text
app_code + platform + application_identifier
```

Không được nhúng tài khoản admin, mật khẩu database, APP_KEY, HMAC key hoặc service-account JSON vào ứng dụng Flutter.

## 2. Luồng tích hợp khuyến nghị

```text
Khởi động app
  -> lấy/tạo installation_id cố định cho lần cài đặt
  -> lấy package name, version, build number, locale
  -> xử lý UMP consent
  -> lấy Play Integrity token nếu policy yêu cầu
  -> POST /api/v1/config
  -> xử lý app_update
  -> kiểm tra ads.enabled + ads.access.status
  -> cache cấu hình theo cache_ttl_sec
  -> tải quảng cáo bằng google_mobile_ads
  -> thực thi delay/cooldown/cap ở phía Flutter
  -> gửi telemetry theo batch, best-effort
```

## 3. Cấu hình trên Admin trước khi tích hợp

1. Tạo **Apps** với `app_code` duy nhất.
2. Tạo **App Platforms** cho Android/iOS với package name hoặc bundle ID chính xác.
3. Tạo **Ad Units** theo format cần dùng.
4. Cấu hình **App Updates**.
5. Cấu hình **Integrity Policies** và **Credentials** nếu dùng Play Integrity.
6. Đảm bảo app/platform đang Active/Enabled.

Ví dụ:

```text
App name: Solar Cost Calculator
app_code: solar_cost
platform: android
application_identifier: com.tungnguyenads.solar
```

## 4. Danh sách endpoint

| Method | Endpoint | Mục đích |
|---|---|---|
| POST | `/api/v1/config` | Lấy remote config cho một app platform |
| POST | `/api/v1/events/batch` | Gửi tối đa 50 telemetry events |
| GET | `/health/live` | Kiểm tra process đang hoạt động |
| GET | `/health/ready` | Kiểm tra API và database sẵn sàng |

## 5. POST /api/v1/config

### 5.1 Request

```json
{
  "app_code": "solar_cost",
  "platform": "android",
  "application_identifier": "com.tungnguyenads.solar",
  "environment": "release",
  "build_number": "42",
  "version_name": "1.4.2",
  "installation_id": "3f2504e0-4f89-41d3-9a0c-0305e82c3301",
  "locale": "vi-VN",
  "integrity_token": null
}
```

### 5.2 Field rules

| Field | Bắt buộc | Quy tắc |
|---|---:|---|
| `app_code` | Có | Chuỗi ≤64; chỉ chữ, số, `.`, `_`, `-` |
| `platform` | Có | `android` hoặc `ios` |
| `application_identifier` | Có | Android package name hoặc iOS bundle ID; ≤255 |
| `environment` | Có | `debug` hoặc `release` |
| `build_number` | Có | Chuỗi ≤32; Android là số nguyên; iOS là 1-3 nhóm số |
| `version_name` | Không | Chuỗi ≤64 |
| `installation_id` | Có | UUID v4 ổn định cho lần cài đặt |
| `locale` | Có | Chuỗi ≤16, ví dụ `vi`, `vi-VN`, `en-US` |
| `integrity_token` | Không | Chuỗi ≤20000; token thô không được server lưu/log |

Không gửi field ngoài danh sách trên vì endpoint sẽ trả validation error.

### 5.3 Success response

```json
{
  "success": true,
  "schema_version": "1.0",
  "config_version": 12,
  "server_time": 1784710800,
  "cache_ttl_sec": 21600,
  "app_update": {
    "decision": "none",
    "store_url": "https://play.google.com/store/apps/details?id=com.tungnguyenads.solar",
    "latest_version_name": "1.4.2",
    "message": null
  },
  "ads": {
    "enabled": true,
    "access": {
      "status": "trusted",
      "reason_code": null
    },
    "units": {
      "rewarded": {
        "ad_unit_id": "ca-app-pub-xxxxxxxxxxxxxxxx/yyyyyyyyyy",
        "first_delay_sec": 240,
        "cooldown_sec": 1800,
        "daily_cap": 10,
        "session_cap": 1,
        "max_retry": 3,
        "retry_delay_sec": 5,
        "require_user_action": true
      }
    }
  }
}
```

### 5.4 App update decisions

| decision | Xử lý phía Flutter |
|---|---|
| `none` | Không hiện cập nhật |
| `optional` | Hiện dialog/màn hình có nút Cập nhật và Để sau |
| `force` | Chặn tiếp tục sử dụng; mở store; không tải quảng cáo |
| `off` | Tắt chức năng kiểm tra cập nhật |

Khi `force`, server đặt `ads.enabled=false`, reason `force_update`, và không trả production Ad Unit ID.

### 5.5 Ads access statuses

| status | Xử lý |
|---|---|
| `trusted` | Có thể sử dụng config quảng cáo được trả về |
| `not_required` | Integrity không bắt buộc; có thể dùng config |
| `limited` | Hạn chế theo policy; chỉ dùng những gì API trả về |
| `blocked` | Không tải/hiển thị quảng cáo |
| `unknown` | Fail-safe: không tự suy đoán production ID; dùng cache hợp lệ hoặc tắt ads |

### 5.6 Ad unit config

Các key có thể xuất hiện trong `ads.units`:

```text
banner
native
app_open
interstitial
rewarded
rewarded_interstitial
```

`daily_cap` và `session_cap` là giới hạn advisory: ứng dụng Flutter phải tự đếm và thực thi.

### 5.7 Error responses

| HTTP | error.code / tình huống | Xử lý khuyến nghị |
|---:|---|---|
| 403 | `app_disabled` | Tắt ads; ghi log tối giản |
| 404 | `app_not_found` | Kiểm tra app_code/package/platform; không fallback sang app khác |
| 422 | `invalid_build_number` | Sửa build number gửi lên |
| 422 | validation | Kiểm tra field thiếu, sai enum, UUID hoặc field dư |
| 429 | rate limited | Backoff; dùng cache; không retry liên tục |
| 5xx/network | API tạm lỗi | Dùng cache còn hạn; nếu không có thì tắt ads, app chính vẫn chạy |

## 6. POST /api/v1/events/batch

### 6.1 Request

```json
{
  "app_code": "solar_cost",
  "platform": "android",
  "application_identifier": "com.tungnguyenads.solar",
  "environment": "release",
  "installation_id": "3f2504e0-4f89-41d3-9a0c-0305e82c3301",
  "events": [
    {
      "event_id": "f52a4a8a-2106-4c1b-83aa-4d9d217a2af0",
      "event_type": "ad_impression",
      "occurred_at": "2026-07-22T12:00:00.000Z",
      "session_id": "6330fe61-2f03-4d88-8d29-adc443ac1a77",
      "format": "rewarded",
      "metadata": {"placement": "unlock_result"},
      "app_version": "1.4.2",
      "build_number": "42"
    }
  ]
}
```

### 6.2 Quy tắc

- Tối đa 50 events/batch.
- `event_id` phải là UUID và duy nhất; event trùng bị bỏ qua.
- `occurred_at` dùng UTC ISO-8601.
- `metadata` chỉ dùng scalar, tối đa 20 key, giá trị ngắn.
- Telemetry là best-effort, không được làm app crash hoặc chặn luồng quảng cáo.

### 6.3 Response

```json
{
  "success": true,
  "schema_version": "1.0",
  "accepted": 3,
  "duplicates": 1
}
```

### 6.4 Event types hợp lệ

```text
config_requested, config_succeeded, config_failed
ad_load_requested, ad_loaded, ad_load_failed
ad_show_requested, ad_impression, ad_show_failed, ad_dismissed
reward_earned
ad_blocked_consent, ad_blocked_cooldown, ad_blocked_daily_cap
ad_blocked_session_cap, ad_blocked_integrity, ad_blocked_server
update_prompt_shown, update_clicked, update_later, force_update_shown
integrity_trusted, integrity_limited, integrity_blocked, integrity_error
```

Không gửi `ad_clicked` trong API v1.0.

## 7. Health endpoints

```bash
curl https://api.huongnguyenads.com/health/live
curl https://api.huongnguyenads.com/health/ready
```

Expected:

```json
{"status":"ok"}
```

Ready response:

```json
{"status":"ok","checks":{"database":"ok"}}
```

## 8. Flutter dependencies

```yaml
dependencies:
  dio: ^5.0.0
  package_info_plus: ^8.0.0
  shared_preferences: ^2.0.0
  uuid: ^4.0.0
  url_launcher: ^6.0.0
  google_mobile_ads: ^9.0.0
```

Dùng version tương thích với Flutter/Dart của dự án. Không cần ép đúng version ví dụ nếu dự án đã khóa dependency khác.

## 9. Cấu trúc thư mục đề xuất

```text
lib/
  core/
    ads_remote/
      admob_remote_api.dart
      admob_remote_models.dart
      admob_remote_repository.dart
      installation_id_service.dart
      telemetry_service.dart
  features/
    app_update/
    ads/
```

## 10. Mã Flutter tham khảo hoàn chỉnh

### 10.1 installation_id_service.dart

```dart
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

class InstallationIdService {
  static const _key = 'admob_installation_id';
  static const _uuid = Uuid();

  Future<String> getOrCreate() async {
    final prefs = await SharedPreferences.getInstance();
    final existing = prefs.getString(_key);
    if (existing != null && existing.isNotEmpty) return existing;

    final created = _uuid.v4();
    await prefs.setString(_key, created);
    return created;
  }
}
```

### 10.2 admob_remote_models.dart

```dart
class AdUnitRemoteConfig {
  const AdUnitRemoteConfig({
    required this.adUnitId,
    required this.firstDelaySec,
    required this.cooldownSec,
    required this.maxRetry,
    required this.retryDelaySec,
    required this.requireUserAction,
    this.dailyCap,
    this.sessionCap,
  });

  final String adUnitId;
  final int firstDelaySec;
  final int cooldownSec;
  final int? dailyCap;
  final int? sessionCap;
  final int maxRetry;
  final int retryDelaySec;
  final bool requireUserAction;

  factory AdUnitRemoteConfig.fromJson(Map<String, dynamic> json) {
    return AdUnitRemoteConfig(
      adUnitId: json['ad_unit_id']?.toString() ?? '',
      firstDelaySec: _toInt(json['first_delay_sec']),
      cooldownSec: _toInt(json['cooldown_sec']),
      dailyCap: _toNullableInt(json['daily_cap']),
      sessionCap: _toNullableInt(json['session_cap']),
      maxRetry: _toInt(json['max_retry']),
      retryDelaySec: _toInt(json['retry_delay_sec']),
      requireUserAction: json['require_user_action'] == true,
    );
  }
}

class AppUpdateRemoteConfig {
  const AppUpdateRemoteConfig({
    required this.decision,
    this.storeUrl,
    this.latestVersionName,
    this.title,
    this.body,
  });

  final String decision;
  final String? storeUrl;
  final String? latestVersionName;
  final String? title;
  final String? body;

  factory AppUpdateRemoteConfig.fromJson(Map<String, dynamic> json) {
    final message = json['message'];
    final messageMap = message is Map
        ? Map<String, dynamic>.from(message)
        : const <String, dynamic>{};

    return AppUpdateRemoteConfig(
      decision: json['decision']?.toString() ?? 'none',
      storeUrl: json['store_url']?.toString(),
      latestVersionName: json['latest_version_name']?.toString(),
      title: messageMap['title']?.toString(),
      body: messageMap['body']?.toString(),
    );
  }
}

class AdMobRemoteConfig {
  const AdMobRemoteConfig({
    required this.configVersion,
    required this.cacheTtlSec,
    required this.appUpdate,
    required this.adsEnabled,
    required this.accessStatus,
    required this.reasonCode,
    required this.units,
  });

  final int configVersion;
  final int cacheTtlSec;
  final AppUpdateRemoteConfig appUpdate;
  final bool adsEnabled;
  final String accessStatus;
  final String? reasonCode;
  final Map<String, AdUnitRemoteConfig> units;

  factory AdMobRemoteConfig.fromJson(Map<String, dynamic> json) {
    final update = Map<String, dynamic>.from(json['app_update'] as Map);
    final ads = Map<String, dynamic>.from(json['ads'] as Map);
    final access = Map<String, dynamic>.from(ads['access'] as Map);
    final rawUnits = ads['units'] is Map
        ? Map<String, dynamic>.from(ads['units'] as Map)
        : <String, dynamic>{};

    final parsedUnits = <String, AdUnitRemoteConfig>{};
    for (final entry in rawUnits.entries) {
      if (entry.value is Map) {
        parsedUnits[entry.key] = AdUnitRemoteConfig.fromJson(
          Map<String, dynamic>.from(entry.value as Map),
        );
      }
    }

    return AdMobRemoteConfig(
      configVersion: _toInt(json['config_version']),
      cacheTtlSec: _toInt(json['cache_ttl_sec']),
      appUpdate: AppUpdateRemoteConfig.fromJson(update),
      adsEnabled: ads['enabled'] == true,
      accessStatus: access['status']?.toString() ?? 'unknown',
      reasonCode: access['reason_code']?.toString(),
      units: parsedUnits,
    );
  }

  bool get mayLoadAds =>
      adsEnabled &&
      (accessStatus == 'trusted' || accessStatus == 'not_required');
}

int _toInt(Object? value) => int.tryParse(value?.toString() ?? '') ?? 0;
int? _toNullableInt(Object? value) =>
    value == null ? null : int.tryParse(value.toString());
```

### 10.3 admob_remote_api.dart

```dart
import 'dart:io';
import 'dart:ui';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:uuid/uuid.dart';

import 'admob_remote_models.dart';
import 'installation_id_service.dart';

class AdMobRemoteApiException implements Exception {
  const AdMobRemoteApiException(
    this.message, {
    this.statusCode,
    this.errorCode,
  });

  final String message;
  final int? statusCode;
  final String? errorCode;

  @override
  String toString() =>
      'AdMobRemoteApiException($statusCode, $errorCode, $message)';
}

class AdMobRemoteApi {
  AdMobRemoteApi({
    required this.appCode,
    InstallationIdService? installationIdService,
    Dio? dio,
  })  : _installationIdService =
            installationIdService ?? InstallationIdService(),
        _dio = dio ??
            Dio(BaseOptions(
              baseUrl: 'https://api.huongnguyenads.com',
              connectTimeout: const Duration(seconds: 10),
              sendTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 15),
              headers: const {
                'Accept': 'application/json',
                'Content-Type': 'application/json',
              },
            ));

  final String appCode;
  final Dio _dio;
  final InstallationIdService _installationIdService;
  static const _uuid = Uuid();

  Future<AdMobRemoteConfig> fetchConfig({String? integrityToken}) async {
    final identity = await _identity();
    final request = <String, dynamic>{
      ...identity,
      'locale': PlatformDispatcher.instance.locale.toLanguageTag(),
      if (integrityToken != null && integrityToken.isNotEmpty)
        'integrity_token': integrityToken,
    };

    try {
      final response = await _dio.post('/api/v1/config', data: request);
      final data = _asJsonMap(response.data);
      if (data['success'] != true) {
        throw const AdMobRemoteApiException('Invalid success response');
      }
      return AdMobRemoteConfig.fromJson(data);
    } on DioException catch (e) {
      final body = e.response?.data;
      String? code;
      if (body is Map && body['error'] is Map) {
        code = (body['error'] as Map)['code']?.toString();
      }
      throw AdMobRemoteApiException(
        e.message ?? 'Remote config request failed',
        statusCode: e.response?.statusCode,
        errorCode: code,
      );
    }
  }

  Future<void> sendEvents(List<Map<String, dynamic>> events) async {
    if (events.isEmpty) return;
    final identity = await _identity();
    final eventIdentity = <String, dynamic>{
      'app_code': identity['app_code'],
      'platform': identity['platform'],
      'application_identifier': identity['application_identifier'],
      'environment': identity['environment'],
      'installation_id': identity['installation_id'],
    };

    try {
      await _dio.post('/api/v1/events/batch', data: {
        ...eventIdentity,
        'events': events.take(50).toList(),
      });
    } on DioException catch (e) {
      debugPrint('Telemetry ignored: $e');
    }
  }

  Future<Map<String, dynamic>> _identity() async {
    final package = await PackageInfo.fromPlatform();
    final installationId = await _installationIdService.getOrCreate();
    final platform = Platform.isAndroid
        ? 'android'
        : Platform.isIOS
            ? 'ios'
            : throw UnsupportedError('Only Android/iOS are supported');

    return {
      'app_code': appCode,
      'platform': platform,
      'application_identifier': package.packageName,
      'environment': kReleaseMode ? 'release' : 'debug',
      'build_number': package.buildNumber,
      'version_name': package.version,
      'installation_id': installationId,
    };
  }

  static Map<String, dynamic> event({
    required String type,
    String? sessionId,
    String? format,
    String? errorCode,
    Map<String, Object?>? metadata,
    String? appVersion,
    String? buildNumber,
  }) {
    return {
      'event_id': _uuid.v4(),
      'event_type': type,
      'occurred_at': DateTime.now().toUtc().toIso8601String(),
      if (sessionId != null) 'session_id': sessionId,
      if (format != null) 'format': format,
      if (errorCode != null) 'error_code': errorCode,
      if (metadata != null) 'metadata': metadata,
      if (appVersion != null) 'app_version': appVersion,
      if (buildNumber != null) 'build_number': buildNumber,
    };
  }
}

Map<String, dynamic> _asJsonMap(Object? value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) return Map<String, dynamic>.from(value);
  throw const FormatException('Expected a JSON object');
}
```

### 10.4 Cache repository

```dart
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'admob_remote_api.dart';
import 'admob_remote_models.dart';

class AdMobRemoteRepository {
  AdMobRemoteRepository(this.api);

  final AdMobRemoteApi api;
  static const _jsonKey = 'admob_remote_config_json';
  static const _expiresKey = 'admob_remote_config_expires_at';

  Future<AdMobRemoteConfig?> load({String? integrityToken}) async {
    try {
      final config = await api.fetchConfig(integrityToken: integrityToken);
      await _save(config);
      return config;
    } catch (_) {
      return _readValidCache();
    }
  }

  Future<void> _save(AdMobRemoteConfig config) async {
    // Nên lưu raw JSON response ở API layer để khôi phục đầy đủ.
    // Đoạn này minh họa chính sách TTL; triển khai thực tế có thể dùng Hive/Isar.
  }

  Future<AdMobRemoteConfig?> _readValidCache() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_jsonKey);
    final expiresMs = prefs.getInt(_expiresKey);
    if (raw == null || expiresMs == null) return null;
    if (DateTime.now().millisecondsSinceEpoch >= expiresMs) return null;
    return AdMobRemoteConfig.fromJson(
      Map<String, dynamic>.from(jsonDecode(raw) as Map),
    );
  }
}
```

Ghi chú: Trong code production, lưu raw response cùng thời điểm hết hạn `now + cache_ttl_sec`. Không lưu `integrity_token`.

## 11. Tích hợp vào startup

```dart
final api = AdMobRemoteApi(appCode: 'solar_cost');

Future<void> initializeRemoteAds() async {
  AdMobRemoteConfig? config;
  try {
    config = await api.fetchConfig(
      integrityToken: null, // thay bằng token thật nếu policy yêu cầu
    );
  } on AdMobRemoteApiException catch (e) {
    debugPrint('Config unavailable: $e');
    // Đọc cache hợp lệ. Không có cache => ads disabled.
    return;
  }

  await handleUpdate(config.appUpdate);

  if (!config.mayLoadAds) {
    await api.sendEvents([
      AdMobRemoteApi.event(
        type: 'ad_blocked_server',
        metadata: {'reason': config.reasonCode ?? config.accessStatus},
      ),
    ]);
    return;
  }

  final rewarded = config.units['rewarded'];
  if (rewarded != null && rewarded.adUnitId.isNotEmpty) {
    // Truyền config vào AdsService để thực thi delay/cooldown/cap.
  }
}
```

## 12. Quy tắc hiển thị quảng cáo phía Flutter

Trước mỗi lần load/show:

1. `ads.enabled == true`.
2. `access.status` cho phép.
3. Có unit đúng format và `ad_unit_id` không rỗng.
4. Đã qua `first_delay_sec` từ lúc mở app/session.
5. Đã qua `cooldown_sec` từ lần show trước.
6. Chưa vượt `daily_cap`.
7. Chưa vượt `session_cap`.
8. Nếu `require_user_action=true`, chỉ show sau hành động rõ ràng của người dùng.
9. UMP consent cho phép request ads.
10. Không show ads khi force update.

## 13. Telemetry mapping gợi ý

| Tình huống | Event |
|---|---|
| Bắt đầu gọi config | `config_requested` |
| Config thành công | `config_succeeded` |
| Config lỗi | `config_failed` |
| Bắt đầu load ad | `ad_load_requested` |
| Load thành công | `ad_loaded` |
| Load lỗi | `ad_load_failed` |
| Yêu cầu show | `ad_show_requested` |
| SDK ghi nhận impression | `ad_impression` |
| Show lỗi | `ad_show_failed` |
| Đóng quảng cáo | `ad_dismissed` |
| Nhận Rewarded reward | `reward_earned` |
| Bị chặn vì cooldown/cap/consent | Event `ad_blocked_*` tương ứng |

## 14. Test API trước khi ghép Flutter

### 14.1 Health

```powershell
curl.exe https://api.huongnguyenads.com/health/live
curl.exe https://api.huongnguyenads.com/health/ready
```

### 14.2 Config request

```powershell
curl.exe -X POST "https://api.huongnguyenads.com/api/v1/config" `
  -H "Accept: application/json" `
  -H "Content-Type: application/json" `
  -d '{"app_code":"solar_cost","platform":"android","application_identifier":"com.tungnguyenads.solar","environment":"debug","build_number":"1","version_name":"1.0.0","installation_id":"3f2504e0-4f89-41d3-9a0c-0305e82c3301","locale":"vi-VN","integrity_token":null}'
```

Nếu nhận `app_not_found`, kiểm tra ba giá trị `app_code`, `platform`, `application_identifier` trên Admin.

## 15. Checklist phát hành

- [ ] Base URL dùng HTTPS production.
- [ ] `app_code` đúng với Admin.
- [ ] package/bundle ID đúng tuyệt đối.
- [ ] Debug build chỉ dùng debug environment/test IDs.
- [ ] Release build không chứa hard-coded production fallback ID.
- [ ] Có cache TTL và fail-safe tắt ads.
- [ ] Force update chặn ads và luồng chính theo thiết kế.
- [ ] Cooldown/daily/session cap được lưu và kiểm tra.
- [ ] UMP consent được xử lý trước request ads.
- [ ] Play Integrity token chỉ gửi qua HTTPS, không log/cache.
- [ ] Telemetry không làm crash app.
- [ ] Không nhúng credential backend/admin trong app.

## 16. Lưu ý bảo mật và vận hành

- Mobile app không thể giữ bí mật API key; API v1.0 không dùng static API key.
- `installation_id` là định danh cài đặt, không phải cơ chế xác thực người dùng.
- Không log full request nếu có `integrity_token`.
- Không tự fallback sang Ad Unit ID của app/platform khác.
- Không dùng telemetry làm nguồn báo cáo AdMob chính thức.
- Dashboard telemetry chỉ phản ánh event app gửi về, có thể thiếu hoặc trùng trước khi dedupe.

## 17. Nguồn chuẩn của tài liệu

Tài liệu được biên soạn theo mã nguồn backend `Alotoday/apiadmob`:

- `openapi.yaml`
- `docs/API_CONTRACT.md`
- `app/Http/Requests/ConfigRequest.php`
- `app/Http/Requests/EventBatchRequest.php`
- `app/Support/TelemetryEventTypes.php`

Khi backend nâng `schema_version` hoặc endpoint, cập nhật tài liệu và client parser trước khi phát hành app.
