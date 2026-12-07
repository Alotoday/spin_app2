<!-- ai-team-framework: bug backlog hop nhat — cap nhat lai 2026-12-07 theo source hien tai (HEAD f43bf70) -->
# Bug & Risk Backlog — spin_app2

- **Cập nhật lần cuối:** 2026-12-07, đối chiếu source `production` @ `f43bf70` + `flutter analyze` (42 issue, 0 error) / `flutter test` (52/52 PASS) chạy thật.
- **Bản gốc:** Gate 1 (2026-07-28), viết khi app còn dùng Firebase/Firestore. Sau Gate 3/3.1/4 (gỡ Firebase, chuyển REST API, viết lại Rewarded, thêm UMP, Android 16), nhiều mục đã đóng — xem mục "Đã đóng" cuối file. Mã BUG giữ nguyên để tra cứu báo cáo cũ.
- Ký hiệu: **[verified 12-07]** = đã đối chiếu lại source/lệnh hôm 2026-12-07; **[chưa xác minh lại]** = còn từ audit cũ, chưa kiểm lại sau refactor.

## Cần Product Owner quyết định / xử lý (ngoài code)

- **D-03 — Rewarded Ad Unit release chưa cấu hình** trên Admin/AdMob cho `luckyround`/`android` (publisher `8286460050735630`). API `environment=release` trả `ads.units: []` (ghi nhận Gate 4, 2026-07-29; chưa gọi lại). Hệ quả: bản release không có quảng cáo thưởng, người dùng không kiếm thêm điểm được.
- **D-04 — 3 commit local chưa push** (`5cebb0d`, `5727ae6`, `f43bf70`); APK/AAB release (2026-07-29) chưa upload Play Console. **[verified 12-07]**
- **D-05 — File chưa commit:** `.ai-team/`, `.claude/`, `CLAUDE.md`, `docs/openapi.yaml`, `docs/ADMOB_REMOTE_CONFIG_API_FLUTTER.md`, `docs/AI-HANDOFF.md`, `docs/BAO-CAO-*.md`, `.mcp.json`, `START-CLAUDE.*`, `.graphifyignore`; cache công cụ `graphify-out/`, `.serena/` nên cân nhắc gitignore. **[verified 12-07]**
- **D-06 — Chính sách 1 quảng cáo thưởng/phiên** (thiết kế Gate 2): sau khi xem 1 lần, nút chuyển trạng thái cuối tới khi tắt hẳn app → người dùng hết điểm giữa phiên bị kẹt. Không phải bug, nhưng ảnh hưởng doanh thu/UX — cần quyết định có nới (vd. reload sau khi consumed, có giới hạn tần suất dùng `cooldown_sec`/`session_cap` từ API) hay giữ. **[verified 12-07]** `lib/services/ads/rewarded_ad_session.dart`

## CRITICAL

- **BUG-C2 — iOS chưa cấu hình AdMob → crash khi khởi động trên iOS.** `ios/Runner/Info.plist` không có `GADApplicationIdentifier`, `SKAdNetworkItems`, `NSUserTrackingUsageDescription`. (Phần Firebase của mục này đã hết do gỡ Firebase.) iOS đang hoãn có chủ đích (Gate 2: "Gate 3 chỉ Android") — Critical chỉ khi đưa iOS vào phạm vi phát hành. **[verified 12-07]**

## MAJOR

- **BUG-M1 (đổi nội dung) — Hết điểm vẫn có thể là ngõ cụt.** Code comment dở cũ đã được viết lại: `PointScreen` có nút xem quảng cáo +1 điểm. Nhưng do D-06 (1 quảng cáo/phiên) và D-03 (release chưa có ad unit), người dùng hết điểm hiện **không có cách nào** kiếm điểm ở bản release. **[verified 12-07]**
- **BUG-M6 — `CustomizeScreen` lệch chỉ số `_controllers`/items → `RangeError`.** Code hiện tại đã đồng bộ `_controllers` khi thêm/xoá (`customize_spin_screen.dart:89-138`), rủi ro có vẻ đã giảm; `_updateItem` vẫn chạy mỗi ký tự gõ. **[chưa xác minh lại bằng runtime]**
- **BUG-M7 — Sửa danh sách mục khi vòng quay đang chạy có thể `RangeError`** ở film/food/activity. **[chưa xác minh lại]**
- **BUG-M8 — 24 `deprecated_member_use`** (chủ yếu `Color.withOpacity`). `WillPopScope` đã thay bằng `PopScope` nên phần predictive back đã xong; còn lại là nợ kỹ thuật. **[verified 12-07]**
- **BUG-M9 (đổi nội dung) — Test còn thiếu cho UI/logic điểm.** Đã có 52 test (remote config, ads, app update). Chưa có test cho màn hình quay, customize, stats, point, `UserPointRepository`. **[verified 12-07]**
- **BUG-M10 — Mật khẩu keystore yếu** (`android/key.properties`, đã gitignore). **[chưa xác minh lại]** — hook bảo mật chặn đọc file credential.
- **BUG-M11 — `flutter_native_splash` dùng trong `lib/` nhưng khai báo ở `dev_dependencies`** (2 info `depend_on_referenced_packages`). **[verified 12-07]**
- **BUG-M12 — `lib/widgets/liquid_glass/`: 3 file (621 dòng/file) khai báo trùng class top-level;** `liquid_glass_group.dart`, `liquid_glass_container.dart` là code chết. Chỉ `YesNoSpinWheelScreen` (cũng không truy cập được) dùng `OCLiquidGlass*`. Xoá file cần Product Owner duyệt. **[verified 12-07]**
- **BUG-M13 (mới) — Gradle đọc `android/key.properties` vô điều kiện** (`android/app/build.gradle.kts:11-14`) → máy/CI thiếu file fail cả debug build. (Trước là BUG-N18, nâng mức vì chặn onboarding/CI.) **[verified 12-07]**

## MINOR

- **BUG-N1 — Thiếu key i18n:** `Add_new`, `Customize`, `Home`, `Stats` không có ở `en.json`/`vi.json` → hiển thị nguyên key. **[verified 12-07]**
- **BUG-N2 — `.tr()` trong field initializer của State** (vd. `film_spin_screen.dart:36-42`) → đổi ngôn ngữ không dịch lại danh sách tới khi tạo lại màn hình. **[verified 12-07]**
- **BUG-N3 — `_themeCode` đọc 1 lần lúc khởi tạo State** (`film_spin_screen.dart:33` và bản sao) → đổi theme không áp dụng cho màn đang mở. **[verified 12-07]**
- **BUG-N9 — Đặt tên lệch:** `lib/food/` nằm ngoài `lib/features/`, nội dung là "music". **[verified 12-07]**
- **BUG-N10 — Lỗi chính tả `_privateConsrtructor`** (6 chỗ). **[verified 12-07]**
- **BUG-N11 — Trùng lặp code:** 4 màn film/food/activity/yesno ~395 dòng/file gần giống hệt. **[verified 12-07]**
- **BUG-N13 — `home_screen.dart:32` delay cứng 2 giây** trước khi gỡ splash. **[verified 12-07]**
- **BUG-N14 — Dependency không dùng:** `flutter_localization`, `cupertino_icons`. **[verified 12-07]**
- **BUG-N15 (đổi nội dung) — `ColorUtil.fromHex` có thể ném `FormatException`** với chuỗi sai ký tự hex, nhưng hiện **không còn nơi nào gọi** (input từ Firestore đã bỏ) → code chết, có thể xoá. **[verified 12-07]**
- **BUG-N16 — Điểm lưu hoàn toàn client-side** (SharedPreferences), sửa được trên máy root. Chấp nhận được khi điểm không quy ra tiền. **[verified 12-07]**
- **BUG-N20 — 6 warning `unused_import`** `liquid_glass_setting.dart` (activity, customize, film, stats, food, header_widget). **[verified 12-07]**
- **BUG-N21 — `proguard-rules.pro` được tham chiếu nhưng không tồn tại.** Release build + smoke test Gate 3.1/4 đã PASS với R8 → chỉ thêm keep rule khi gặp lỗi thật. **[verified 12-07: file vẫn không tồn tại]**
- **BUG-N22 (mới) — `app_update`/`ads` config: `cooldown_sec`, `daily_cap`, `session_cap` được parse nhưng không dùng ở đâu; endpoint `events/batch` khai báo nhưng chưa gọi.** Không sai, nhưng dễ gây hiểu nhầm là đã hỗ trợ. **[verified 12-07]**
- **BUG-N23 (mới) — Tên hiển thị lệch:** Android "LuckyRound" / iOS "Spin Wheel". **[verified 12-07]**

## Đã đóng (sau Gate 3/3.1/4 — xác nhận lại 2026-12-07)

| Mã | Nội dung cũ | Lý do đóng |
|---|---|---|
| D-01 | minSdk 23 → 24 chưa commit | PO duyệt giữ 24 (Gate 1), đã commit; hiện pin cứng `minSdk = 24` |
| D-02 | `pubspec.lock`/plugin registrant đổi do `pub get` | Đã commit trong `5cebb0d` |
| BUG-C1 | Firestore không có Security Rules | Firebase đã gỡ hoàn toàn |
| BUG-C3 | Thiếu `proguard-rules.pro` làm fail release | Hạ thành BUG-N21; release build PASS |
| BUG-C4 | Không có UMP consent | `ConsentGateway` đã tích hợp, đã thấy consent form EEA thật trên emulator |
| BUG-M2 | Không gọi `MobileAds.initialize()` | `RewardedAdSession.prepareOnce` initialize đúng 1 lần |
| BUG-M3 | Debug dùng Ad Unit ID thật | `AdUnitResolver`: debug dùng Google Sample, release chặn Sample |
| BUG-M4 | Thiếu `onAdFailedToShowFullScreenContent` | Đã xử lý trong `RewardedAdSession`, có test |
| BUG-M5 | Dialog thưởng không được await | `ButtonAdsWidget._onTap` await dialog; thưởng chỉ cộng trong `onUserEarnedReward` |
| BUG-N4 | `print()` trong production | Không còn `print(` trong `lib/` |
| BUG-N5 | `processSystemConfig` nuốt exception | Code Firestore đã xoá; repo mới có validate + cache |
| BUG-N6 | Retry ad không có trần | Không còn retry/timer/backoff |
| BUG-N7, N8 | `AdsManager` `_instance!` / truy cập field private | `AdsManager` đã thay bằng `RewardedAdSession` |
| BUG-N12 | `SystemConfigStorage` đọc lại mỗi `build()` | `SystemConfigStorage` đã xoá |
| BUG-N17 | Ad Unit ID mặc định rỗng | Resolver trả trạng thái "unavailable" rõ ràng, không load với ID rỗng |
| BUG-N18 | `key.properties` hard dependency | Chuyển thành BUG-M13 |
| BUG-N19 | `google-services.json` bị track | File đã xoá cùng Firebase |

## Tổng số đang mở

4 mục cần PO (D-03..D-06) · 1 Critical (chỉ khi phát hành iOS) · 9 Major · 14 Minor.
