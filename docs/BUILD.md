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
