# Gate 3 — Backend 3B: Gỡ Firebase + viết lại startup sequence

- Task: #7 `[gate:3]` — backend-developer
- Ngày: 2026-07-28

## 1. Kết quả nghiệm thu "hết Firebase"

```
grep -riE "firebase|google-services|com\.google\.gms" \
     pubspec.yaml pubspec.lock lib/ \
     android/app/build.gradle.kts android/build.gradle.kts android/settings.gradle.kts
→ 0 kết quả (exit 1)
```

`pubspec.lock` không còn `firebase_core`/`cloud_firestore` và 4 package transitive (`firebase_core_platform_interface`, `firebase_core_web`, `cloud_firestore_platform_interface`, `cloud_firestore_web`) — tự biến mất sau `flutter pub get`, **không sửa tay `pubspec.lock`**.

Còn sót duy nhất: `android/.gradle/8.10.2/executionHistory/executionHistory.bin` (build cache nhị phân, sạch sau `flutter clean`, không phải source).

## 2. File thay đổi

| File | Thay đổi |
|---|---|
| `pubspec.yaml` | Xoá `firebase_core`, `cloud_firestore` |
| `lib/main.dart` | Xoá import + `Firebase.initializeApp()`; viết lại startup sequence (mục 3) |
| `lib/features/system_config/repositories/system_config_repository.dart` | Viết lại: bỏ Firestore, chỉ còn `seedInitialUserData()` dùng `AppDefaults` |
| `lib/dtos/system_config_dto.dart` | **Xoá file** |
| `lib/services/shared_preferences/system_config_storage.dart` | **Xoá file** |
| `lib/widgets/button_ads_widget.dart` | Xoá hẳn `AdsManager`; đấu nối `RewardedAdSession` |
| `lib/widgets/dialog_watch_ad_widget.dart`, `lib/features/user_point/screens/point_screen.dart`, `lib/features/customize/screen/customize_spin_screen.dart` | Thay `SystemConfigStorage…primaryColor` → `AppDefaults.primaryColor` (bắt buộc vì storage đã bị xoá) |
| `android/app/build.gradle.kts`, `android/build.gradle.kts`, `android/settings.gradle.kts` | Xoá cả **3** khai báo plugin `com.google.gms.google-services` (2 version khác nhau: 4.3.15 và 4.4.0) |
| `android/app/google-services.json` | Xoá khỏi working tree + `git rm --cached` (không rewrite lịch sử git) |
| `.gitignore` | Thêm `android/app/google-services.json`, `ios/Runner/GoogleService-Info.plist`, `macos/Runner/GoogleService-Info.plist`, `lib/firebase_options.dart` |

## 3. Startup sequence mới (`main.dart`)

```
WidgetsFlutterBinding.ensureInitialized()
→ FlutterNativeSplash.preserve()
→ EasyLocalization.ensureInitialized()
→ SharedPreferences.getInstance()
→ _initialStorageService()            (local, cờ USER_LOAD_INIT_DATA)
→ SystemConfigRepository.seedInitialUserData()   (local, 1 lần/lượt cài đặt)
→ runApp()                            ← KHÔNG await network trước điểm này
→ unawaited(_bootstrapRemoteServices())
     ├─ RemoteConfigRepository.bootstrap()   (cache đồng bộ → fetch → validate → cache)
     └─ RewardedAdSession.prepareOnce(config còn hạn)
           consent → canRequestAds → resolve unit → MobileAds.initialize() ×1 → RewardedAd.load() ×1
```

Ad đã load được **giữ nguyên** cho tới khi người dùng bấm nút; không tự động show. Cấu hình hết hạn (`isUsable == false`) được truyền vào `prepareOnce` dưới dạng `null` → `BLOCKED_CONFIG`, không gọi `RewardedAd.load()`.

## 4. Quyết định thiết kế

1. **Giữ `lib/features/system_config/` thay vì xoá cả feature.** `SystemConfigRepository` được viết lại thành cầu nối local (`AppDefaults` → `UserStorage`), giữ nguyên vị trí file và cơ chế seed 1-lần-duy-nhất theo cờ `USER_LOAD_INIT_DATA`. Đây là phương án ít phá vỡ cấu trúc nhất; `main.dart` chỉ đổi tên lời gọi (`processSystemConfig` → `seedInitialUserData`).
2. **Điểm người dùng hiện có KHÔNG bị reset.** `seedInitialUserData()` return sớm khi `isUserLoadInitData() == true`. `initialUserPoint = 3` chỉ áp dụng cho cài đặt mới.
3. **Xoá hẳn `SystemConfigDTO` + `SystemConfigStorage`** vì cả 8 field đều không còn nguồn: 4 field ads chuyển sang API, 4 field còn lại chuyển sang `AppDefaults`. Giữ lại sẽ tạo 2 nguồn sự thật cho `primaryColor`.
4. **Xoá plugin google-services Gradle ngay ở 3B** (thay vì để 3C). Nếu để lại trong khi `google-services.json` đã bị xoá, mọi build Android sẽ hỏng ngay lập tức trong khoảng thời gian giữa 3B và 3C — và task #9/#10 (frontend) được mở khoá ngay sau 3B. Phần còn lại của toolchain (AGP/Gradle/JDK/NDK/pin SDK) vẫn thuộc 3C.
5. `LAST_AD_TIME` (ghi thô, không nơi nào đọc) bị xoá cùng `AdsManager` — cooldown/cap nay do cấu hình API quyết định, không còn khoá prefs mồ côi.

## 5. Kiểm tra đã chạy

| Lệnh | Kết quả |
|---|---|
| `flutter pub get` | pass — gỡ 7 dependency |
| `dart format .` | pass — xem cảnh báo mục 6 |
| `flutter analyze` | **44 issue** (baseline Gate 1: 47) — **0 error**; 6 warning còn lại đều là `unused_import` liquid_glass **có từ trước**, không do task này |
| `flutter build apk --debug` | **FAIL** — xem mục 7 |

Không có test tự động (dự án chưa có thư mục `test/`).

## 6. CẢNH BÁO — `dart format .` reformat 11 file không liên quan

Việc nâng `environment.sdk` từ `^3.7.2` lên `>=3.10.0 <4.0.0` (bắt buộc theo quyết định PO cho `google_mobile_ads 9.0.0`) làm đổi **language version** dùng để chọn quy tắc formatter. Hệ quả: `dart format .` reformat lại 11 file **không nằm trong phạm vi task**:

`activity_spin_screen.dart`, `film_spin_screen.dart`, `food_spin_screen.dart`, `yes_no_spin_screen.dart`, `home_screen.dart`, `stats_screen.dart`, `color_util.dart`, `custom_container_widget.dart`, `header_widget.dart`, `liquid_glass_{container,group,setting}.dart`.

Đây **chỉ là thay đổi định dạng, không đổi hành vi**. Giữ lại vì nếu revert thì `dart format --set-exit-if-changed` (quality gate QA task #11) sẽ fail. Nêu ra để reviewer không nhầm là mở rộng phạm vi — có thể revert riêng từng file nếu Product Owner muốn tách thành commit định dạng riêng.

## 7. BLOCKER build hiện tại — thuộc phạm vi task 3C

`flutter build apk --debug` FAIL tại `:app:checkDebugAarMetadata`:

```
1. androidx.browser:browser:1.9.0    requires Android Gradle plugin 8.9.1 or higher.
2. androidx.core:core-ktx:1.17.0     requires Android Gradle plugin 8.9.1 or higher.
3. androidx.core:core:1.17.0         requires Android Gradle plugin 8.9.1 or higher.
   This build currently uses Android Gradle plugin 8.7.0.
```

Nguyên nhân: dependency mới (`google_mobile_ads 9.0.0`, `url_launcher`) kéo theo androidx 1.17.0 yêu cầu AGP ≥ 8.9.1, trong khi project đang ở AGP 8.7.0. **Không phải lỗi của thay đổi Dart trong 3B** — và chính là lý do PO đã chốt nâng **AGP 8.10.0 / Gradle 8.11.1** ở task 3C. Build sẽ được xác minh lại ngay trong 3C.
