# Gate 3 — Backend 3A: Core services scaffolding

- Task: #6 `[gate:3]` — backend-developer
- Ngày: 2026-07-28
- Phạm vi: **chỉ tạo file mới** + `pubspec.yaml` (dependency). Chưa gỡ Firebase, chưa sửa `main.dart`, chưa đụng Gradle/Android.

## 1. File mới đã tạo

| File | Nội dung |
|---|---|
| `lib/config/app_config.dart` | `appCode='luckyround'`, `baseUrl`, `androidApplicationIdentifier`, `expectedAdMobPublisherId='8286460050735630'`, timeout Dio |
| `lib/config/app_defaults.dart` | `initialUserPoint=3`, `primaryColor` (typed `Color(0xFF1F72F3)`), `defaultTheme='auto'`, `validThemes`, `resolveLanguage()`, `resolveTheme()` |
| `lib/services/remote_config/remote_config_models.dart` | `RemoteConfig`/`AppUpdateConfig`/`AdsAccess`/`AdsConfig`/`AdUnitConfig`, enum-safe parse, clamp TTL |
| `lib/services/remote_config/remote_config_api.dart` | Dio client `POST /api/v1/config`, `RemoteConfigErrorKind`, `ConfigRequestPayload` |
| `lib/services/remote_config/remote_config_cache.dart` | Cache last-known-good (raw JSON + TTL + trusted flag), `invalidate()` |
| `lib/services/remote_config/remote_config_repository.dart` | Điều phối fetch → validate → cache → `ValueNotifier<RemoteConfigSnapshot>` |
| `lib/services/remote_config/installation_id_service.dart` | UUID v4 ổn định theo lượt cài đặt |
| `lib/services/ads/consent_gateway.dart` | UMP, memoized `Future`, error containment |
| `lib/services/ads/ad_unit_resolver.dart` | Validate format/publisher, sample ID cho non-release, `BLOCKED_CONFIG` |
| `lib/services/ads/rewarded_ad_session.dart` | State machine preload-once/show-once theo phiên |

## 2. Dependency (`pubspec.yaml`)

- `environment.sdk`: `^3.7.2` → `>=3.10.0 <4.0.0`.
- `google_mobile_ads`: `^6.0.0` → `^9.0.0` (khoá **9.0.0**).
- Thêm: `dio ^5.9.0` (khoá 5.11.0), `uuid ^4.5.2` (4.6.0), `url_launcher ^6.3.2` (6.3.2), `package_info_plus ^8.3.1` (8.3.1 — **không** dùng 10.x).
- **Chưa gỡ** `firebase_core`/`cloud_firestore`: `main.dart` và `SystemConfigRepository` vẫn đang dùng, gỡ trong task 3B để tránh làm hỏng analyze giữa chừng.

API `google_mobile_ads 9.0.0` đã được đọc trực tiếp trong pub cache (`D:/pub-cache/hosted/pub.dev/google_mobile_ads-9.0.0`), không giả định theo bản cũ. Xác nhận: export UMP giữ nguyên (`consent_information/consent_form/consent_request_parameters/form_error`); `RewardedAd.load/show`, `FullScreenContentCallback`, `MobileAds.instance.initialize()` giữ nguyên signature; `requestConsentInfoUpdate` vẫn là callback-based (`void`).

## 3. Quyết định thiết kế cần biết

1. **Bước 9 (validate ad_unit_id) đặt tại `AdUnitResolver`, không đặt trong parser.** Parser giữ nguyên unit thô; `AdUnitResolver` là điểm thực thi duy nhất và trả `AdBlockReason` chính xác (`malformedId` / `publisherMismatch` / `sampleIdInRelease`). Hiệu lực giống nhau (unit sai không bao giờ được load), nhưng giữ được lý do chặn cho telemetry thay vì im lặng loại bỏ unit.
2. **Nhánh `access.status == unknown`** cài đúng §3.7: nếu có cache còn hạn và `trusted`, phần `ads` lấy từ cache đó, phần `app_update` vẫn lấy từ response mới; không có cache tin cậy → tắt ads. Không suy đoán ID.
3. **Debug/profile luôn dùng Google sample rewarded unit** (`!kReleaseMode`), kể cả khi API trả unit thật — chặn nguy cơ invalid traffic. Hệ quả: trong debug các nhánh chặn theo config (force update, ads disabled) không được đánh giá, đúng bảng quyết định Gate 2.
4. **`prepareOnce()` thực hiện bước 3-7** của trình tự 9 bước (consent → canRequestAds → resolve config → `MobileAds.initialize()` → `RewardedAd.load()`), mỗi phần đúng 1 lần/phiên. Không có `Timer`, không retry, không reload sau dismiss/show-fail/earned. Bước 1-2 (cold start, nạp config) và bước 8-9 (giữ ad, show khi user bấm) thuộc `main.dart` (3B) và UI (3D).
5. **Phiên = process/isolate**: `static final RewardedAdSession instance`. Không có `WidgetsBindingObserver`, không persist cờ.
6. **Chống cộng thưởng trùng**: `_rewardGranted` gán đồng bộ ngay trong `onUserEarnedReward` trước mọi `await`; `_showAttemptedThisSession` gán trước `await` đầu tiên của `showOnce()`.
7. `initPoint = 3` chỉ là hằng số; cơ chế seed 1-lần-duy-nhất (`USER_LOAD_INIT_DATA`) chưa bị đụng tới — sẽ giữ nguyên khi viết lại `SystemConfigRepository` ở 3B, **không reset điểm người dùng hiện có**.
8. `integrity_token` không bao giờ được gửi, log hay cache (bỏ hẳn khoá khỏi request body vì `additionalProperties: false`).

## 4. CẢNH BÁO — mismatch AdMob App ID (chưa xử lý, cần Product Owner)

`android/app/src/main/AndroidManifest.xml:37` hiện vẫn khai báo:

```
com.google.android.gms.ads.APPLICATION_ID = ca-app-pub-3671223354020315~4990318161
```

Product Owner cung cấp App ID Android là `ca-app-pub-8286460050735630~1889653319` — **khác publisher**. Đã xác minh lại trực tiếp trong task này (lần thứ 3, độc lập). **Không sửa Manifest** vì không nằm trong phạm vi task và đây là dữ liệu mâu thuẫn cần Product Owner đính chính.

Ảnh hưởng thực tế nếu không xử lý trước khi phát hành: `AdUnitResolver` chỉ chấp nhận Ad Unit ID thuộc publisher `8286460050735630`, trong khi SDK khởi tạo bằng App ID thuộc publisher `3671223354020315` → cấu hình không nhất quán, rất nhiều khả năng ads không phục vụ được ở release. Cần quyết định trước Gate 4.

## 5. Kiểm tra đã chạy

| Lệnh | Kết quả |
|---|---|
| `flutter pub get` | pass — 27 dependency thay đổi, resolve `google_mobile_ads 9.0.0` |
| `dart format` (10 file mới/sửa) | pass — 3 file được format lại |
| `flutter analyze` | **47 issue**, đúng bằng baseline Gate 1; **0 issue phát sinh từ file mới** (0 error) |

Chưa chạy test (dự án không có thư mục `test/` — QA task #11 phụ trách). Chưa build (thuộc 3C/QA).
