# Gate 2 — Kế hoạch gỡ Firebase & chuyển sang AdMob Remote Config API

- **Task**: #4 (`[gate:2]`) — READ-ONLY, không sửa source, không build, không commit
- **Agent**: architect-risk-analyst
- **Ngày**: 2026-07-28
- **Token profile**: `balanced` (`.ai-team/token-profile.json`, mode `standard`)
- **Nguồn chuẩn API**: `docs/openapi.yaml` (đã đọc toàn bộ 256 dòng), `docs/ADMOB_REMOTE_CONFIG_API_FLUTTER.md` (đã đọc toàn bộ 775 dòng)
- **Định danh app do Product Owner chốt (quy tắc cứng)**:
  - `app_code` = `luckyround`
  - `application_identifier` (Android) = `com.alotoday.luckyround`
  - Base URL production = `https://api.huongnguyenads.com`

---

## 1. Firebase usage inventory (toàn repo)

### 1.1 Source code Dart (phải sửa tay)

| # | File:dòng | Nội dung | Hành động Gate 3 |
|---|---|---|---|
| 1 | `lib/main.dart:3` | `import 'package:firebase_core/firebase_core.dart';` | Xoá import |
| 2 | `lib/main.dart:25` | `await Firebase.initializeApp();` | Xoá; thay bằng khởi tạo remote config (non-blocking, xem §3.6) |
| 3 | `lib/features/system_config/repositories/system_config_repository.dart:1` | `import 'package:cloud_firestore/cloud_firestore.dart';` | Xoá import |
| 4 | `lib/features/system_config/repositories/system_config_repository.dart:16-21` | Query duy nhất: `FirebaseFirestore.instance.collection('ad_config').doc('1').get()` | Thay bằng `RemoteConfigRepository.instance.load()` |
| 5 | `lib/features/system_config/repositories/system_config_repository.dart:28-37` | Map 8 field Firestore → `SystemConfigDTO` | Viết lại theo bảng ánh xạ §2 |
| 6 | `lib/features/system_config/repositories/system_config_repository.dart:54-56` | `catch (e) { print(...) }` — nuốt lỗi im lặng | Thay bằng fail-safe có kiểm soát (§3.5) |

**Xác nhận**: chỉ có **1** collection/document Firestore duy nhất trong toàn bộ `lib/` (`ad_config/1`). Không có Firebase Auth / Storage / Messaging / Analytics / Crashlytics / Remote Config SDK nào khác.

### 1.2 Dependency manifest

| File:dòng | Nội dung | Version khai báo | Version đã khoá (`pubspec.lock`) |
|---|---|---|---|
| `pubspec.yaml:41` | `firebase_core` | `^3.14.0` | `3.15.2` |
| `pubspec.yaml:42` | `cloud_firestore` | `^5.6.9` | `5.6.12` |
| `pubspec.lock:84-91` | `cloud_firestore` (direct main) | — | `5.6.12` |
| `pubspec.lock:92-99` | `cloud_firestore_platform_interface` (transitive) | — | `6.6.12` |
| `pubspec.lock:100-107` | `cloud_firestore_web` (transitive) | — | `4.4.12` |
| `pubspec.lock:180-187` | `firebase_core` (direct main) | — | `3.15.2` |
| `pubspec.lock:188-195` | `firebase_core_platform_interface` (transitive) | — | `6.0.0` |
| `pubspec.lock:196-203` | `firebase_core_web` (transitive) | — | `2.24.1` |

4 package transitive sẽ tự biến mất sau `flutter pub get` khi gỡ 2 direct dependency — **không sửa tay `pubspec.lock`**.

### 1.3 Android (phải sửa tay)

| File:dòng | Nội dung | Ghi chú |
|---|---|---|
| `android/app/build.gradle.kts:9` | `id("com.google.gms.google-services")` | Áp dụng plugin — xoá dòng |
| `android/build.gradle.kts:24` | `id("com.google.gms.google-services") version "4.4.0" apply false` | Khai báo trong block `plugins {}` ở **cuối** root build file — xoá cả block nếu rỗng |
| `android/settings.gradle.kts:19-21` | `// START: FlutterFire Configuration` … `id("com.google.gms.google-services") version("4.3.15") apply false` … `// END` | **Khai báo trùng lặp, version khác (4.3.15 vs 4.4.0)** — xoá cả 3 dòng kể cả comment marker |
| `android/app/google-services.json` | `project_id: luckyround-a11ee`, `package_name: com.alotoday.luckyround`, `storage_bucket: luckyround-a11ee.firebasestorage.app` | **ĐANG được git track** (xác nhận bằng `git ls-files`); `.gitignore` không có entry nào cho file này. Xoá file cần Product Owner duyệt (§5.4) |

**Không** có Firebase resource nào khác trong `android/app/src/` (`AndroidManifest.xml` chỉ có `INTERNET` permission dòng 3 và AdMob `APPLICATION_ID` dòng 37 — không liên quan Firebase).

### 1.4 File sinh tự động (KHÔNG sửa tay — tự sạch sau `flutter pub get`)

Theo global CLAUDE.md ("Không sửa trực tiếp file sinh tự động khi dự án có file nguồn dùng để tạo lại file đó"):

- `android/app/src/main/java/io/flutter/plugins/GeneratedPluginRegistrant.java:19-26`
- `ios/Runner/GeneratedPluginRegistrant.m:9-18, 54-55`
- `macos/Flutter/GeneratedPluginRegistrant.swift:8-9, 15-16`
- `windows/flutter/generated_plugins.cmake:6-7`
- `windows/flutter/generated_plugin_registrant.cc:9-17`
- `.flutter-plugins-dependencies` (root)

Ngoài ra `android/.gradle/8.10.2/executionHistory/executionHistory.bin` có chứa chuỗi khớp — đây là **build cache nhị phân**, sẽ sạch sau `flutter clean`, không phải source.

### 1.5 iOS — xác nhận không có cấu hình Firebase

- `ios/Runner/` **KHÔNG có** `GoogleService-Info.plist` (đã liệt kê thư mục: chỉ có `AppDelegate.swift`, `Assets.xcassets`, `Base.lproj`, `GeneratedPluginRegistrant.{h,m}`, `Info.plist`, `Runner-Bridging-Header.h`).
- `ios/Podfile` không có pod Firebase khai báo tay.
- Hệ quả: bản iOS hiện tại **sẽ crash tại `Firebase.initializeApp()`** (`lib/main.dart:25`). Việc gỡ Firebase đồng thời **sửa luôn** lỗi Critical này.

### 1.6 Test

Không tồn tại thư mục `test/` (đã xác nhận bằng liệt kê file `.dart` trong repo — 24 file, tất cả nằm trong `lib/`). Không có mock/helper Firebase nào.

### 1.7 Tiêu chí nghiệm thu Gate 3 cho việc gỡ Firebase

Sau khi hoàn tất, các lệnh sau phải trả về **rỗng**:

```bash
grep -ri firebase pubspec.yaml lib/
grep -ri -E "firebase|google-services|com\.google\.gms" android/app/build.gradle.kts android/build.gradle.kts android/settings.gradle.kts
grep -ri firebase pubspec.lock
```

Với `ios/`, `macos/`, `windows/`: chỉ chấp nhận rỗng **sau khi** đã chạy `flutter clean && flutter pub get` để tái sinh registrant. Nếu vẫn còn → dấu hiệu `pub get` chưa chạy hoặc cache chưa xoá.

---

## 2. Bảng ánh xạ Firestore field → API / local defaults

Nguồn Firestore hiện tại: `system_config_repository.dart:29-36`. Nguồn ghi/đọc SharedPreferences: `system_config_storage.dart:13-20` (key), `:23-30` (giá trị mặc định), `:49-56` (ghi), `:60-67` (đọc).

| Firebase field | Nơi sử dụng trong code (file:dòng) | API có field không | Nguồn thay thế cụ thể |
|---|---|---|---|
| `adIdAndroid` | `system_config_repository.dart:29` → `system_config_storage.dart:49,60` → **`button_ads_widget.dart:40-44`** (`RewardedAd.load(adUnitId: Platform.isAndroid ? …adIdAndroid : …adIdIos)`) | **CÓ** | `ads.units.rewarded.ad_unit_id` (`openapi.yaml:169`). Server phân giải theo `platform` trong request → **không còn tách 2 field theo OS**. Model mới: `RemoteConfig.units['rewarded'].adUnitId`. Nếu rỗng/không hợp lệ → **không load ads** (không fallback ID cứng) |
| `adIdIos` | `system_config_repository.dart:30` → `system_config_storage.dart:50,61` → `button_ads_widget.dart:45-47` | **CÓ** (cùng field như trên) | Cùng `ads.units.rewarded.ad_unit_id`, request gửi `platform: "ios"`. **RỦI RO R1** — xem §5.5: bundle ID iOS hiện là `com.example.spinWheel`, không phải `com.alotoday.luckyround` |
| `adInterval` | `system_config_repository.dart:31` → `system_config_storage.dart:51,62` → **`button_ads_widget.dart:88-92`** (delay trước khi `loadRewardedAd()` lại sau khi ad bị dismiss); mặc định `0` (`system_config_storage.dart:25`) | **CÓ (tương đương ngữ nghĩa)** | `ads.units.rewarded.cooldown_sec` (`openapi.yaml:171`). Lưu ý ngữ nghĩa **khác nhau**: code hiện tại chỉ dùng làm delay *reload*, còn `cooldown_sec` theo docs mục 12.5 là khoảng cách tối thiểu giữa 2 lần **show**. Gate 3 phải nâng cấp thành gate trước khi show, không chỉ delay reload. Field mới không có tiền lệ Firestore: `first_delay_sec` (`openapi.yaml:170`) |
| `adWaitingTime` | `system_config_repository.dart:32` → `system_config_storage.dart:52,63` → **`button_ads_widget.dart:56-70`** (backoff khi load fail: `adWaitingTime * retryCount`, `retryCount` tăng vô hạn); mặc định `10` (`system_config_storage.dart:26`) | **CÓ** | `ads.units.rewarded.retry_delay_sec` (`openapi.yaml:175`) + `max_retry` (`openapi.yaml:174`). `max_retry` là field **mới, chưa từng tồn tại** — code hiện tại retry vô hạn (`button_ads_widget.dart:70`), Gate 3 phải chặn theo `max_retry` |
| `initPoint` | `system_config_repository.dart:33` → `system_config_storage.dart:53,64`; chỉ được tiêu thụ **1 lần** tại `system_config_repository.dart:45-52` (seed `USER_POINT` khi `USER_LOAD_INIT_DATA == false`); mặc định `0` (`system_config_storage.dart:27`) | **KHÔNG** | **Constants class**: `lib/config/app_defaults.dart` → `class AppDefaults { static const int initialUserPoint = 0; }`. Baseline lấy từ giá trị mặc định hiện có trong code (`system_config_storage.dart:27` và fallback `system_config_repository.dart:33`, cả hai đều `0`). **RỦI RO R2** — giá trị *thật* trên Firestore console chưa xác minh; nếu khác 0, người dùng cài mới sẽ nhận số điểm khởi tạo khác so với hiện tại. Cần Product Owner đọc `ad_config/1` trên console trước khi xoá Firebase |
| `primaryColor` | `system_config_repository.dart:34` (ép prefix `'0xFF' + value`) → `system_config_storage.dart:54,65` → **`button_ads_widget.dart:173-177`**, **`customize_spin_screen.dart:466-467`**, **`point_screen.dart:206-207`** (qua `ColorUtil.fromHex`, `color_util.dart:5-22`) | **KHÔNG** | **Constants class**: `AppDefaults.primaryColorHex = '0xFF1F72F3'`. Baseline lấy từ `system_config_storage.dart:28` (`'0xFF1F72F3'`) và fallback `system_config_repository.dart:34` (`'1F72F3'`) — trùng nhau. `ColorUtil.fromHex` đã xử lý được cả 3 dạng (`1F72F3` / `0xFF1F72F3` / `#1F72F3`), giữ nguyên util, chỉ đổi nguồn đầu vào |
| `defaultLanguage` | `system_config_repository.dart:35` → `system_config_storage.dart:55,66`; tiêu thụ 1 lần tại `system_config_repository.dart:49` (seed `USER_LANGUAGE`); runtime dùng `UserStorage.getUserLanguage()` tại `main.dart:34` | **KHÔNG** | **Constants class**: `AppDefaults.defaultLanguage = 'vi'`. Baseline: `system_config_storage.dart:29`, `user_storage.dart:20`, và `main.dart:33` (`fallbackLocale: Locale('vi')`) — cả 3 đều `vi`. Locale hợp lệ giới hạn `['vi','en']` (`main.dart:31`, `home_screen.dart:343`) |
| `theme` | `system_config_repository.dart:36` → `system_config_storage.dart:56,67`; tiêu thụ 1 lần tại `system_config_repository.dart:50` (seed `USER_THEME`); runtime đọc qua `UserStorage.getUserTheme()` tại `home_screen.dart:22`, `activity_spin_screen.dart:34`, `film_spin_screen.dart:33`, `yes_no_spin_screen.dart:31`, `food_spin_screen.dart:33`, `customize_spin_screen.dart:142`, `stats_screen.dart:51` | **KHÔNG** | **Constants class**: `AppDefaults.defaultTheme = 'auto'`. Baseline: `system_config_storage.dart:30`, `user_storage.dart:21`. Giá trị hợp lệ `auto` / `light` / `dark` (`home_screen.dart:384-388`) — nên khai báo thành `AppDefaults.validThemes` để tránh magic string |

### 2.1 Trạng thái người dùng — giữ nguyên SharedPreferences, KHÔNG đưa lên API

| Key | File:dòng | Quyết định |
|---|---|---|
| `USER_LOAD_INIT_DATA` | `user_storage.dart:12,18,40,67-69` | Giữ local. Không gửi API |
| `USER_POINT` | `user_storage.dart:13,19,41,50,71-73`; sửa qua `user_point_repository.dart:24-35` | Giữ local. **Không** gửi API (API v1.0 không có field kinh tế điểm) |
| `USER_LANGUAGE` | `user_storage.dart:14,20,42,57,75-77`; đổi tại `home_screen.dart:351` | Giữ local. Chỉ dùng để suy ra `locale` gửi request (§3.3) |
| `USER_THEME` | `user_storage.dart:15,21,43,64,79-81`; đổi tại `home_screen.dart:401` | Giữ local |
| `LAST_AD_TIME` | `button_ads_widget.dart:248` (ghi thô bằng `DateTime.now().toString()`, hiện **không nơi nào đọc**) | Giữ local nhưng chuẩn hoá: Gate 3 nên đổi sang epoch millis để phục vụ `cooldown_sec` / `daily_cap` / `session_cap`. Không gửi API |

### 2.2 Hệ quả cho `SystemConfigDTO` / `SystemConfigStorage`

- `lib/dtos/system_config_dto.dart` hiện có 8 field (`:2-9`). Sau khi tách: 4 field ads (`adIdAndroid`, `adIdIos`, `adInterval`, `adWaitingTime`) → thay bằng model remote config mới; 4 field còn lại (`initPoint`, `primaryColor`, `defaultLanguage`, `theme`) → chuyển sang `AppDefaults` compile-time.
- Các key SharedPreferences `PRIMARY_COLOR` / `DEFAULT_LANGUAGE` / `INIT_POINT` / `THEME` (`system_config_storage.dart:17-20`) trở nên **thừa**: khuyến nghị ngừng ghi/đọc, đọc thẳng `AppDefaults`. Không cần migration xoá key cũ (key thừa trong prefs vô hại), nhưng phải xoá code đọc để tránh 2 nguồn sự thật.
- `main.dart:41-51` (`_initialStorageService`) đang lấy `AD_ID_ANDROID`/`AD_ID_IOS` làm cờ "storage đã init chưa" — logic này phải viết lại vì 2 key đó biến mất.

---

## 3. Kiến trúc API client + cache + fail-safe

### 3.1 Vị trí file (bám convention hiện có `lib/services/<nhóm>/`, KHÔNG dùng `lib/core/` như docs mục 9)

```text
lib/
  config/
    app_config.dart          # appCode, baseUrl, expectedAdMobPublisherId
    app_defaults.dart        # AppDefaults: initialUserPoint, primaryColorHex, defaultLanguage, defaultTheme, validThemes
  services/
    remote_config/
      remote_config_api.dart          # RemoteConfigApi (Dio) — HTTP thuần
      remote_config_models.dart       # RemoteConfig, AdUnitConfig, AppUpdateConfig, AdsAccess
      remote_config_cache.dart        # đọc/ghi SharedPreferences + TTL
      remote_config_repository.dart   # điều phối fetch → validate → cache → expose
      installation_id_service.dart    # UUID v4 ổn định
      telemetry_service.dart          # (giai đoạn 2, best-effort)
    shared_preferences/               # giữ nguyên
  features/
    app_update/
      widgets/app_update_gate.dart    # overlay force + dialog optional
```

Giữ đúng phong cách singleton hiện có của dự án (`SystemConfigStorage.instance`, `UserStorage.instance`, `UserPointRepository.instance`, `AdsManager.instance`) — **không** đưa DI/get_it vào vì sẽ là refactor ngoài phạm vi.

### 3.2 `app_config.dart` — giá trị cứng, đúng chỉ định Product Owner

```dart
class AppConfig {
  static const String appCode = 'luckyround';
  static const String baseUrl = 'https://api.huongnguyenads.com';
  static const String androidApplicationIdentifier = 'com.alotoday.luckyround';
  static const String expectedAdMobPublisherId = 'ca-app-pub-3671223354020315';
}
```

- `expectedAdMobPublisherId` lấy từ `android/app/src/main/AndroidManifest.xml:37` (`com.google.android.gms.ads.APPLICATION_ID = ca-app-pub-3671223354020315~4990318161`), dùng cho bước validate §3.4.8.
- `androidApplicationIdentifier` **chỉ dùng để assert**, giá trị thực gửi lên phải lấy runtime từ `PackageInfo.fromPlatform().packageName` (docs mục 10.3 dòng 567) để không lệch khi build flavor.

### 3.3 Request `POST /api/v1/config` — dựng đúng schema

`ConfigRequest` có `additionalProperties: false` (`openapi.yaml:109`) → **gửi dư field là 422**. Danh sách chốt:

| Field | Nguồn runtime | Ghi chú ràng buộc |
|---|---|---|
| `app_code` | `AppConfig.appCode` = `"luckyround"` | ≤64, regex `^[a-zA-Z0-9._-]+$` (`openapi.yaml:112`) — `luckyround` hợp lệ |
| `platform` | `Platform.isAndroid ? 'android' : 'ios'` | Nền tảng khác → không gọi API (docs 10.3 ném `UnsupportedError`); app này chỉ phát hành Android/iOS |
| `application_identifier` | `PackageInfo.packageName` | Android hiện `com.alotoday.luckyround` (`android/app/build.gradle.kts:33`). iOS hiện **`com.example.spinWheel`** → **RỦI RO R1** |
| `environment` | `kReleaseMode ? 'release' : 'debug'` (`package:flutter/foundation.dart`) | Đúng docs mục 10.3 dòng 568 |
| `build_number` | `PackageInfo.buildNumber` (String) | Hiện `2` từ `pubspec.yaml:19` (`1.0.1+2`). Android = số nguyên; iOS = 1-3 nhóm số → `"2"` hợp lệ cả hai. **Không** int-parse để so sánh phía client |
| `version_name` | `PackageInfo.version` | `1.0.1`, ≤64, optional |
| `installation_id` | `InstallationIdService.getOrCreate()` | UUID v4, SharedPreferences key `REMOTE_CONFIG_INSTALLATION_ID` |
| `locale` | `PlatformDispatcher.instance.locale.toLanguageTag()`, cắt còn ≤16 ký tự | Docs mục 10.3 dòng 508. Ngôn ngữ app do người dùng chọn (`USER_LANGUAGE`) là thông tin riêng — khuyến nghị **gửi locale thiết bị** cho đúng ngữ nghĩa "locale" |
| `integrity_token` | **Bỏ hẳn key khi chưa dùng Play Integrity** | Không gửi `null` để giảm bề mặt validate; schema cho nullable nên cả 2 đều hợp lệ, nhưng bỏ key là an toàn nhất. Khi có token: chỉ gửi qua HTTPS, **không log, không cache** (docs mục 16) |

Dio `BaseOptions`: `connectTimeout: 10s`, `sendTimeout: 10s`, `receiveTimeout: 15s`, headers `Accept`/`Content-Type: application/json` (theo docs mục 10.3 dòng 488-497). **Không** thêm interceptor log body khi request có `integrity_token`.

### 3.4 Validate response — chỉ chấp nhận khi qua đủ 9 bước

| # | Kiểm tra | Thất bại → |
|---|---|---|
| 1 | HTTP status `200` | Xử lý theo bảng lỗi §3.5 |
| 2 | Body parse được thành `Map<String,dynamic>` | Coi như lỗi mạng, giữ cache |
| 3 | `success == true` (`openapi.yaml:134`) | Giữ cache |
| 4 | `schema_version` major == `1` (hiện `"1.0"`, `openapi.yaml:135`) | **Không parse tiếp** — server đã đổi contract; giữ cache, gửi telemetry `config_failed` |
| 5 | `cache_ttl_sec` là int > 0, clamp `[60, 86400]`; thiếu/sai → `21600` | Dùng mặc định |
| 6 | `config_version` là int ≥ 0 (`openapi.yaml:136`) | Dùng `0` |
| 7 | `app_update.decision` ∈ `{none, optional, force, off}` (`openapi.yaml:144`) | Giá trị lạ → coi là **`none`** (fail-safe: không bao giờ chặn người dùng vì enum lạ) |
| 8 | `ads.access.status` ∈ `{trusted, limited, blocked, unknown, not_required}` (`openapi.yaml:160`) | Giá trị lạ → coi là **`unknown`** (fail-safe theo hướng tắt ads) |
| 9 | Với mỗi unit: `ad_unit_id` khớp `^ca-app-pub-\d+/\d+$` **và** phần publisher khớp `AppConfig.expectedAdMobPublisherId` | Loại bỏ unit đó (không dùng), giữ các unit còn lại. Theo docs mục 16: "Không tự fallback sang Ad Unit ID của app/platform khác" |

Số nguyên (`first_delay_sec`, `cooldown_sec`, `max_retry`, `retry_delay_sec`): parse khoan dung như docs mục 10.2, clamp âm về `0`. `daily_cap` / `session_cap` nullable (`openapi.yaml:172-173`) → `null` = không giới hạn. `require_user_action` chỉ `true` khi giá trị đúng bằng `true`.

### 3.5 Cache last-known-good + ma trận lỗi

**Khoá SharedPreferences** (tách khỏi `SystemConfigStorage` để không lẫn với config ứng dụng):

| Key | Kiểu | Nội dung |
|---|---|---|
| `REMOTE_CONFIG_JSON` | String | **Raw JSON response** đã qua validate (docs ghi chú dòng 650: lưu raw để khôi phục đầy đủ) |
| `REMOTE_CONFIG_EXPIRES_AT` | int | `now + cache_ttl_sec * 1000` (epoch ms) |
| `REMOTE_CONFIG_FETCHED_AT` | int | epoch ms, phục vụ chẩn đoán |
| `REMOTE_CONFIG_TRUSTED` | bool | Response nguồn có `access.status ∈ {trusted, not_required}` — dùng cho nhánh `unknown` (§3.7) |
| `REMOTE_CONFIG_INSTALLATION_ID` | String | UUID v4 |

**Quy tắc bất biến**: chỉ ghi cache **sau khi** qua đủ 9 bước validate. **Response lỗi không bao giờ ghi đè cache tốt.** Không bao giờ lưu `integrity_token`.

| Tình huống | HTTP | Ads | Cache | Ghi chú |
|---|---|---|---|---|
| Thành công | 200 | Theo `enabled` + `access.status` | **Ghi đè** | Reset backoff |
| App/platform bị tắt | 403 `app_disabled` | **Tắt ngay** | **Vô hiệu hoá cache ads** (xoá `REMOTE_CONFIG_JSON`) | Server ra lệnh dừng phục vụ — cache cũ không được phép "cứu" (docs mục 5.7) |
| Không tìm thấy app | 404 `app_not_found` | **Tắt ngay** | **Vô hiệu hoá cache ads** | Sai `app_code`/package/platform. **Không fallback sang app khác** |
| Validation | 422 | Tắt (lần đầu) / dùng cache còn hạn | **Giữ nguyên** | Là lỗi client — log để sửa, không retry vòng lặp |
| Rate limit | 429 | Dùng cache còn hạn | **Giữ nguyên** | Backoff luỹ tiến, tối đa 1 lần thử lại/phiên |
| 5xx / timeout / offline | — | Dùng cache còn hạn; không có → **tắt ads** | **Giữ nguyên** | App chính vẫn chạy bình thường |
| Cache hết hạn & fetch lỗi | — | **Tắt ads** | Giữ file cache nhưng không dùng cho ads | Không dùng cache quá hạn để load ads |

### 3.6 Fail-safe khởi động — app phải mở và quay được khi API lỗi/offline

`lib/main.dart:25-28` hiện `await` tuần tự Firebase → Firestore → AdsManager, tức **mạng chậm = splash treo**. Thiết kế mới:

1. `main()` **không await** network. Thứ tự: `SharedPreferences.getInstance()` → `_initialStorageService()` (local) → `runApp()`.
2. Ngay sau `runApp()`, gọi `RemoteConfigRepository.instance.bootstrap()`:
   - Bước A (đồng bộ, từ prefs): nạp cache còn hạn nếu có → `ValueNotifier<RemoteConfig?>`.
   - Bước B (bất đồng bộ): `fetchConfig()` → validate → cache → cập nhật notifier.
3. `AdsManager.init()` **không** chạy trong `main()` nữa mà **đăng ký lắng nghe** notifier: chỉ khởi tạo/`loadRewardedAd()` khi có config hợp lệ và `mayLoadAds == true`.
4. Không có config hợp lệ → ads disabled, **màn hình quay vẫn hoạt động bình thường**.

> **RỦI RO R3 (Major, cần Product Owner quyết)**: xem quảng cáo là con đường duy nhất để cộng điểm (`button_ads_widget.dart:246-252`), và `ButtonAdsWidget.checkAvailable()` (`button_ads_widget.dart:212-222`) trả `false` khi hết điểm. Nếu ads bị tắt vì offline/`blocked` và `USER_POINT == 0`, người dùng **bế tắc hoàn toàn**. Cần quyết định sản phẩm (ví dụ: cho quay khi ads không khả dụng, hoặc `AppDefaults.initialUserPoint > 0`) — kiến trúc không tự quyết được việc này.

### 3.7 Semantic `ads.access.status` (đúng bảng docs mục 5.5)

| status | Hành vi client |
|---|---|
| `trusted` | Dùng config trả về; load/show theo đủ 10 điều kiện docs mục 12 |
| `not_required` | Như `trusted` (Integrity không bắt buộc) |
| `limited` | **Chỉ** dùng đúng những gì API trả về: không bổ sung unit từ cache, không nới cap, không dùng ID mặc định |
| `blocked` | **Không load, không show**. Gửi telemetry `ad_blocked_integrity` / `ad_blocked_server` |
| `unknown` | Fail-safe: chỉ dùng cache **còn hạn** và có `REMOTE_CONFIG_TRUSTED == true`; không có → **tắt ads**. Tuyệt đối không suy đoán production ID |

Điều kiện tổng: `adsEnabled == true && status ∈ {trusted, not_required, limited} && unit tồn tại && adUnitId hợp lệ && decision != 'force'`.

### 3.8 Telemetry (giai đoạn 2, best-effort)

`POST /api/v1/events/batch` — tối đa 50 event/batch (`openapi.yaml:189`), `event_id` UUID v4, `occurred_at` UTC ISO-8601. Chỉ dùng event type trong allow-list docs mục 6.4 (**không** có `ad_clicked` ở v1.0). Bọc toàn bộ trong try/catch nuốt lỗi — telemetry **không được** làm crash hay chặn luồng quảng cáo (docs mục 6.2). Khuyến nghị tách khỏi Gate 3 đợt 1 để giảm rủi ro; ưu tiên `config_requested` / `config_succeeded` / `config_failed` trước.

---

## 4. App Update state machine

**Nguyên tắc số 1**: client **không** tự so sánh phiên bản. Server ra quyết định dựa trên `build_number` (String) mà client gửi trong request (`openapi.yaml:119-122`); client chỉ đọc `app_update.decision`. **Không** so chuỗi SemVer, **không** int-parse `build_number` để tự quyết. `latest_version_name` chỉ để **hiển thị**.

### 4.1 Trạng thái

```text
idle
 └─ bootstrap có config hợp lệ ─> evaluate(decision)
      ├─ 'off'      -> disabled        (terminal; không hiện UI, không đánh giá lại trong phiên)
      ├─ 'none'     -> idle            (không UI)
      ├─ 'optional' -> promptPending -> promptShown
      │                 ├─ nhấn "Cập nhật" -> openStore -> dismissed
      │                 └─ nhấn "Để sau"   -> suppressedForSession (terminal trong phiên)
      └─ 'force'    -> blocking        (terminal trong phiên; không lối thoát)
```

Cờ `_optionalPromptShownThisSession` giữ **trong RAM** (không persist) → mỗi lần mở app lại nhắc tối đa 1 lần. Nếu config được refresh giữa phiên và vẫn `optional` → **không** hiện lại.

### 4.2 `optional`

- Widget: `showDialog(barrierDismissible: true)`, 2 nút: **Cập nhật** / **Để sau**.
- **Cập nhật** → `launchUrl(Uri.parse(storeUrl), mode: LaunchMode.externalApplication)`; telemetry `update_clicked`.
- **Để sau** / back / tap ngoài → đóng, chuyển `suppressedForSession`; telemetry `update_later`.
- Hiện dialog → telemetry `update_prompt_shown`.
- Ads **vẫn hoạt động bình thường** ở trạng thái này.
- `store_url` null/rỗng → **không hiện dialog** (không có hành động khả thi).

### 4.3 `force`

- Overlay chặn ở **cấp gốc** (`MaterialApp.builder`), phủ trên `HomeScreen` (`main.dart:102`) để không màn hình con nào lọt qua.
- `PopScope(canPop: false)` → nút back hệ thống không thoát được; không barrier tap-outside; **không có** nút "Để sau"/đóng.
- **Không load, không show ads** (server cũng đã đặt `ads.enabled=false`, reason `force_update` — docs dòng 153; client tự chặn thêm một lớp).
- Mở store qua `url_launcher` như trên. Xử lý an toàn khi không mở được:
  - `store_url` null/rỗng **hoặc** `launchUrl` trả `false` **hoặc** ném exception → **giữ nguyên màn chặn**, hiển thị thông báo lỗi + nút **Thử lại**; tuyệt đối không tự bỏ chặn.
  - Bổ sung nút "Sao chép liên kết" khi có `store_url` để người dùng còn đường thoát thủ công.
- Telemetry `force_update_shown` (1 lần/phiên).

### 4.4 Nội dung hiển thị

`app_update.message` nullable (`openapi.yaml:147-152`). Thứ tự ưu tiên: `message.title`/`message.body` từ server → nếu null dùng chuỗi i18n cục bộ trong `lib/l10n/` (khoá đề xuất: `update_title`, `update_body_optional`, `update_body_force`, `update_action_update`, `update_action_later`, `update_store_error`). Bổ sung khoá cho cả `vi` và `en` (app khai báo 2 locale tại `main.dart:31`).

---

## 5. Dependency / version matrix

### 5.1 Gỡ bỏ

| Package | Khai báo | Đã khoá | Loại |
|---|---|---|---|
| `firebase_core` | `pubspec.yaml:41` `^3.14.0` | `3.15.2` | direct — **xoá** |
| `cloud_firestore` | `pubspec.yaml:42` `^5.6.9` | `5.6.12` | direct — **xoá** |
| `firebase_core_platform_interface` | — | `6.0.0` | transitive — tự biến mất |
| `firebase_core_web` | — | `2.24.1` | transitive — tự biến mất |
| `cloud_firestore_platform_interface` | — | `6.6.12` | transitive — tự biến mất |
| `cloud_firestore_web` | — | `4.4.12` | transitive — tự biến mất |

### 5.2 Bổ sung

| Package | Version trong docs (mục 8) | Version có sẵn trong pub cache máy hiện tại | Đề xuất |
|---|---|---|---|
| `dio` | `^5.0.0` | `dio-5.9.0` | `^5.9.0` — đã có sẵn trong cache, không cần tải mới |
| `uuid` | `^4.0.0` | `uuid-4.5.1`, `uuid-4.5.2` | `^4.5.2` |
| `url_launcher` | `^6.0.0` | `url_launcher-6.3.1`, `url_launcher-6.3.2` | `^6.3.2` |
| `package_info_plus` | `^8.0.0` | **KHÔNG có trong pub cache** | **Cần Team Lead xác minh version mới nhất tương thích trên pub.dev** — không có mạng để kiểm chứng, không đoán số. Mốc tối thiểu theo docs: `^8.0.0` |

### 5.3 Giữ nguyên (không nâng trong phạm vi task này)

| Package | Đã khoá | Ghi chú |
|---|---|---|
| `shared_preferences` | `2.5.3` (`pubspec.yaml:38` `^2.5.3`) | Docs yêu cầu `^2.0.0` — đã thoả |
| `google_mobile_ads` | `6.0.0` (`pubspec.yaml:40` `^6.0.0`) | Docs gợi ý `^9.0.0`. **Không nâng ở task này** — thuộc phạm vi Task #5 và cần Product Owner duyệt (breaking changes + yêu cầu nền tảng, theo global CLAUDE.md) |
| `easy_localization`, `flutter_fortune_wheel`, `rxdart`, `flutter_localization`, `cupertino_icons` | — | Không liên quan |

**SDK/toolchain — không đổi**: `pubspec.yaml:22` `sdk: ^3.7.2`; `pubspec.lock` resolve `dart >=3.8.0 <4.0.0`, `flutter >=3.27.0`; toolchain thực tế đã xác minh ở Gate 1 (checkpoint task 2): Flutter 3.38.9 / Dart 3.10.8. Gate 3 **không** được nâng constraint để "cho hợp version".

### 5.4 Việc cần Product Owner duyệt riêng

1. **Xoá `android/app/google-services.json`** — file đang được git track. Sau khi xoá cần Product Owner: (a) thu hồi/hạn chế API key Android trong Google Cloud Console của project `luckyround-a11ee`; (b) xử lý dữ liệu Firestore `ad_config/1`; (c) quyết định giữ hay xoá project Firebase. Việc console nằm ngoài repo, agent không làm được.
2. **Ghi lại giá trị thật của `ad_config/1`** trước khi xoá (đặc biệt `initPoint`, `primaryColor`) để chốt `AppDefaults` đúng baseline — xem R2.
3. **Sửa iOS `PRODUCT_BUNDLE_IDENTIFIER`** — xem R1; global CLAUDE.md cấm đổi Bundle ID khi chưa được yêu cầu.

### 5.5 Bảng rủi ro

| ID | Mức | Rủi ro | Bằng chứng | Giảm thiểu |
|---|---|---|---|---|
| R1 | **Critical** | iOS gửi sai `application_identifier` → API trả 404 `app_not_found` → iOS không bao giờ có ads | `ios/Runner.xcodeproj/project.pbxproj:372,552,575` = `com.example.spinWheel`, khác `com.alotoday.luckyround` (`android/app/build.gradle.kts:33`) | Product Owner quyết định đổi Bundle ID iOS; đồng thời đăng ký platform iOS trên Admin. **Trạng thái đăng ký iOS trên Admin: chưa xác nhận** (không có nguồn nào trong repo xác minh được) |
| R2 | **Major** | `initPoint` / `primaryColor` thật trên Firestore có thể khác giá trị mặc định trong code → người dùng cài mới nhận số điểm/màu khác sau khi gỡ Firebase | Chỉ đọc được fallback trong code (`system_config_repository.dart:33-34`, `system_config_storage.dart:27-28`), không đọc được console | Product Owner xuất giá trị thật từ Firebase Console trước Gate 3 |
| R3 | **Major** | Người dùng bế tắc khi ads không khả dụng và `USER_POINT == 0` | `button_ads_widget.dart:212-222`, `:246-252` | Quyết định sản phẩm (§3.6) |
| R4 | **Major** | Ba nơi khai báo google-services plugin, hai version khác nhau (`4.3.15` vs `4.4.0`) → xoá sót một chỗ sẽ gây lỗi build khó chẩn đoán | `android/settings.gradle.kts:20`, `android/build.gradle.kts:24`, `android/app/build.gradle.kts:9` | Checklist §1.7 bắt buộc grep cả 3 file |
| R5 | **Major** | `google-services.json` đã nằm trong lịch sử git → xoá file không xoá được lịch sử | `git ls-files` xác nhận tracked; `.gitignore` không có entry | Rotate API key phía Google Cloud (xử lý lịch sử git là quyết định riêng của Product Owner, chi phí cao) |
| R6 | Minor | Đổi ngữ nghĩa `adInterval` → `cooldown_sec` có thể làm tần suất hiển thị ads thay đổi so với hiện tại | `button_ads_widget.dart:88-92` chỉ delay reload, không gate show | Nêu rõ trong báo cáo Gate 3; giá trị cụ thể do server cấu hình, Product Owner kiểm chứng sau khi phát hành |
| R7 | Minor | Chưa có UMP consent ở bất kỳ đâu — docs mục 12.9 yêu cầu xử lý consent trước khi request ads | `grep -i consent\|ump` trên `lib/`, `ios/`, `android/app/src` = 0 kết quả | Thuộc phạm vi Task #5 (UMP + AdMob policy) |

---

## 6. Đề xuất chia task cho Gate 3 (chưa tạo task — chờ Gate 2 được duyệt)

| # | Nội dung | File sở hữu | Phụ thuộc |
|---|---|---|---|
| A | Thêm `AppConfig` + `AppDefaults`; gỡ 4 field cố định khỏi `SystemConfigDTO`/`SystemConfigStorage` | `lib/config/**`, `lib/dtos/system_config_dto.dart`, `lib/services/shared_preferences/system_config_storage.dart` | — |
| B | Tầng remote config (api/models/cache/repository/installation_id) | `lib/services/remote_config/**` | A |
| C | Gỡ Firebase khỏi Dart + Gradle + `pubspec.yaml`; viết lại `SystemConfigRepository` | `lib/main.dart`, `lib/features/system_config/**`, `android/**.gradle.kts`, `pubspec.yaml` | B |
| D | Đấu nối `AdsManager` vào remote config (cooldown/cap/max_retry) | `lib/widgets/button_ads_widget.dart` | B |
| E | App Update gate (optional dialog + force blocking) + chuỗi i18n | `lib/features/app_update/**`, `lib/l10n/**` | B |
| F | Telemetry (tuỳ chọn, có thể hoãn) | `lib/services/remote_config/telemetry_service.dart` | B |

Task A/B không đụng file với D/E → chạy song song được sau khi B xong. C phải chạy **sau** B để app không có khoảng thời gian mất nguồn config. D và E không giao file.

---

## 7. Mục chưa xác nhận (không suy đoán)

1. **Platform iOS đã đăng ký trên Admin hay chưa** — không có nguồn nào trong repo xác minh được.
2. **Version mới nhất của `package_info_plus`** tương thích Dart hiện tại — không có mạng, không có trong pub cache máy.
3. **Giá trị thật của document Firestore `ad_config/1`** — cần Product Owner.
4. **Firestore Security Rules hiện hành** — không có trong repo (đã ghi nhận ở Gate 1).
