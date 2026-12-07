# Gate 1 — Audit kiến trúc & tính năng: spin_app2 (lucky_round)

- **Agent**: architect-risk-analyst
- **Task**: #1 `[gate:1]`
- **Ngày**: 2026-07-28
- **Phạm vi**: READ-ONLY. Đã đọc toàn bộ 23 file `.dart` trong `lib/`, `pubspec.yaml`, `analysis_options.yaml`, `android/app/build.gradle.kts`, `android/app/src/main/AndroidManifest.xml`, `ios/Runner/Info.plist` (chỉ grep khóa cấu hình), `lib/l10n/*.json`, `docs/*`.
- **Không đọc nội dung**: `android/app/google-services.json`, `android/app/keystore.jks`, `android/key.properties` — chỉ ghi nhận sự tồn tại và trạng thái Git.
- **Token profile**: `.ai-team/token-profile.json` (đã áp dụng; báo cáo trích dẫn `file:dòng`, không dán nguyên văn source).

> Lưu ý phương pháp: báo cáo này dựa trên **đọc code tĩnh**. Chưa chạy `flutter analyze`, `flutter test`, `flutter build` (thuộc Task #2). Các mục ghi "cần xác minh" là **giả thuyết/rủi ro**, không phải lỗi đã xác nhận.

---

## 1. Công nghệ

| Thành phần | Phiên bản khai báo | Mục đích thực tế trong code |
|---|---|---|
| Dart SDK | `^3.7.2` (`pubspec.yaml:22`) | Ràng buộc SDK |
| Flutter toolchain cài đặt | **3.38.9 stable** (`flutter --version`) | Toolchain thực tế trên máy dev |
| `google_mobile_ads` | `^6.0.0` | **Chỉ Rewarded Ad** (`lib/widgets/button_ads_widget.dart:14-108`). Không có banner/interstitial/app-open/native |
| `firebase_core` | `^3.14.0` | `Firebase.initializeApp()` tại `lib/main.dart:25` |
| `cloud_firestore` | `^5.6.9` | Đọc remote config 1 lần lúc khởi động (`system_config_repository.dart:17-21`) |
| `easy_localization` | `^3.0.7+1` | i18n vi/en, asset `lib/l10n/` (`main.dart:30-36`) |
| `shared_preferences` | `^2.5.3` | Toàn bộ persistence cục bộ (config + điểm + ngôn ngữ + theme) |
| `flutter_fortune_wheel` | `^1.3.2` | Widget vòng quay ở 5 màn hình spin |
| `rxdart` | `^0.28.0` | Chỉ dùng `BehaviorSubject<int?>` làm cầu nối `selected` cho `FortuneWheel` |
| `flutter_localization` | `^0.3.3` | **Không được import ở bất kỳ file nào trong `lib/`** → dependency thừa |
| `cupertino_icons` | `^1.0.8` | Không thấy dùng `CupertinoIcons` trong `lib/` |
| dev: `flutter_lints` `^5.0.0` | | `analysis_options.yaml` chỉ include preset mặc định, không tùy chỉnh rule |
| dev: `flutter_native_splash` `^2.4.6` | | Được gọi **runtime** tại `main.dart:19-21` và `home_screen.dart:35` |
| dev: `flutter_launcher_icons` `^0.14.4` | | Chỉ dùng lúc generate icon |

Assets: `assets/images/` (16 PNG), `assets/fonts/` (SF_Pro_Rounded Regular + Bold), `assets/shaders/liquid_glass.frag`, `lib/l10n/{en,vi}.json` — tất cả đều tồn tại, khớp khai báo `pubspec.yaml:71-96`.

---

## 2. Kiến trúc tổng thể

**Không dùng state management framework nào** (không Provider/Bloc/Riverpod/GetX). State được quản lý thủ công bằng:

- `ValueNotifier` + `ValueListenableBuilder` cho state chia sẻ (điểm thưởng, trạng thái ad, kết quả quay).
- `StatefulWidget` + `setState` cho state cục bộ màn hình.
- **Singleton thủ công** (`_privateConstructor` + `static get instance`) cho 4 lớp: `SystemConfigRepository`, `UserPointRepository`, `SystemConfigStorage`, `UserStorage`, `AdsManager`.
- **Biến toàn cục** `late SharedPreferences sharedPrefs` (`main.dart:14`) — mọi storage class import ngược `package:lucky_round/main.dart` để truy cập (ví dụ `user_storage.dart:4`). Đây là **coupling ngược chiều** (service → entrypoint), khiến `lib/` gần như không thể unit-test nếu không khởi động app.

Phân lớp thực tế:

```
lib/
├── main.dart                 entrypoint + MyApp + biến global sharedPrefs
├── dtos/                     3 model thuần (không có toJson/fromJson/Equatable)
├── services/shared_preferences/   2 lớp truy cập SharedPreferences (tầng data)
├── features/<feature>/
│   ├── repositories/         2 repository (system_config, user_point)
│   └── screen(s)/            UI
├── food/screen/              ← LỆCH CHUẨN: nằm ngoài features/
├── utils/color_util.dart
└── widgets/                  widget dùng chung + widgets/liquid_glass/
```

Pattern "repository" ở đây **không phải repository pattern đầy đủ**: không có interface/abstraction, không DI, không tách data source. `SystemConfigRepository` gọi trực tiếp `FirebaseFirestore.instance` (`system_config_repository.dart:18`); `UserPointRepository` gọi trực tiếp `UserStorage.instance`.

Luồng khởi động (`main.dart:16-38`):
```
ensureInitialized → giữ splash → EasyLocalization.ensureInitialized
→ SharedPreferences.getInstance → Firebase.initializeApp
→ _initialStorageService (seed key mặc định nếu thiếu)
→ SystemConfigRepository.processSystemConfig (Firestore → SharedPreferences)
→ AdsManager.init (load rewarded ad đầu tiên)
→ runApp
```

---

## 3. Các project thành phần

Repo chứa **đúng 1 project Flutter**, không có thư mục backend/server/functions nào.

- Platform runner có mặt: `android/`, `ios/`, `web/`, `windows/`, `linux/`, `macos/`.
- Thư mục `init/` ở root **rỗng**.
- `docs/` chứa spec của một backend **bên ngoài repo** (xem mục 5).
- Không có `test/` ở root → **xác nhận: dự án không có bất kỳ test nào** (unit/widget/integration). `flutter_test` chỉ nằm ở `dev_dependencies`.

---

## 4. Màn hình & điều hướng

**Không dùng named route.** `MaterialApp` chỉ khai báo `home: const HomeScreen()` (`main.dart:102`); mọi điều hướng bằng `Navigator.push(MaterialPageRoute(...))` trực tiếp.

| # | File | Class | Chức năng | Đến từ đâu |
|---|---|---|---|---|
| 1 | `lib/features/home/screen/home_screen.dart` | `HomeScreen` | Trang chủ: 3 nút tròn glass + menu đổi ngôn ngữ/theme | `main.dart:102` (home) |
| 2 | `lib/features/film/screen/film_spin_screen.dart` | `FilmSpinWheelScreen` | Vòng quay thể loại phim (10 mục) | `home_screen.dart:199` |
| 3 | `lib/food/screen/food_spin_screen.dart` | `FoodSpinWheelScreen` | Vòng quay — **nội dung thực tế là thể loại NHẠC** (`Pop/Rock/Jazz…`, `food_spin_screen.dart:35-46`), nhãn nút là `'music'` | `home_screen.dart:220` |
| 4 | `lib/features/activity/screen/activity_spin_screen.dart` | `ActivitySpinWheelScreen` | Vòng quay hoạt động/trò chơi (10 mục) | `home_screen.dart:241` |
| 5 | `lib/features/stats/screen/stats_screen.dart` | `SpinStatisticsScreen` | Thống kê số lần/tỉ lệ mỗi mục | Nút biểu đồ ở film/food/activity |
| 6 | `lib/features/customize/screen/customize_spin_screen.dart` | `CustomizeScreen` | Sửa tên/màu mục, thêm/xoá mục (2–10 mục) | Nút bánh răng ở film/food/activity |
| 7 | `lib/features/user_point/screens/point_screen.dart` | `PointScreen` + `showPointBottomSheet()` | Bottom sheet điểm thưởng + nút xem quảng cáo nhận điểm | `header_widget.dart:103` (mọi màn hình có header) |
| 8 | `lib/features/yesno/screen/yes_no_spin_screen.dart` | `YesNoSpinWheelScreen` | Vòng quay Yes/No + thống kê | **KHÔNG CÓ ĐƯỜNG DẪN NÀO** (xem mục 9) |

Điều hướng phụ: `CustomizeScreen` và `SpinStatisticsScreen` có nút Home dùng `Navigator.popUntil((route) => route.isFirst)` (`customize_spin_screen.dart:508-510`, `stats_screen.dart:217`).

---

## 5. "API" — nội bộ vs HTTP thật

### 5a. API nội bộ (Dart)

| Lớp | Method công khai | Ghi chú |
|---|---|---|
| `SystemConfigRepository` | `processSystemConfig()` | Chỉ được gọi 1 lần ở `main.dart:55` |
| `UserPointRepository` | `pointNotifier`, `refreshPoint()`, `addPoint(int)`, `subtractPoint(int)` | `refreshPoint()` **không được gọi ở đâu** |
| `SystemConfigStorage` | `initialSystemConfigStorage()`, `updateSystemConfigStorage(dto)`, `getSystemConfigFromStorage()`, `isValid*Key()` | `getSystemConfigFromStorage()` bị gọi lại trong `build()` của nhiều widget |
| `UserStorage` | `initialUserStorage()`, `updateUserStorage(dto)`, `updateUserPoint/Language/Theme()`, `isUserLoadInitData()`, `getUserPoint/Language/Theme()` | |
| `AdsManager` | `init()`, `loadRewardedAd()`, `showRewardedAd(Function onReward)` | |
| `ColorUtil` | `fromHex(String)`, `toHex(Color)` | `toHex()` **không được gọi ở đâu** |

### 5b. HTTP thật — KHÔNG CÓ

Đã grep toàn bộ `lib/` với `http|Uri\.parse|dio|HttpClient|api|Dio` (không phân biệt hoa thường): **0 kết quả là lời gọi mạng**. Các match duy nhất là chuỗi con trong định danh `adIdIos`/`api` của comment. `pubspec.yaml` **không khai báo** `http` hay `dio`.

**Kết luận dứt khoát**: `docs/openapi.yaml` (title *AdMob Remote Config API*, server `https://your-installation.example.com`) và `docs/ADMOB_REMOTE_CONFIG_API_FLUTTER.md` (base URL production `https://api.huongnguyenads.com`) là **spec/tài liệu cho một backend NẰM NGOÀI repo này, và CHƯA được tích hợp vào app**. Không có một dòng client code nào gọi `/api/v1/config` hay `/api/v1/events/batch`.

Cơ chế remote config đang chạy thật sự là **Firestore**, không phải REST API đó. Khoảng cách giữa tài liệu và hiện trạng:

| Tính năng trong docs | Hiện trạng trong app |
|---|---|
| `POST /api/v1/config` lấy ad unit id theo app_code/platform | Thay bằng Firestore `ad_config/1` |
| `first_delay`, `cooldown`, `daily_cap`, `session_cap` | **Không có**. Chỉ có `adInterval` (delay reload) và `adWaitingTime` (backoff retry) |
| `app_update` (none/optional/force/off) | **Không có** |
| Telemetry `POST /api/v1/events/batch` | **Không có** |
| UMP consent | **Không có** (xem R-04) |
| Play Integrity token | **Không có** |
| `installation_id`, `cache_ttl_sec` | **Không có** |

---

## 6. Database & lưu trữ

### Cloud Firestore

- **Đúng 1 truy vấn duy nhất** trong toàn bộ app: `collection('ad_config').doc('1').get()` (`system_config_repository.dart:17-21`).
- Field đọc: `adIdAndroid`, `adIdIos`, `adInterval`, `adWaitingTime`, `initPoint`, `primaryColor`, `defaultLanguage`, `theme`.
- Chỉ đọc, không ghi. Không có auth (`firebase_auth` không có trong dependency) → truy cập ẩn danh/không xác thực.
- `primaryColor` được ghép chuỗi `'0xFF${data['primaryColor'] ?? '1F72F3'}'` (`:34`).

### SharedPreferences

| Key | Kiểu | Nguồn | File |
|---|---|---|---|
| `AD_ID_ANDROID`, `AD_ID_IOS` | String | Firestore | `system_config_storage.dart:13-14` |
| `AD_INTERVAL` (mặc định 0), `AD_WAITING_TIME` (mặc định 10) | int | Firestore | `:15-16` |
| `INIT_POINT` | int | Firestore | `:17` |
| `PRIMARY_COLOR` (mặc định `0xFF1F72F3`), `DEFAULT_LANGUAGE` (`vi`), `THEME` (`auto`) | String | Firestore | `:18-20` |
| `USER_LOAD_INIT_DATA` | bool | Cục bộ | `user_storage.dart:12` |
| `USER_POINT` | int | Cục bộ | `:13` |
| `USER_LANGUAGE`, `USER_THEME` | String | Cục bộ | `:14-15` |
| `LAST_AD_TIME` | String | Ghi tại `button_ads_widget.dart:248` | **Không có nơi nào đọc key này** |

---

## 7. Dịch vụ bên ngoài

### Firebase
- `android/app/google-services.json` — **tồn tại và ĐANG ĐƯỢC TRACK trong Git** (`git ls-files android/app`). Không đọc nội dung.
- Plugin `com.google.gms.google-services` được apply tại `android/app/build.gradle.kts:9`.
- **iOS: KHÔNG có `ios/Runner/GoogleService-Info.plist`** (thư mục `ios/Runner/` chỉ có `Info.plist`). Xem R-02.

### Google Mobile Ads
- **AdMob App ID (Android)** khai báo tại `android/app/src/main/AndroidManifest.xml:37`, meta-data `com.google.android.gms.ads.APPLICATION_ID`. Đây là **ID thật của publisher**, KHÔNG phải test App ID mẫu của Google. Giá trị đầy đủ không in ở đây.
- **iOS: KHÔNG có khoá `GADApplicationIdentifier` trong `ios/Runner/Info.plist`**, và **0 mục `SKAdNetworkIdentifier`**. Xem R-02, R-09.
- **Ad Unit ID không hard-code trong repo** — lấy runtime từ Firestore rồi cache vào SharedPreferences (`button_ads_widget.dart:40-47`). Không thể xác định thật/test từ source; phụ thuộc dữ liệu Firestore.
- Chỉ tích hợp **Rewarded Ad**. Không có UMP/consent form.

### Trạng thái Git của file nhạy cảm

| File | Tồn tại | Được ignore | Được track |
|---|---|---|---|
| `android/app/google-services.json` | có | **không** | **CÓ — đã nằm trong Git** |
| `android/app/keystore.jks` | có | có (`android/.gitignore:14` `**/*.jks`) | không |
| `android/key.properties` | có | có (`android/.gitignore:12`) | không |
| `ios/Runner/GoogleService-Info.plist` | **không có** | — | — |

---

## 8. Tính năng hoàn chỉnh vs làm dở

| Feature | Trạng thái | Bằng chứng |
|---|---|---|
| `home` | Hoàn chỉnh | Có ~88 dòng UI cũ bị comment (`home_screen.dart:73-160`) |
| `film` | Hoàn chỉnh | |
| `food` (thực chất là Music) | Hoàn chỉnh về chức năng, **sai tên** | Thư mục `lib/food/`, class `FoodSpinWheelScreen`, biến `_foodChoices` nhưng dữ liệu là thể loại nhạc |
| `activity` | Hoàn chỉnh | |
| `stats` | Hoàn chỉnh | Tooltip `'Trang chủ'` hard-code tiếng Việt (`stats_screen.dart:224`) |
| `customize` | Hoàn chỉnh, có rủi ro index (R-07) | |
| `user_point` | Hoàn chỉnh | |
| `system_config` | **Làm dở**: chỉ có repository, **không có màn hình cấu hình nào** | Thư mục chỉ chứa `repositories/` |
| `yesno` | Code hoàn chỉnh nhưng **chết** — không truy cập được | Không có `Navigator.push` nào tới `YesNoSpinWheelScreen` |
| Kiếm điểm khi hết điểm | **Làm dở rõ rệt** | `button_ads_widget.dart:163-166`: nhánh `isOutOfPoint` bị comment toàn bộ, chỉ còn comment `// ✅ Tạm thời chỉ cộng 1 điểm khi xem quảng cáo`; `checkAvailable()` trả `false` và logic tiêu đề nút bị comment (`:216-231`) |
| Lưu tuỳ chỉnh vòng quay | **Không có** | `_statistics` chỉ nằm trong State, mất khi thoát màn hình. Không ghi SharedPreferences |
| Lưu thống kê spin | **Không có** | `_totalSpins`/`count` reset mỗi lần mở màn hình |
| Áp dụng `theme` từ config | **Làm dở** | `MyApp` cứng `themeMode: ThemeMode.system` (`main.dart:76`); `USER_THEME` chỉ dùng để chọn **ảnh nền**, và mỗi màn hình đọc `_themeCode` **một lần lúc khởi tạo State** → đổi theme ở Home không cập nhật màn hình đang mở |
| `SystemConfigDTO.defaultLanguage` | Đọc nhưng gần như không dùng | Chỉ dùng ở lần seed đầu tiên (`system_config_repository.dart:49`) |

---

## 9. Code chưa được kết nối (dead code)

| Mục | Vị trí | Ghi chú |
|---|---|---|
| `YesNoSpinWheelScreen` (401 dòng) | `lib/features/yesno/screen/yes_no_spin_screen.dart` | Không có route/`Navigator.push` nào. Là **nơi duy nhất** dùng `OCLiquidGlass*` → toàn bộ hệ shader liquid glass hiện không hiển thị ở đâu |
| `lib/widgets/liquid_glass/liquid_glass_group.dart` (622 dòng) | | **Không file nào import**. Trùng lặp 100% với `liquid_glass_setting.dart` |
| `lib/widgets/liquid_glass/liquid_glass_container.dart` (622 dòng) | | **Không file nào import**. Trùng lặp 100% với `liquid_glass_setting.dart` |
| `ColorUtil.toHex()` | `lib/utils/color_util.dart:25` | Không được gọi. Dùng `color.alpha/.red/.green/.blue` (API cũ đã deprecated từ Flutter 3.27) |
| `UserPointRepository.refreshPoint()` | `user_point_repository.dart:17` | Không được gọi |
| `_ButtonAdsWidgetState.formatDuration()` | `button_ads_widget.dart:235` | Không được gọi |
| Key `LAST_AD_TIME` | ghi tại `button_ads_widget.dart:248` | Ghi nhưng không đọc |
| `HeaderWidget.title` | `header_widget.dart:11` | Chưa có nơi nào truyền `title` |
| Import thừa `liquid_glass_setting.dart` | `header_widget.dart:5`, `stats_screen.dart:7`, `customize_spin_screen.dart:12`, `film_spin_screen.dart:14`, `food_spin_screen.dart:14`, `activity_spin_screen.dart:14` | 6 file import nhưng **không dùng** symbol nào |
| Dependency `flutter_localization` | `pubspec.yaml:37` | Không import ở đâu (app dùng `easy_localization`) |
| Key i18n `enter_amount` | `lib/l10n/vi.json:12` | Không dùng; cũng không có trong `en.json` |
| Thư mục `init/` | root | Rỗng |
| ~88 dòng UI bị comment | `home_screen.dart:73-160` | Menu cũ, tham chiếu asset không tồn tại (`ic-yesno.png`, `ic-food.png`, `ic-activity.png`) |

---

## 10. Danh sách rủi ro

### CRITICAL

| ID | Rủi ro | Vị trí | Chi tiết & đề xuất |
|---|---|---|---|
| **R-01** | `build.gradle.kts` bị sửa **chưa commit**, hạ `minSdk` xuống mức mặc định của Flutter | `android/app/build.gradle.kts:36` | `git diff` cho thấy `- minSdk = 23` → `+ minSdk = flutter.minSdkVersion`. `google_mobile_ads` 6.x, `firebase_core` 3.x, `cloud_firestore` 5.x đều yêu cầu **minSdk ≥ 23**. Nếu `flutter.minSdkVersion` < 23 thì build Android hỏng. **Đây là thay đổi chưa commit của người dùng — KHÔNG được tự hoàn tác.** Cần hỏi Product Owner ý định trước khi làm gì. |
| **R-02** | iOS thiếu toàn bộ cấu hình Firebase + AdMob | `ios/Runner/` | Không có `GoogleService-Info.plist` → `Firebase.initializeApp()` (`main.dart:25`) sẽ ném exception khi chạy iOS. Không có `GADApplicationIdentifier` trong `Info.plist` → Google Mobile Ads SDK crash lúc khởi tạo trên iOS. **Nhánh iOS gần như chắc chắn không chạy được.** Cần xác nhận với Product Owner: iOS có nằm trong phạm vi phát hành không? |
| **R-03** | `proguard-rules.pro` được tham chiếu nhưng **không tồn tại** | `android/app/build.gradle.kts:57-62` | `isMinifyEnabled = true` + `isShrinkResources = true` + `proguardFiles(..., "proguard-rules.pro")` nhưng `android/app/proguard-rules.pro` không có trên đĩa → **build release Android thất bại**. Ngoài ra minify không có rule giữ lớp cho Firestore/AdMob dễ gây lỗi runtime chỉ xuất hiện ở bản release. |
| **R-04** | Không có UMP / consent quảng cáo | toàn app | `google_mobile_ads` 6.x có `ConsentInformation`/`ConsentForm` nhưng app không gọi. Phân phối tại EEA/UK (và một số vùng khác) **vi phạm chính sách Google**, có thể bị từ chối/đình chỉ tài khoản AdMob. |

### MAJOR

| ID | Rủi ro | Vị trí | Chi tiết & đề xuất |
|---|---|---|---|
| **R-05** | Người dùng hết điểm là **ngõ cụt trong luồng chính** | `button_ads_widget.dart:163-166`, `:216-219`; các `_triggerSpin()` | Khi `point <= 0`, nút Spin bị vô hiệu ở cả 4 màn quay. `ButtonAdsWidget` với `isReward=false` trả `checkAvailable()=false` và nhánh cộng điểm bị comment. Người dùng **chỉ** có thể kiếm điểm qua bottom sheet điểm (bấm icon điểm ở header) — không có gợi ý nào ở màn hình quay. Nếu `initPoint` trên Firestore = 0 (mặc định `system_config_storage.dart:27`), người dùng mới **không quay được lần nào**. |
| **R-06** | 3 file liquid glass khai báo **trùng tên class ở cấp top-level** | `lib/widgets/liquid_glass/{liquid_glass_setting,liquid_glass_group,liquid_glass_container}.dart` | Cả 3 cùng định nghĩa `OCLiquidGlassSettings`, `OCLiquidGlassGroup`, `OCLiquidGlass`, `ShapeData`. Chỉ khác **đường dẫn shader**: `setting` dùng `assets/shaders/liquid_glass.frag` (đúng, khớp `pubspec.yaml:77`), 2 file kia dùng `packages/oc_liquid_glass/shaders/liquid_glass.frag` (**không tồn tại** — package `oc_liquid_glass` không có trong dependency → shader không load được, widget im lặng trả về child không hiệu ứng). Nếu ai đó import 2 file cùng lúc sẽ lỗi ambiguous import ngay. Đề xuất: giữ lại `liquid_glass_setting.dart`, xoá 2 file kia (cần Product Owner duyệt vì là xoá file). |
| **R-07** | `CustomizeScreen`: `_controllers` và danh sách item có thể lệch chỉ số | `customize_spin_screen.dart:127-138`, `:91-105`, `:112-125` | `_removeEmptyItemsBeforeExit()` lặp theo `_controllers.length` nhưng truy cập `_itemsNotifier.value[i]` → nếu 2 danh sách lệch độ dài sẽ ném `RangeError`. Ngoài ra `_updateItem` được gọi ở **mỗi ký tự gõ** (`onChanged`, `:311-319`), kéo theo `widget.onUpdate` → `setState` của màn hình cha → rebuild `FortuneWheel` liên tục. |
| **R-08** | Sửa danh sách khi vòng quay đang chạy có thể ném `RangeError` | `film_spin_screen.dart:189` (và bản sao ở food/activity) | `_currentIndex` được chốt lúc bắt đầu quay; `onAnimationEnd` truy cập `_statistics[_currentIndex]`. Nếu người dùng vào Customize xoá bớt mục trong lúc animation chạy, `_statistics` bị `clear()`+`addAll()` (`:362-367`) → chỉ số cũ vượt biên. |
| **R-09** | iOS thiếu `SKAdNetworkIdentifier` và `NSUserTrackingUsageDescription` | `ios/Runner/Info.plist` | Grep trả 0 kết quả `SKAdNetworkIdentifier`. Ảnh hưởng doanh thu/attribution quảng cáo trên iOS 14+. |
| **R-10** | Không có test nào; storage phụ thuộc biến global khiến khó test | không có `test/`; `user_storage.dart:4`, `system_config_storage.dart:4` import `main.dart` | Mọi lớp storage đọc `sharedPrefs` global khởi tạo trong `main()`. Không thể viết unit test nếu không refactor hoặc dùng `SharedPreferences.setMockInitialValues` + khởi tạo thủ công biến global. |
| **R-11** | `google-services.json` nằm trong Git | `android/app/google-services.json` (tracked) | Chứa Firebase API key + project id. Google coi đây là thông tin định danh client (không phải secret tuyệt đối), nhưng nếu repo từng public thì cần rà soát Firestore Security Rules — app **không có auth**, đọc `ad_config/1` ẩn danh. Nếu rule là `allow read, write: if true` thì bất kỳ ai cũng ghi được → **thay được Ad Unit ID của app** (chiếm doanh thu quảng cáo). **Cần kiểm tra Firestore Rules trên console — không thể xác minh từ repo.** |
| **R-12** | API deprecated/removed so với Flutter 3.38 đang cài | nhiều file | `WillPopScope` (`customize_spin_screen.dart:159`), `Color.withOpacity` (~20 chỗ), `Color.red/.green/.blue/.alpha` (`color_util.dart:27-30`), `Key? key`+`super(key: key)` (`header_widget.dart:14`, `custom_container_widget.dart:10`, `dialog_watch_ad_widget.dart:9`). **Chưa xác minh** cái nào chỉ cảnh báo và cái nào đã bị gỡ khỏi SDK 3.38 → Task #2 (`flutter analyze`) phải xác nhận. |

### MINOR

| ID | Rủi ro | Vị trí |
|---|---|---|
| **R-13** | Thiếu key i18n: `Add_new`, `Stats`, `Customize`, `Home`, `yes`, `no` không có trong cả `en.json` lẫn `vi.json` → hiển thị nguyên key. Lưu ý `vi.json:11` có `add_new` (thường) trong khi code dùng `'Add_new'` (`customize_spin_screen.dart:478`) — sai hoa/thường | `lib/l10n/*.json` |
| **R-14** | `.tr()` được gọi ở **field initializer của State** (trước khi có context/locale ổn định) → đổi ngôn ngữ không làm danh sách vòng quay dịch lại cho đến khi tạo lại màn hình | `film_spin_screen.dart:35-46`, `food_spin_screen.dart:35-46`, `activity_spin_screen.dart:36-47` |
| **R-15** | `_themeCode` đọc 1 lần lúc khởi tạo State; đổi theme ở Home không áp dụng cho màn hình đang mở | `film/food/activity/yesno_*.dart:33-34` |
| **R-16** | Dùng `print()` trong code production | `system_config_repository.dart:55`, `button_ads_widget.dart:105` |
| **R-17** | `SystemConfigRepository.processSystemConfig()` nuốt mọi exception; nếu Firestore lỗi/offline, `AD_ID_*` vẫn rỗng → `RewardedAd.load` với adUnitId `''` sẽ thất bại vô hạn theo backoff | `system_config_repository.dart:54-56`; `button_ads_widget.dart:39-47` |
| **R-18** | Retry ad không có trần: `retryCount` tăng vô hạn, `Duration(seconds: adWaitingTime * retryCount)`. Nếu `adWaitingTime` = 0 từ Firestore → retry liên tục 0 giây (bão request) | `button_ads_widget.dart:56-71` |
| **R-19** | `ButtonAdsWidget` khi `isReward=true`: `showDialog` không await, luồng chạy tiếp và gọi luôn `widget.onCaculate()` (`:167`). Hiện vô hại vì `PointScreen` truyền callback rỗng (`point_screen.dart:185`), nhưng sẽ thành lỗi thật nếu tái sử dụng widget ở nơi khác | `button_ads_widget.dart:142-169` |
| **R-20** | `AdsManager.instance` dùng `_instance!` — sẽ ném nếu `init()` chưa xong. `main.dart` await đúng thứ tự nên hiện an toàn, nhưng không có bảo vệ | `button_ads_widget.dart:17` |
| **R-21** | Widget bên ngoài truy cập field private `_rewardedAd` của `AdsManager` (hợp lệ vì cùng file, nhưng phá đóng gói và cản việc tách file) | `button_ads_widget.dart:137`, `:214` |
| **R-22** | Đặt tên lệch chuẩn: `lib/food/` nằm ngoài `lib/features/`; feature "food" thực chất là "music"; `_activityChoices` dùng cho danh sách phim | `lib/food/screen/food_spin_screen.dart`, `film_spin_screen.dart:35` |
| **R-23** | `_privateConsrtructor` (sai chính tả "Constructor") lặp ở 4 lớp | `system_config_repository.dart:8`, `user_point_repository.dart:5`, `system_config_storage.dart:7`, `user_storage.dart:7` |
| **R-24** | Trùng lặp code lớn: `film`/`food`/`activity` gần như giống hệt nhau (~400 dòng x3), chỉ khác danh sách lựa chọn | 3 file spin screen |
| **R-25** | `SystemConfigStorage.getSystemConfigFromStorage()` được gọi lại trong mỗi `build()` (đọc 8 key SharedPreferences mỗi lần vẽ) | `button_ads_widget.dart:173`, `dialog_watch_ad_widget.dart:70`, `:108`, `point_screen.dart:205`, `customize_spin_screen.dart:465` |
| **R-26** | `home_screen.dart` delay cứng 2 giây trước khi gỡ splash, không liên quan tới trạng thái tải thật | `home_screen.dart:32-35` |
| **R-27** | `flutter_localization` và `cupertino_icons` là dependency không dùng | `pubspec.yaml:36-37` |
| **R-28** | File generated của linux/macos/windows và `pubspec.lock` đang có thay đổi chưa commit (do chạy `flutter pub get` với toolchain mới) | `git status` |
| **R-29** | `ColorUtil.fromHex` khi chuỗi sai định dạng lặng lẽ trả màu xanh mặc định, không log — cấu hình `primaryColor` sai trên Firestore sẽ khó phát hiện | `color_util.dart:16-18` |

---

## Ghi chú bàn giao cho các task tiếp theo

- **Task #2 (baseline build)**: nhiều khả năng vướng R-01 (minSdk) và R-12 (API deprecated). Bản release Android sẽ vướng R-03. iOS vướng R-02.
- **Task #3 (security review)**: tập trung R-11 (Firestore Rules — phải kiểm tra ngoài repo), R-04 (UMP), và xác nhận lại trạng thái Git của `google-services.json`.
- **Chưa xác minh được từ repo**: Firestore Security Rules; Ad Unit ID thật/test (nằm trong dữ liệu Firestore, không nằm trong source).
