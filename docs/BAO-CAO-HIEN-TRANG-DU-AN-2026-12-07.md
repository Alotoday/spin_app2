# Báo cáo hiện trạng dự án LuckyRound (spin_app2)

- **Ngày kiểm tra:** 2026-12-07
- **Branch / HEAD:** `production` @ `f43bf70`, **đi trước `origin/production` 3 commit (chưa push)**
- **Toolchain dùng để kiểm tra:** Flutter 3.38.9 / Dart 3.10.8 (`D:\Dev\sdk\flutter\versions\3.38.9`)
- **Phạm vi:** đọc source `lib/`, `test/`, cấu hình Android/iOS, tài liệu `.ai-team/`, và chạy thật `flutter analyze` + `flutter test`. **Không** build lại APK/AAB, **không** chạy app trên thiết bị, **không** gọi lại API server trong lần kiểm tra này.

---

## 1. Tóm tắt nhanh

| Hạng mục | Trạng thái |
|---|---|
| Source code Android | Ổn định — 0 lỗi biên dịch, 52/52 test pass |
| Artifact release Android | Có sẵn (build ngày 2026-07-29), chưa upload Google Play |
| Quảng cáo Rewarded ở bản release | **Bị chặn bởi cấu hình phía server/AdMob** — server trả `ads.units: []` (theo báo cáo Gate 4, chưa kiểm lại hôm nay) |
| iOS | **Chưa chạy được** — chưa cấu hình AdMob iOS, đang bị hoãn có chủ đích |
| Git | 3 commit local chưa push; nhiều file framework/tài liệu chưa commit |
| Tài liệu `CLAUDE.md` | **Lỗi thời** — vẫn mô tả Firebase/Firestore dù Firebase đã bị gỡ |

**Kết luận:** Phần Android về mặt code đã sẵn sàng phát hành có điều kiện. Việc còn chặn chủ yếu nằm ngoài code: cấu hình Rewarded Ad Unit trên Admin/AdMob, push code và upload lên Play Console.

---

## 2. Tổng quan sản phẩm

App vòng quay may mắn nhiều chủ đề, kèm hệ thống điểm. Mỗi lần quay tốn điểm; người dùng có thể xem quảng cáo AdMob Rewarded để được cộng điểm.

- Package Android: `com.alotoday.luckyround`, phiên bản `1.0.1+2` (versionCode 2)
- Tên hiển thị: Android "LuckyRound" / iOS "Spin Wheel" (lệch tên, mới chỉ ghi nhận)
- Ngôn ngữ: Tiếng Việt (mặc định dự phòng), Tiếng Anh

### Màn hình truy cập được từ Home

| Nút trên Home | Màn hình | Ghi chú |
|---|---|---|
| Phim / Series | `FilmSpinWheelScreen` | |
| Âm nhạc | `FoodSpinWheelScreen` (`lib/food/`) | Tên class/thư mục là "food" nhưng nội dung là "music" |
| Game / Party | `ActivitySpinWheelScreen` | |
| (từ màn quay) | Thống kê `SpinStatisticsScreen`, Tuỳ chỉnh `CustomizeScreen` | |
| (điểm) | `PointScreen` — xem quảng cáo để cộng điểm | |

`YesNoSpinWheelScreen` (395 dòng) vẫn **không có route nào trỏ tới** — code chết.

---

## 3. Kiến trúc hiện tại

Đã thay đổi lớn so với mô tả trong `CLAUDE.md` (sau 3 commit Gate 3/3.1/4, tháng 7/2026):

- **Firebase đã gỡ hoàn toàn** (không còn `firebase_core`/`cloud_firestore`, không còn `google-services.json`).
- **Remote config qua REST API riêng:** `POST https://api.huongnguyenads.com/api/v1/config` (`lib/config/app_config.dart`), dùng `dio`. Có cache last-known-good trong SharedPreferences, validate dữ liệu, fallback về giá trị mặc định cục bộ (`lib/config/app_defaults.dart`: điểm khởi tạo = 3, màu chủ đạo, ngôn ngữ). Endpoint `events/batch` đã khai báo nhưng **chưa được dùng**.
- **App khởi động không chờ mạng:** `runApp()` chạy trước, việc nạp config và chuẩn bị quảng cáo chạy nền (`lib/main.dart:48`).
- **Quảng cáo:** `google_mobile_ads` 9.0.0 dùng **Next-Gen SDK** (bắt buộc build với `--dart-define USE_NEXT_GEN_SDK=true`, xem `docs/BUILD.md`).
  - `RewardedAdSession` — mô hình **một lần load, một lần show cho mỗi phiên** (phiên = process). Không retry, không reload.
  - `AdUnitResolver` — debug dùng Google Sample ID; release chặn Sample ID và chỉ chấp nhận publisher `8286460050735630`.
  - `ConsentGateway` — đã tích hợp UMP (consent EEA/UK).
- **App Update gate:** trạng thái `off / none / optional / force` theo `app_update.decision` từ server.
- State management: vẫn là `ValueNotifier`/`setState` + singleton thủ công; điều hướng bằng `Navigator.push` trực tiếp.

Quy mô: khoảng 7.300 dòng Dart trong `lib/`, 1.150 dòng test.

---

## 4. Kết quả kiểm tra chạy thật hôm nay

### `flutter analyze` — 42 issue, **0 error**

| Loại | Số lượng | Chi tiết |
|---|---|---|
| error | 0 | |
| warning | 6 | Toàn bộ là `unused_import` của `liquid_glass_setting.dart` (6 file) |
| info | 36 | 24 `deprecated_member_use` (chủ yếu `Color.withOpacity`), 4 `prefer_final_fields`, 3 `library_private_types_in_public_api`, 2 `use_super_parameters`, 2 `depend_on_referenced_packages`, 1 `curly_braces_in_flow_control_structures` |

Khớp với con số 42 trong báo cáo Gate 4 — không có lỗi mới phát sinh.

### `flutter test` — **52/52 PASS**

Bao phủ: parse/cache/validate remote config, gọi API (có test socket thật cho timeout/DNS/từ chối kết nối), `AdUnitResolver`, state machine Rewarded (thành công, load lỗi, đóng trước khi nhận thưởng, bị chặn bởi consent), App Update gate (10 widget test).

**Chưa có test** cho các màn hình vòng quay, Customize, Stats, Point và logic điểm.

### Lưu ý môi trường

`flutter` chưa có trong PATH của máy này. `flutter pub get` báo cần bật **Developer Mode** của Windows (symlink cho plugin), nhưng analyze/test vẫn chạy được. Muốn build lại trên máy này cần bật Developer Mode.

---

## 5. Trạng thái phát hành

| Mục | Giá trị |
|---|---|
| APK release | `build/app/outputs/flutter-apk/app-release.apk` — 64.814.705 byte, build 2026-07-29 |
| AAB release | `build/app/outputs/bundle/release/app-release.aab` — 58.452.565 byte, build 2026-07-29 |
| minSdk / targetSdk / compileSdk | 24 / 36 / 36 |
| AdMob App ID (Android) | `ca-app-pub-8286460050735630~1889653319` |
| Script build chuẩn | `tool/build_android_release.ps1` |
| Đã upload Play Console? | **Chưa** |
| Đã push code? | **Chưa** — `origin/production` vẫn ở `59c7235` |

Artifact đã được ký, kiểm 16KB page-size và chứng minh không còn Firebase trong báo cáo Gate 4 (`.ai-team/reports/gate-4-FINAL-20260729-0300.md`). Artifact đã hơn 4 tháng tuổi; nên build lại bằng script chuẩn trước khi upload.

---

## 6. Vấn đề còn mở

### 6.1 Chặn phát hành / cần Product Owner xử lý

1. **Rewarded Ad Unit cho bản release chưa được cấu hình** trên Admin/AdMob (`luckyround` / `android`, publisher `8286460050735630`). Hệ quả: bản release hiện nút "Quảng cáo không khả dụng", người dùng không kiếm thêm điểm được. *Hôm nay chưa gọi lại API để kiểm tra; cần xác nhận lại.*
2. **3 commit local chưa push** (`5cebb0d`, `5727ae6`, `f43bf70`).
3. **File chưa commit:** `.ai-team/`, `.claude/`, `CLAUDE.md`, `docs/openapi.yaml`, `docs/ADMOB_REMOTE_CONFIG_API_FLUTTER.md`, `docs/AI-HANDOFF.md`, `.mcp.json`, `.serena/`, `graphify-out/`, `START-CLAUDE.*`, `.graphifyignore`. Cần quyết định file nào commit, file nào đưa vào `.gitignore` (ví dụ `graphify-out/`, `.serena/` là cache công cụ).

### 6.2 Rủi ro kỹ thuật / sản phẩm

| Mức | Vấn đề | Vị trí |
|---|---|---|
| Cao | **iOS chưa chạy được:** `ios/Runner/Info.plist` thiếu `GADApplicationIdentifier`, `SKAdNetworkItems`, `NSUserTrackingUsageDescription` → GMA SDK sẽ crash khi khởi tạo. iOS đang hoãn có chủ đích (quyết định Gate 2). | `ios/Runner/Info.plist` |
| Cao (sản phẩm) | **Chỉ 1 quảng cáo thưởng mỗi phiên:** sau khi xem 1 lần (+1 điểm), nút chuyển sang trạng thái cuối cho tới khi app bị tắt hẳn. Người dùng hết điểm giữa phiên sẽ bị kẹt. Đây là thiết kế đã duyệt ở Gate 2 (tuân thủ chính sách, không retry), nhưng ảnh hưởng doanh thu và trải nghiệm — nên cân nhắc lại. | `lib/services/ads/rewarded_ad_session.dart` |
| Trung bình | `CLAUDE.md` lỗi thời: vẫn mô tả Firestore, "không có test", rủi ro Critical đã xử lý. AI hoặc người mới đọc sẽ hiểu sai dự án. | `CLAUDE.md` |
| Trung bình | Build Gradle đọc `android/key.properties` vô điều kiện → máy/CI không có file này sẽ fail **cả debug build**. | `android/app/build.gradle.kts:11-14` |
| Trung bình | Điểm thưởng lưu hoàn toàn ở client (SharedPreferences), sửa được trên máy root. Chấp nhận được vì điểm không quy ra tiền. | `lib/services/shared_preferences/user_storage.dart` |
| Thấp | `proguard-rules.pro` được tham chiếu nhưng không tồn tại. Đã xác minh không làm hỏng build release; chỉ cần thêm keep rule nếu gặp lỗi R8 thật. | `android/app/build.gradle.kts:58-61` |

### 6.3 Tính năng làm dở / chưa kết nối

- `YesNoSpinWheelScreen` không truy cập được.
- Danh sách tuỳ chỉnh vòng quay và thống kê **không được lưu** — mất khi thoát màn hình hoặc khởi động lại app.
- Theme (sáng/tối/auto) chưa áp dụng động cho màn hình đang mở.
- `system_config` không có màn hình UI.
- API `events/batch` đã khai báo endpoint nhưng chưa dùng.

### 6.4 Nợ kỹ thuật

- **Thiếu key dịch:** `Add_new`, `Customize`, `Home`, `Stats` không có trong `en.json`/`vi.json` → hiển thị nguyên key trên UI.
- **Trùng lặp code lớn:** 4 màn quay (film/food/activity/yesno) gần như giống hệt nhau, khoảng 395 dòng mỗi file.
- `lib/widgets/liquid_glass/`: 3 file (621 dòng mỗi file) khai báo trùng tên class; 2 file là code chết.
- 6 import thừa, 24 API deprecated (`Color.withOpacity`...).
- `flutter_native_splash` dùng trong `lib/` nhưng chỉ khai báo ở `dev_dependencies`.
- Dependency không dùng: `flutter_localization`, `cupertino_icons`.
- Đặt tên lệch: thư mục `lib/food/` nằm ngoài `lib/features/` và thực chất là màn "music".
- Rủi ro `RangeError` ở Customize và khi sửa danh sách lúc vòng quay đang chạy (BUG-M6, M7 trong `.ai-team/backlog-bugs.md`) — **chưa xác minh lại hôm nay**.

> Lưu ý: `.ai-team/backlog-bugs.md` được viết ở Gate 1 (trước khi gỡ Firebase). Các mục BUG-C1, C4, M2–M5, N4–N8, N17, N19 đã được giải quyết hoặc không còn áp dụng sau khi viết lại tầng quảng cáo/config. Backlog nên được cập nhật lại.

---

## 7. Đề xuất bước tiếp theo (theo thứ tự ưu tiên)

1. **Product Owner:** tạo Rewarded Ad Unit trên AdMob và gắn vào Admin cho `luckyround/android`, sau đó gọi lại `POST /api/v1/config` với `environment=release` để xác nhận `ads.units` không còn rỗng.
2. **Product Owner:** review và push 3 commit local; quyết định commit hoặc gitignore các file framework/tài liệu.
3. Cập nhật `CLAUDE.md` và `.ai-team/backlog-bugs.md` cho khớp kiến trúc hiện tại.
4. Build lại release bằng `tool/build_android_release.ps1` (cần bật Developer Mode trên Windows và thêm Flutter vào PATH), rồi upload lên Play Console (Internal testing trước).
5. Cân nhắc lại chính sách "1 quảng cáo/phiên" — ví dụ cho phép load lại sau khi đã dùng hoặc show thất bại, có giới hạn tần suất.
6. Sửa nhanh nợ kỹ thuật rẻ: thêm 4 key dịch còn thiếu, xoá 6 import thừa, chuyển `flutter_native_splash` sang `dependencies`.
7. Lưu danh sách tuỳ chỉnh và thống kê vào SharedPreferences.
8. Khi muốn phát hành iOS: cấu hình AdMob iOS (`GADApplicationIdentifier`, SKAdNetwork, ATT) và chạy thử trên thiết bị thật.
9. Dài hạn: gộp 4 màn quay thành 1 widget dùng chung, dọn `liquid_glass/`, thêm widget test cho luồng điểm.

---

## 8. Tài liệu tham khảo trong repo

- Build/run: `docs/BUILD.md`
- Báo cáo phát hành cuối: `.ai-team/reports/gate-4-FINAL-20260729-0300.md`
- Backlog lỗi và tính năng (bản Gate 1): `.ai-team/backlog-bugs.md`, `.ai-team/backlog-features.md`
- Đặc tả API remote config: `docs/openapi.yaml`, `docs/ADMOB_REMOTE_CONFIG_API_FLUTTER.md`
