# Gate 1 — Baseline Validation (spin_app2 / lucky_round)

- Task: #2 `[gate:1] Baseline test/analyze/debug build cho spin_app2 (Flutter)`
- Owner: qa-test-engineer
- Ngày chạy: 2026-07-28
- Branch: `production`
- Phạm vi: READ-ONLY. Không sửa source, không nâng dependency, không commit/push, không build release.
- Token profile: `balanced` (mặc định — `.ai-team/token-profile.json` chưa tồn tại tại thời điểm chạy)

## 1. Tổng quan kết quả

| # | Lệnh | Exit code | Kết quả |
|---|------|-----------|---------|
| 1 | `flutter --version` | 0 | PASS |
| 2 | `dart format . --output=none --set-exit-if-changed` | 0 (sau `pub get`) | PASS — 24 file, 0 file cần format |
| 3 | `flutter pub get` | 0 | PASS — nhưng có side effect ghi file (mục 4) |
| 4 | `flutter analyze` | 1 | FAIL (theo exit code) — 47 issue: 0 error, 6 warning, 41 info |
| 5 | `flutter test` | 1 | KHÔNG CÓ TEST NÀO trong dự án (không có thư mục `test/`) |
| 6 | `flutter build apk --debug` | 0 | PASS — 76.3s Gradle, tổng ~81s; nhưng tooling tự sửa `build.gradle.kts` (mục 4) |

## 2. Môi trường SDK

```
Flutter 3.38.9 • channel stable
Framework • revision 67323de285 • 2026-01-28
Engine   • hash 5eb06b7ad5bb8cbc22c5230264c7a00ceac7674b (revision 587c18f873)
Tools    • Dart 3.10.8 • DevTools 2.51.1
```

Đối chiếu `pubspec.yaml`: `environment.sdk: ^3.7.2` → Dart 3.10.8 nằm trong khoảng `>=3.7.2 <4.0.0`. **Tương thích, không cần đổi constraint.**

`flutter pub get` báo: `Changed 6 dependencies!` và `44 packages have newer versions incompatible with dependency constraints`. Đây chỉ là thông tin, KHÔNG thực hiện `pub upgrade`.

## 3. Chi tiết từng lệnh

### 3.1 `dart format . --output=none --set-exit-if-changed`

Lệnh được chạy ở chế độ chỉ kiểm tra (`--output=none`), **không ghi đè file thật**. Đã xác minh bằng `git diff --stat` ngay sau đó: không có file `lib/**` nào bị thay đổi.

**Phát hiện quan trọng — kết quả khác nhau trước và sau `flutter pub get`:**

- Lần chạy 1 (TRƯỚC `flutter pub get`, khi `.dart_tool/package_config.json` chưa tồn tại): báo `Formatted 24 files (17 changed)`, exit code 1, kèm nhiều cảnh báo lặp lại:
  ```
  Warning: Package resolution error when reading "analysis_options.yaml" file:
  Failed to resolve package URI "package:flutter_lints/flutter.yaml" in include.
  ```
- Lần chạy 2 (SAU `flutter pub get`): `Formatted 24 files (0 changed)`, exit code 0, không còn cảnh báo.

Kết luận: **code base thực tế đã đúng format**. Con số "17 file changed" là artifact do dart format không đọc được language version khi package chưa resolve, dẫn tới áp dụng style mặc định khác. Bài học vận hành: **luôn chạy `flutter pub get` trước `dart format`**, nếu không sẽ báo sai lệch.

### 3.2 `flutter analyze` — 47 issue, exit code 1

Không có issue mức `error`. Phân loại:

| Mức | Số lượng |
|---|---|
| error | 0 |
| warning | 6 |
| info | 41 |

Theo rule:

| Rule | Số lượng | Mức |
|---|---|---|
| `deprecated_member_use` | 25 | info |
| `unused_import` | 6 | warning |
| `prefer_final_fields` | 5 | info |
| `use_super_parameters` | 3 | info |
| `library_private_types_in_public_api` | 3 | info |
| `avoid_print` | 2 | info |
| `depend_on_referenced_packages` | 2 | info |
| `curly_braces_in_flow_control_structures` | 1 | info |

Theo file:

| File | Số issue |
|---|---|
| `lib/features/customize/screen/customize_spin_screen.dart` | 6 |
| `lib/features/home/screen/home_screen.dart` | 4 |
| `lib/features/yesno/screen/yes_no_spin_screen.dart` | 4 |
| `lib/utils/color_util.dart` | 4 |
| `lib/features/activity/screen/activity_spin_screen.dart` | 3 |
| `lib/features/film/screen/film_spin_screen.dart` | 3 |
| `lib/food/screen/food_spin_screen.dart` | 3 |
| `lib/widgets/button_ads_widget.dart` | 3 |
| `lib/widgets/custom_container_widget.dart` | 3 |
| `lib/features/stats/screen/stats_screen.dart` | 2 |
| `lib/features/user_point/screens/point_screen.dart` | 2 |
| `lib/widgets/dialog_watch_ad_widget.dart` | 2 |
| `lib/widgets/header_widget.dart` | 2 |
| `lib/widgets/liquid_glass/liquid_glass_container.dart` | 1 |
| `lib/widgets/liquid_glass/liquid_glass_group.dart` | 1 |
| `lib/widgets/liquid_glass/liquid_glass_setting.dart` | 1 |
| `lib/features/system_config/repositories/system_config_repository.dart` | 1 |
| `lib/main.dart` | 1 |

**6 warning (`unused_import`)** — tất cả đều import thừa `package:lucky_round/widgets/liquid_glass/liquid_glass_setting.dart`:

- `lib/features/activity/screen/activity_spin_screen.dart:14:8`
- `lib/features/customize/screen/customize_spin_screen.dart:12:8`
- `lib/features/film/screen/film_spin_screen.dart:14:8`
- `lib/features/stats/screen/stats_screen.dart:7:8`
- `lib/food/screen/food_spin_screen.dart:14:8`
- `lib/widgets/header_widget.dart:5:8`

**Nhóm `deprecated_member_use` đáng chú ý (25 issue):**

- `Color.withOpacity` → `.withValues()`: chiếm đa số, rải khắp các screen/widget.
- `Color.alpha/red/green/blue` deprecated: `lib/utils/color_util.dart:27,28,29,30`.
- `WillPopScope` deprecated → `PopScope`: `lib/features/customize/screen/customize_spin_screen.dart:159:12`. Ghi chú: cảnh báo nêu rõ **Android predictive back sẽ không hoạt động với `WillPopScope`** — đây là deprecated có ảnh hưởng hành vi thực tế, không thuần cosmetic.

**Nhóm cần Team Lead chú ý (rủi ro, chưa xác nhận là lỗi):**

- `depend_on_referenced_packages` tại `lib/features/home/screen/home_screen.dart:10:8` và `lib/main.dart:12:8` — `flutter_native_splash` được import trong **production code (`lib/`)** nhưng chỉ khai báo ở `dev_dependencies` trong `pubspec.yaml`. Hiện build debug vẫn thành công, nhưng đây là cấu hình dependency không đúng chuẩn và là rủi ro cần thẩm định riêng. Chưa xác minh ảnh hưởng tới build release trong task này (task cấm build release).
- `avoid_print` tại `lib/features/system_config/repositories/system_config_repository.dart:55:7` và `lib/widgets/button_ads_widget.dart:105:7` — `print()` còn trong production code, đường dẫn thứ hai nằm trong luồng quảng cáo. Nội dung log cần được đội security review kiểm tra (thuộc Task #3).

### 3.3 `flutter test`

Output nguyên văn:

```
Test directory "test" not found.
```

Exit code 1. Đã xác minh trực tiếp: **không tồn tại thư mục `test/` ở root dự án**. `flutter_test` có khai báo trong `dev_dependencies` nhưng không có test case nào.

Kết luận chính thức: **dự án hiện KHÔNG có test nào (0 unit test, 0 widget test, 0 integration test)**. Đây không phải lỗi thực thi mà là thiếu hụt về test coverage — cần được ghi nhận là rủi ro nền của dự án.

### 3.4 `flutter build apk --debug`

```
Upgrading build.gradle.kts
Running Gradle task 'assembleDebug'...
warning: [options] source value 8 is obsolete and will be removed in a future release
warning: [options] target value 8 is obsolete and will be removed in a future release
warning: [options] To suppress warnings about obsolete options, use -Xlint:-options.
3 warnings
Running Gradle task 'assembleDebug'...                             76.3s
√ Built build\app\outputs\flutter-apk\app-debug.apk
```

- Exit code: 0 (PASS)
- Thời gian: Gradle task 76.3s, tổng lệnh ~81s
- Artifact: `build/app/outputs/flutter-apk/app-debug.apk`, kích thước 167,695,302 bytes (~160 MB — lớn bất thường với APK debug, nhưng debug APK có bao gồm debug symbol; chưa đánh giá được size release vì task cấm build release)
- 3 warning Java: `source/target value 8 is obsolete` — cảnh báo toolchain Java 8 sẽ bị gỡ ở bản JDK tương lai. Chưa gây lỗi build.

## 4. Side effect ghi file do tooling gây ra — CẦN TEAM LEAD QUYẾT ĐỊNH

Các file dưới đây bị **tooling của Flutter tự động sửa** trong quá trình chạy baseline, KHÔNG phải do QA chỉnh sửa thủ công. Theo yêu cầu task, **không revert, không `git checkout`, không commit** — để Team Lead / Product Owner quyết định.

### 4.1 Mức Major — `android/app/build.gradle.kts` bị đổi minSdk

Lệnh `flutter build apk --debug` in ra `Upgrading build.gradle.kts` và tự sửa:

```diff
-        minSdk = 23
+        minSdk = flutter.minSdkVersion
```

Đã xác minh giá trị `flutter.minSdkVersion` trong SDK đang cài (`packages/flutter_tools/gradle/src/main/kotlin/FlutterExtension.kt:26`):

```kotlin
val minSdkVersion: Int = 24
```

→ **minSdk hiệu lực bị nâng từ 23 lên 24**, tức là loại bỏ hỗ trợ Android 6.0 (API 23) khỏi tập thiết bị. Đây là thay đổi **cấu hình phát hành có ảnh hưởng nghiệp vụ**, thuộc nhóm CLAUDE.md yêu cầu phải có phê duyệt. `applicationId = "com.alotoday.luckyround"` **không bị thay đổi**.

Đề xuất: Team Lead xác nhận với Product Owner xem có chấp nhận nâng minSdk 23 → 24 hay không. Nếu không, cần khôi phục dòng `minSdk = 23` (việc này nằm ngoài quyền ghi của QA).

### 4.2 Mức Minor — file plugin registrant sinh tự động

`flutter pub get` tái sinh các file generated (nội dung thay đổi chủ yếu do đồng bộ danh sách plugin và line-ending LF→CRLF trên Windows):

- `pubspec.lock` (12 dòng thêm / 12 dòng xoá — phản ánh 6 dependency đổi version trong khoảng constraint hiện tại, KHÔNG phải `pub upgrade`)
- `linux/flutter/generated_plugin_registrant.cc`, `.h`, `generated_plugins.cmake`
- `macos/Flutter/GeneratedPluginRegistrant.swift`
- `windows/flutter/generated_plugin_registrant.cc`, `.h`, `generated_plugins.cmake`

Đây là file sinh tự động, không được sửa tay. Team Lead quyết định giữ hay khôi phục.

### 4.3 Không liên quan tới QA

- `.gitignore` (M): đã bị sửa từ trước khi task này bắt đầu (do cài AI Team Framework), không phải side effect của baseline.

## 5. Kết luận baseline

- **Không có lỗi biên dịch**: analyze 0 error, build debug thành công.
- **Chất lượng format: sạch** (với điều kiện chạy `pub get` trước).
- **Nợ kỹ thuật đã xác nhận**: 47 issue analyze, tập trung ở API deprecated của `Color` (25) và import thừa (6).
- **Thiếu hụt lớn nhất: không có bất kỳ test tự động nào.** Mọi thay đổi ở các gate sau sẽ không có lưới an toàn hồi quy nếu chưa bổ sung test.
- **Rủi ro cần thẩm định riêng**: minSdk bị tooling nâng 23 → 24; `flutter_native_splash` là dev_dependency nhưng dùng trong `lib/`; còn `print()` trong luồng quảng cáo và repository.

## 6. Việc KHÔNG được thực hiện trong task này (đúng phạm vi)

- Không sửa bất kỳ file source nào trong `lib/`.
- Không chạy `flutter pub upgrade`, không sửa `pubspec.yaml`.
- Không chạy `flutter build apk --release` hay bất kỳ build release nào.
- Không `git commit` / `push` / `checkout` / `reset`.
- Không sửa lỗi analyze nào phát hiện được.
