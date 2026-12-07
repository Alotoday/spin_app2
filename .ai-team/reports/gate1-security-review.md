<!-- ai-team-framework: Gate 1 takeover audit report -->
# Gate 1 — Security & Secret Review (read-only)

- Task: #3, owner: reviewer-security
- Phạm vi: secret scan, cấu hình AdMob/Firebase, Android/iOS config hiện trạng, Firestore rules, rủi ro OWASP-style trong code Dart.
- Không sửa file source. Không hiển thị giá trị secret thật.
- Một số điểm đã được Team Lead xác minh chéo trực tiếp trên repo (đánh dấu **[verified]**).

## CRITICAL

**C1. Không có Firestore security rules trong repo + không có auth/App Check → nguy cơ chiếm đoạt cấu hình quảng cáo/điểm thưởng** **[verified: không tìm thấy firestore.rules/firebase.json/storage.rules trong repo]**
- `pubspec.yaml:41-42` chỉ có `firebase_core` + `cloud_firestore`, không có `firebase_auth`/`firebase_app_check` → truy cập Firestore không xác thực.
- `lib/features/system_config/repositories/system_config_repository.dart:17-21` đọc `ad_config/1` từ Firestore; `lib/widgets/button_ads_widget.dart:40-47` lấy Ad Unit ID trực tiếp từ config remote đó.
- `android/app/google-services.json` đang được git track **[verified: `git ls-files` xác nhận có mặt]** → lộ `project_id`/`api_key`/`project_number`, biến rủi ro từ lý thuyết thành khả thi (kẻ tấn công biết project để thử ghi đè `ad_config/1.adIdAndroid/adIdIos` hoặc `initPoint` nếu rules Firestore thật đang ở chế độ mở/test).
- **Đã xác nhận**: không có file rules trong repo, không có auth/App Check. **Chưa xác nhận**: rules thật đang cấu hình gì trên Firebase Console — cần Product Owner kiểm tra trực tiếp trên Console, đây là việc ưu tiên số 1.

## MAJOR

- **M1. `android/key.properties` — mật khẩu keystore yếu.** File đã được gitignore đúng cách **[verified: `android/.gitignore` có dòng `key.properties`, `**/*.jks`, `**/*.keystore`; `git ls-files` xác nhận key.properties KHÔNG bị track]**. Nhưng `storePassword`/`keyPassword` dùng chung một chuỗi số đơn giản, độ mạnh thấp. Không in giá trị.
- **M2. Thiếu callback `onAdFailedToShowFullScreenContent`** — `lib/widgets/button_ads_widget.dart:79-98`. Chỉ có `onAdShowedFullScreenContent`/`onAdDismissedFullScreenContent`. Nếu show thất bại: `RewardedAd` không được `dispose()` (rò rỉ) và không có lịch reload → rewarded ad "chết" đến khi restart app.
- **M3. Không thấy gọi `MobileAds.instance.initialize()`** — grep toàn `lib/` không thấy `MobileAds.instance`/`RequestConfiguration`/`testDeviceIds`. `lib/main.dart:28` gọi thẳng `AdsManager.init()` → `RewardedAd.load()`. Cần QA xác minh hành vi runtime thật (đây là quan sát từ đọc code, chưa chạy app để xác nhận ad có load được không).
- **M4. Không tách Ad Unit ID test cho debug build.** `kDebugMode` (đã import ở `button_ads_widget.dart:5`) không được dùng để chọn ID test. Mọi build kể cả debug đều gọi ID thật từ Firestore → rủi ro invalid traffic, có thể vi phạm chính sách AdMob (không chỉ là bug kỹ thuật).
- **M5. Lỗ hổng thưởng tiềm ẩn (chưa có tác động thực tế hiện tại).** `lib/widgets/button_ads_widget.dart:146-168`: khi `isReward == true`, `showDialog(...)` không được `await`, code chạy tiếp xuống nhánh `else { await widget.onCaculate(); }`. Với user còn điểm (`isOutOfPoint == false`), `onCaculate()` chạy ngay trong khi dialog "xem quảng cáo" vừa hiện. **Tác động hiện tại = 0** vì nơi gọi duy nhất (`lib/features/user_point/screens/point_screen.dart:183-187`) truyền `onCaculate: () async {}` rỗng — nhưng đây là chỗ dễ biến thành lỗ hổng trao thưởng nếu sau này thêm logic vào callback đó mà không sửa luồng await.
- **M6. iOS chưa được cấu hình đầy đủ — release blocker.** Không có `ios/Runner/GoogleService-Info.plist` → `Firebase.initializeApp()` (`lib/main.dart:25`) sẽ crash trên iOS. `ios/Runner/Info.plist` không có `GADApplicationIdentifier` → Google Mobile Ads SDK crash khi init trên iOS. Thiếu cả `SKAdNetworkItems` và `NSUserTrackingUsageDescription`.

## MINOR

- **N1.** `android/app/google-services.json` đang được git track, `.gitignore` không loại trừ. Theo Google đây là client config chứ không phải secret tuyệt đối, nhưng lộ `project_id`/`api_key`/`project_number` (liên quan trực tiếp C1). Đề xuất bổ sung `.gitignore` cho `google-services.json`, `GoogleService-Info.plist`, `.env*` — việc gỡ file đã track khỏi lịch sử git cần Product Owner quyết định riêng.
- **N2. Crash từ xa qua `primaryColor` remote config.** `lib/utils/color_util.dart:21` — `int.parse(..., radix: 16)` không bắt `FormatException`. Giá trị đến từ `system_config_repository.dart:34` (`'0xFF' + data['primaryColor']`). Chuỗi không phải hex hợp lệ nhưng đủ độ dài sẽ qua được kiểm tra độ dài rồi ném exception ngay trong `build()`. Phụ thuộc cùng quyền ghi Firestore như C1.
- **N3. Điểm thưởng lưu hoàn toàn client-side** — `lib/features/user_point/repositories/user_point_repository.dart` chỉ đọc/ghi SharedPreferences, không xác thực server. Máy root/emulator sửa điểm được. Chấp nhận được với app hiện tại (điểm không có giá trị tiền tệ), nhưng cần xử lý server-side nếu sau này thêm IAP/phần thưởng thật.
- **N4. `print()` trong production code** — `system_config_repository.dart:55`, `button_ads_widget.dart:105`. Nên dùng logger có thể tắt được.
- **N5. Ad Unit ID mặc định là chuỗi rỗng** — `system_config_storage.dart:23-24, 60-61`. Khi offline/Firestore lỗi, `RewardedAd.load(adUnitId: '')` sẽ fail. Nên có fallback.
- **N6. Build phụ thuộc cứng vào `key.properties`** — `android/app/build.gradle.kts:12-15` load file không điều kiện tại configure time. Bất kỳ máy nào (CI, máy dev khác) thiếu file này sẽ **fail cả debug build**. Liên quan trực tiếp Task #2 (qa-baseline) — máy hiện tại có file nên build được, máy khác chưa chắc.

## Ghi nhận hiện trạng cấu hình (không đề xuất thay đổi)

- Android: `applicationId` = `namespace` = `com.alotoday.luckyround` (`build.gradle.kts:18,33`); signingConfig `release` đọc từ `key.properties`; `minSdk 23` (nguyên bản trước khi bị công cụ Flutter tự đổi — xem báo cáo baseline task #2), `minifyEnabled`/`shrinkResources` bật.
- AdMob App ID Android **[verified]**: `AndroidManifest.xml:37` = `ca-app-pub-3671223354020315~4990318161` — **là ID thật**, không phải ID test mặc định của Google (`ca-app-pub-3940256099942544~...`). Đây là nơi duy nhất trong repo có chuỗi `ca-app-pub`; toàn bộ Ad Unit ID còn lại đều đến từ Firestore (không hardcode trong source).
- iOS: `CFBundleIdentifier` dùng biến `$(PRODUCT_BUNDLE_IDENTIFIER)`, display name "Spin Wheel" (`Info.plist:8`) — lệch tên hiển thị so với Android ("LuckyRound"). Chỉ ghi nhận, không đề xuất đổi.
- Permission Android: chỉ `INTERNET`. Không có tracking/analytics permission thừa.
- Không tìm thấy hardcoded URL/endpoint nào trong `lib/` (đã grep `https?://`).
- Không tìm thấy `.env`, service account JSON, private key, certificate nào trong repo.
- Chỉ có 1 input field của người dùng (`customize_spin_screen.dart:308`), dữ liệu chỉ lưu local và render text → không có bề mặt injection đáng kể.

## Rủi ro còn lại / cần người xác minh thủ công

1. Rules Firestore thật đang cấu hình gì trên Firebase Console (C1) — không đọc được từ repo, cần Product Owner kiểm tra trực tiếp.
2. AdMob có thực sự load quảng cáo được không khi chạy app thật (M3) — cần chạy app, chưa nằm trong phạm vi audit read-only này.
3. Đây là review trên snapshot hiện tại của source; chưa có PR/diff nào để review theo luồng thường ngày.

## Tổng kết mức độ

1 Critical · 6 Major · 6 Minor. Không có lỗi biên dịch/security block cứng nào phát hiện qua static review; rủi ro lớn nhất là **C1 (Firestore rules)** vì có thể ảnh hưởng trực tiếp doanh thu quảng cáo và tính toàn vẹn dữ liệu người dùng.
