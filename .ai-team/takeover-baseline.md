<!-- ai-team-framework: takeover baseline — nguồn tham chiếu sống, cập nhật khi kiến trúc/tính năng đổi thật sự -->
# Takeover Baseline — spin_app2 (lucky_round)

- Ngày lập: 2026-07-28
- Nguồn: Gate 1 Full Codebase Audit (read-only) — architect-risk-analyst, qa-test-engineer, reviewer-security
- Chi tiết đầy đủ: `.ai-team/reports/gate1-architecture-audit.md`, `.ai-team/reports/gate1-baseline-validation.md`, `.ai-team/reports/gate1-security-review.md`
- Backlog liên quan: `.ai-team/backlog-bugs.md`, `.ai-team/backlog-features.md`

## 1. Tổng quan dự án

Flutter app tên nội bộ **`lucky_round`** (`pubspec.yaml:1`), tên hiển thị Android "LuckyRound", iOS "Spin Wheel" (lệch nhau). Package `com.alotoday.luckyround`. Ứng dụng vòng quay may mắn nhiều chủ đề (phim, nhạc, hoạt động, tuỳ chỉnh) kèm hệ thống điểm thưởng đổi bằng xem quảng cáo AdMob rewarded, cấu hình từ xa qua Cloud Firestore.

Chỉ 1 project Flutter trong repo, không có backend/server nào trong repo này. `docs/openapi.yaml` + `docs/ADMOB_REMOTE_CONFIG_API_FLUTTER.md` là spec cho một backend "AdMob Remote Config API" (`api.huongnguyenads.com`) nằm **bên ngoài repo và CHƯA được tích hợp** — app hiện tại lấy remote config qua Firestore trực tiếp, không qua REST API đó.

## 2. Công nghệ

- Dart SDK constraint `^3.7.2`; toolchain đã kiểm chứng chạy được: Flutter 3.38.9 / Dart 3.10.8.
- Không dùng state management framework (không Provider/Bloc/Riverpod/GetX) — state thủ công bằng `ValueNotifier`/`setState` + singleton thủ công cho các repository/storage/AdsManager.
- Dependencies chính: `google_mobile_ads ^6.0.0` (chỉ Rewarded Ad), `firebase_core ^3.14.0`, `cloud_firestore ^5.6.9`, `easy_localization ^3.0.7+1`, `shared_preferences ^2.5.3`, `flutter_fortune_wheel ^1.3.2`, `rxdart ^0.28.0`.
- Dependency thừa không dùng: `flutter_localization`, `cupertino_icons` (xem backlog).
- Không có `http`/`dio` — xác nhận không có lời gọi HTTP thật nào trong `lib/`.

## 3. Kiến trúc

```
lib/
├── main.dart                 entrypoint, biến global `sharedPrefs`, khởi tạo Firebase/EasyLocalization/AdsManager
├── dtos/                      3 model thuần (system_config, user_profile, spin_wheel_item)
├── services/shared_preferences/  system_config_storage.dart, user_storage.dart
├── features/
│   ├── activity/screen/       ActivitySpinWheelScreen
│   ├── customize/screen/      CustomizeScreen (sửa tên/màu/số mục)
│   ├── film/screen/           FilmSpinWheelScreen
│   ├── home/screen/           HomeScreen (entry UI)
│   ├── stats/screen/          SpinStatisticsScreen
│   ├── system_config/repositories/  chỉ có repository, KHÔNG có màn hình
│   ├── user_point/            PointScreen + UserPointRepository
│   └── yesno/screen/          YesNoSpinWheelScreen — KHÔNG có route nào trỏ tới (dead)
├── food/screen/                FoodSpinWheelScreen — LỆCH chuẩn thư mục (ngoài features/), và nội dung thực tế là chủ đề NHẠC chứ không phải đồ ăn
├── utils/color_util.dart
└── widgets/ (+ widgets/liquid_glass/ — 3 file trùng lặp, 2 file dead code)
```

Không dùng named route — điều hướng bằng `Navigator.push(MaterialPageRoute(...))` trực tiếp, `home: HomeScreen()` cố định.

"Repository" ở đây không phải repository pattern đầy đủ: không interface/abstraction/DI, gọi thẳng `FirebaseFirestore.instance` / `SharedPreferences`. Toàn bộ lớp storage import ngược `main.dart` để lấy biến global `sharedPrefs` → coupling ngược, khó unit test.

## 4. Màn hình (8 màn hình thực tế)

| Màn hình | Trạng thái |
|---|---|
| HomeScreen | Hoàn chỉnh (còn ~88 dòng UI cũ bị comment) |
| FilmSpinWheelScreen | Hoàn chỉnh |
| FoodSpinWheelScreen (nội dung = Nhạc) | Hoàn chỉnh về chức năng, sai tên/nhãn |
| ActivitySpinWheelScreen | Hoàn chỉnh |
| SpinStatisticsScreen | Hoàn chỉnh (thống kê không được lưu lại — mất khi thoát màn hình) |
| CustomizeScreen | Hoàn chỉnh, có rủi ro RangeError khi sửa nhanh |
| PointScreen (bottom sheet) | Hoàn chỉnh |
| YesNoSpinWheelScreen | Code đầy đủ nhưng **không thể truy cập được** (không có route) |

## 5. Database & lưu trữ

- **Cloud Firestore**: đúng 1 truy vấn duy nhất trong toàn app — `ad_config/1` (đọc, không ghi), không xác thực (không có `firebase_auth`). Field: `adIdAndroid`, `adIdIos`, `adInterval`, `adWaitingTime`, `initPoint`, `primaryColor`, `defaultLanguage`, `theme`.
- **SharedPreferences**: cache toàn bộ config trên + dữ liệu người dùng cục bộ (điểm, ngôn ngữ, theme, `LAST_AD_TIME` ghi mà không đọc).
- Không có Firestore Security Rules trong repo (`firestore.rules` không tồn tại) — xem backlog CRITICAL.

## 6. Dịch vụ bên ngoài

- **Firebase**: `google-services.json` (Android) tồn tại và **đang được git track**. iOS **không có** `GoogleService-Info.plist`.
- **Google Mobile Ads**: chỉ tích hợp Rewarded Ad. AdMob App ID Android trong `AndroidManifest.xml` là **ID thật** (không phải ID test). Không có UMP/consent. iOS thiếu `GADApplicationIdentifier`/`SKAdNetworkIdentifier`.
- Ad Unit ID cụ thể (banner/rewarded id) không hard-code trong source — lấy runtime từ Firestore.

## 7. Baseline kiểm thử (đã chạy thật, xem chi tiết `gate1-baseline-validation.md`)

| Lệnh | Kết quả |
|---|---|
| `flutter --version` | Flutter 3.38.9 / Dart 3.10.8 — tương thích `^3.7.2` |
| `dart format . --output=none --set-exit-if-changed` | PASS, 0 file cần format (sau `pub get`) |
| `flutter pub get` | PASS |
| `flutter analyze` | 47 issue: 0 error, 6 warning (unused_import), 41 info (25 deprecated_member_use) |
| `flutter test` | **Không có test nào trong dự án** (không có thư mục `test/`) |
| `flutter build apk --debug` | PASS, ~81s, apk ~160MB |

**Side effect cần Product Owner quyết định** (do chạy lệnh baseline, KHÔNG phải sửa tay, hiện đang unstaged trong git, chưa commit):
- `android/app/build.gradle.kts`: `minSdk = 23` → `minSdk = flutter.minSdkVersion` (hiệu lực = 24, loại bỏ Android 6.0/API 23) — tooling Flutter tự sửa khi chạy `flutter build apk --debug`.
- `pubspec.lock`, `linux/`/`windows/flutter/generated_plugin_registrant.*`, `macos/Flutter/GeneratedPluginRegistrant.swift` — tự sinh lại bởi `flutter pub get`, kèm đổi line-ending LF→CRLF.

## 8. Tính năng hoàn chỉnh vs làm dở (chi tiết: `backlog-features.md`)

Hoàn chỉnh: home, film, food(nhạc), activity, stats(*), customize(*), user_point. (*) có rủi ro đã ghi trong backlog lỗi.
Làm dở/chưa kết nối: system_config (không có UI), yesno (dead — không route), cơ chế kiếm điểm khi hết điểm (bị comment dở), lưu tuỳ chỉnh vòng quay (không persist), lưu thống kê spin (không persist), áp dụng theme từ config (chưa áp dụng động), iOS (chưa cấu hình được).

## 9. Rủi ro tổng quan

1 Critical hợp nhất (Firestore rules/auth) + các Critical khác về release/iOS/UMP — xem `backlog-bugs.md` để có danh sách đầy đủ theo mức độ và vị trí file:dòng.
