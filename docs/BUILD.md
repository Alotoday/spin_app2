# Build & Run — LuckyRound (Android)

Tài liệu authoritative về cách build/run app. Mọi đường build khác với tài liệu này đều
có nguy cơ tạo ra artifact sai cấu hình quảng cáo.

## 1. Cờ bắt buộc: `--dart-define USE_NEXT_GEN_SDK=true`

App dùng `google_mobile_ads` 9.0.0 với **Google Mobile Ads Next-Gen SDK**
(`com.google.android.libraries.ads.mobile.sdk:ads-mobile-sdk`). Việc chọn Next-Gen hay
legacy SDK do dart-define `USE_NEXT_GEN_SDK` quyết định tại thời điểm build.

**Cờ này không có giá trị mặc định.** Thiếu cờ, build vẫn thành công nhưng app **âm thầm**
rơi về GMA SDK legacy (`play-services-ads`) — không có lỗi, không có warning, chỉ phát hiện
được bằng cách kiểm tra dependency tree hoặc `classes.dex` của artifact.

### 4 lệnh bắt buộc

```bash
flutter run                       --dart-define USE_NEXT_GEN_SDK=true
flutter build apk       --debug   --dart-define USE_NEXT_GEN_SDK=true
flutter build apk       --release --dart-define USE_NEXT_GEN_SDK=true
flutter build appbundle --release --dart-define USE_NEXT_GEN_SDK=true
```

## 2. CẢNH BÁO — nút "Build APK(s)" / "Generate Signed Bundle" của Android Studio

Menu **Build → Flutter → Build APK / Build App Bundle** và các nút build mặc định của
Android Studio (kể cả `./gradlew assembleRelease` gọi trực tiếp) **KHÔNG tự truyền**
`--dart-define USE_NEXT_GEN_SDK=true`. Artifact sinh ra từ các đường này sẽ dùng SDK legacy.

**Không dùng các nút đó để tạo artifact phát hành.** Chỉ dùng CLI ở mục 1 hoặc script ở mục 4.

### Cấu hình IDE để `flutter run` từ IDE cũng đúng

**Android Studio / IntelliJ** — `Run → Edit Configurations…` → chọn configuration Flutter →
ô **Additional run args**:

```
--dart-define USE_NEXT_GEN_SDK=true
```

**VS Code** — `.vscode/launch.json`:

```json
{
  "version": "0.2.0",
  "configurations": [
    {
      "name": "lucky_round (next-gen ads)",
      "request": "launch",
      "type": "dart",
      "toolArgs": ["--dart-define", "USE_NEXT_GEN_SDK=true"]
    }
  ]
}
```

Lưu ý: launch configuration của IDE chỉ ảnh hưởng `flutter run`, **không** ảnh hưởng nút
Build APK/Bundle của Android Studio.

## 3. Toolchain đã chốt

| Thành phần | Phiên bản |
|---|---|
| `compileSdk` / `targetSdk` | 36 (pin cứng, `android/app/build.gradle.kts`) |
| `minSdk` | 24 |
| NDK | 28.0.13004108 |
| Android Gradle Plugin | 8.10.0 |
| Gradle wrapper | 8.11.1 |
| JDK chạy Gradle | OpenJDK 21 (JBR đi kèm Android Studio) — yêu cầu ≥ 17 |
| Java bytecode target của app | 11 |

`java` trên PATH của máy dev có thể là JDK 8; Gradle **không** dùng nó — Flutter chọn JDK
qua Android Studio. Máy build/CI khác phải đảm bảo có JDK ≥ 17.

## 4. Script build release

```powershell
powershell -ExecutionPolicy Bypass -File tool\build_android_release.ps1
```

Script chạy tuần tự và dừng ngay tại bước fail đầu tiên:
`flutter clean` → `pub get` → `analyze` → `test` → `build apk --release` →
`build appbundle --release` (2 lệnh build đều kèm cờ Next-Gen), rồi in SHA-256 + kích thước
của APK và AAB.

Tham số `-SkipClean` bỏ qua `flutter clean` khi cần build lại nhanh — **không dùng** cho
artifact phát hành.

`flutter analyze` chạy với `--no-fatal-infos --no-fatal-warnings`: chỉ **error** mới chặn
build. Dự án còn 42 issue mức warning/info tồn đọng (unused_import, deprecated_member_use),
0 error. Nếu con số này tăng, xử lý riêng chứ không nới lỏng thêm ngưỡng.

## 5. Ký release

`android/app/build.gradle.kts` đọc `android/key.properties` (không có trong repo). File này
chứa credential keystore — **không commit, không log, không in ra console**. Máy build thiếu
`key.properties` sẽ fail ngay ở bước cấu hình Gradle.

## 6. AdMob App ID

`android/app/src/main/AndroidManifest.xml` khai báo
`com.google.android.gms.ads.APPLICATION_ID` = **`ca-app-pub-8286460050735630~1889653319`**
(publisher `8286460050735630`, khớp `AppConfig.expectedAdMobPublisherId`).

Sau mỗi lần build release, xác nhận giá trị này **trong artifact** chứ không chỉ trong
source XML:

```powershell
& "$env:LOCALAPPDATA\Android\Sdk\build-tools\36.1.0\aapt2.exe" dump xmltree `
    build\app\outputs\flutter-apk\app-release.apk --file AndroidManifest.xml `
  | Select-String -Pattern 'APPLICATION_ID' -Context 0,2
```

Phân biệt 3 loại định danh — không được dùng lẫn:

| Loại | Định dạng | Nơi khai báo |
|---|---|---|
| AdMob App ID | `ca-app-pub-<16 số>~<10 số>` (dấu `~`) | `AndroidManifest.xml` meta-data |
| Publisher ID | `pub-<16 số>` / `<16 số>` | `AppConfig.expectedAdMobPublisherId` |
| Rewarded Ad Unit ID | `ca-app-pub-<16 số>/<10 số>` (dấu `/`) | trả về từ API remote config |

## 7. File cấu hình release: `config/app_release.json` (bản 2.0.0 trở đi)

Bản release lấy ID quảng cáo thật và link chính sách bảo mật từ file này (được đóng gói
vào app như asset). Bản debug **luôn** dùng ID test của Google, không đọc ID trong file.

| Khoá | Bắt buộc cho release | Ghi chú |
|---|---|---|
| `admob_rewarded_android` | Có | `ca-app-pub-8286460050735630/XXXXXXXXXX` (cùng publisher với AdMob App ID trong AndroidManifest) |
| `admob_interstitial_android` | Có | như trên |
| `admob_app_open_android` | Không | App Open mặc định tắt từ xa; để trống nếu chưa dùng |
| `privacy_policy_url` | Có | link `https://` trang chính sách của bạn |
| `support_email` | Không | hiện mục "Góp ý" trong Cài đặt khi có |

Gradle task `verifyReleaseConfig` chạy trước mọi bản build release (APK và AAB) và **dừng
build với thông báo rõ** nếu thiếu/sai các khoá bắt buộc. `verifyReleaseSigning` dừng
build nếu thiếu `android/key.properties` (bản cập nhật trên Play phải ký bằng đúng
upload key cũ). Bản debug không cần `key.properties`.

Chỉ để build thử trên máy (không upload): thêm
`--android-project-arg=allowTestAdUnits=true` vào lệnh `flutter build` để chấp nhận ID
test và thiếu privacy URL. (Biến môi trường `ORG_GRADLE_PROJECT_...` không đi qua được
`flutter build` — đã thử, không có tác dụng.)

## 8. Địa chỉ AdHub

Mặc định `https://api.huongnguyenads.com`. Đổi khi build/chạy:

```bash
flutter run --dart-define USE_NEXT_GEN_SDK=true --dart-define API_BASE_URL=https://api.example.com
powershell -File tool\build_android_release.ps1 -ApiBaseUrl https://api.example.com
```

Thử với AdHub chạy trên XAMPP của máy dev: bản **debug** cho phép HTTP tới `127.0.0.1`,
`localhost`, `10.0.2.2` (`android/app/src/debug/res/xml/network_security_config.xml`),
dùng `adb reverse tcp:8090 tcp:8090` để emulator gọi được XAMPP. Bản release chỉ HTTPS.

## 9. Kiểm thử end-to-end trên emulator

```bash
# Emulator: dùng GPU thật; chế độ headless/swiftshader bị crash (segfault) trên máy này
emulator -avd LuckyRound_API36 -port 5580 -no-boot-anim -no-snapshot -gpu host
adb -s emulator-5580 reverse tcp:8090 tcp:8090      # app debug gọi AdHub local qua 127.0.0.1
adb -s emulator-5580 shell pm clear com.alotoday.luckyround
SCREENSHOT_DIR=D:/path/to/shots flutter drive --driver=test_driver/integration_test.dart \
  --target=integration_test/screens_test.dart -d emulator-5580 \
  --dart-define USE_NEXT_GEN_SDK=true --dart-define API_BASE_URL=http://127.0.0.1:8090/adhub-r5
```

Đổi cấu hình AdHub từ dòng lệnh: `php tool/e2e/adhub_admin.php --base=URL --cred=FILE
<settings|maintenance|version|ads|stats|show>` (file cred nằm ngoài repo). App chỉ tải lại
cấu hình khi đã quá `ttl_sec`, nên chờ quá TTL trước khi mở lại app.
