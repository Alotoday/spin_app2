# Gate 3 — Backend 3C: Android toolchain upgrade

- Task: #8 `[gate:3]` — backend-developer
- Ngày: 2026-07-29
- Log build đầy đủ, **không lọc**: `.ai-team/reports/gate3-backend-3c-build-debug-full.log` (13.407 dòng, `flutter clean` → `flutter build apk --debug --dart-define USE_NEXT_GEN_SDK=true -v`)

## 1. Thay đổi cấu hình

| Hạng mục | Trước | Sau | File |
|---|---|---|---|
| `compileSdk` | `flutter.compileSdkVersion` (trôi theo Flutter SDK máy build) | **`36`** pin cứng | `android/app/build.gradle.kts:19` |
| `targetSdk` | `flutter.targetSdkVersion` | **`36`** pin cứng | `android/app/build.gradle.kts:37` |
| `minSdk` | `flutter.minSdkVersion` | **`24`** pin cứng | `android/app/build.gradle.kts:36` |
| `ndkVersion` | `27.0.12077973` | **`28.0.13004108`** | `android/app/build.gradle.kts:20` |
| AGP (pluginManagement) | `8.2.2` | **`8.10.0`** | `android/settings.gradle.kts:18` |
| AGP (root `plugins{}`) | `8.7.0` | **`8.10.0`** | `android/settings.gradle.kts:26` |
| Gradle wrapper | `8.10.2-all` | **`8.11.1-all`** | `android/gradle/wrapper/gradle-wrapper.properties:5` |
| `android.enableJetifier` | `true` | **đã gỡ** | `android/gradle.properties` |
| plugin `com.google.gms.google-services` | 3 nơi (2 version) | **đã gỡ hết** (làm ở task 3B) | 3 file gradle |

Hai khai báo AGP trùng lặp nay **thống nhất cùng `8.10.0`** — trước đây `8.2.2` (pluginManagement) và `8.7.0` (root) khác nhau.

NDK `28.0.13004108` **chưa cài sẵn** trên máy (chỉ có 26.3/27.0/28.2/29.0); Gradle tự chấp nhận license và tải về trong lần build đầu (`Install NDK (Side by side) 28.0.13004108 ... complete`), không cần thao tác tay.

**Không đổi** (đúng chỉ đạo): `sourceCompatibility`/`targetCompatibility`/`jvmTarget` giữ `VERSION_11` — đây là Java bytecode target của app, khác với JDK chạy Gradle. `multiDexEnabled = true` giữ nguyên (thừa nhưng vô hại, không bắt buộc gỡ). Không dùng `android.suppressUnsupportedCompileSdk`.

## 2. JDK

Không cần thay đổi. Gradle chạy bằng JDK do Flutter chọn: **OpenJDK 21.0.9** (JBR đi kèm Android Studio, `flutter doctor -v`: `Java binary at: C:\Program Files\Android\Android Studio\jbr\bin\java`) — thoả yêu cầu JDK ≥ 17 của AGP 8.x. `java` trên PATH là 1.8.0_501 nhưng **không** được Gradle dùng. Không đặt `org.gradle.java.home` để tránh cứng hoá đường dẫn máy cá nhân vào repo; máy build/CI khác cần đảm bảo JDK 17+.

## 3. Kết quả build (câu hỏi Product Owner đặt ra)

```
flutter clean
flutter pub get
flutter build apk --debug --dart-define USE_NEXT_GEN_SDK=true -v
→ BUILD SUCCESSFUL in 50s
→ √ Built build\app\outputs\flutter-apk\app-debug.apk   (exit code 0)
```

### 3.1 Warning `compileSdk` còn xuất hiện không? → **KHÔNG**

Grep chuỗi `compileSdk` trên toàn bộ 13.407 dòng log: **0 kết quả**. Warning `"We recommend using a newer Android Gradle plugin to use compileSdk = 36"` của AGP 8.7.0 đã biến mất hoàn toàn sau khi nâng AGP 8.10.0 — đúng như dự đoán ở Gate 2, và **không cần** `android.suppressUnsupportedCompileSdk`.

### 3.2 Toàn bộ warning/note còn lại (đây là tất cả, không lược bớt)

```
warning: [options] source value 8 is obsolete and will be removed in a future release
warning: [options] target value 8 is obsolete and will be removed in a future release
warning: [options] To suppress warnings about obsolete options, use -Xlint:-options.
Note: .../google_mobile_ads-9.0.0/android/src/adsNextGenSdk/java/io/flutter/plugins/googlemobileads/FlutterRequestConfiguration.java uses or overrides a deprecated API.
Note: Recompile with -Xlint:deprecation for details.
Note: Some input files use unchecked or unsafe operations.
```

`source/target value 8` đến từ module **plugin bên thứ ba** (không phải app — app khai báo Java 11), chỉ là cảnh báo tương lai, không chặn build. Không xử lý ở task này.

### 3.3 Gỡ Jetifier → **PASS, giữ trạng thái đã gỡ**

Build sạch thành công sau khi xoá `android.enableJetifier=true`. Không có lỗi `support-v4`/`android.support.*` nào trong log. (Các dòng `jetifier-*.jar` còn thấy trong log là artifact nội bộ trên classpath của chính AGP, không phải transform đang chạy trên dependency của app.)

### 3.4 GMA Next-Gen SDK có thực sự được đóng gói không? → **CÓ** (2 bằng chứng độc lập)

1. Flag tới được Dart compiler: `frontend_server_aot ... -DUSE_NEXT_GEN_SDK=true ...` (log dòng 5089).
2. Phía Android biên dịch **source set Next-Gen** của plugin: `google_mobile_ads-9.0.0/android/src/adsNextGenSdk/...` (log dòng 12488), và dependency graph chứa **`com.google.android.libraries.ads.mobile.sdk:ads-mobile-sdk:1.1.1`** (Next-Gen SDK) — trong khi **không** có `play-services-ads` (SDK cũ); chỉ còn `play-services-ads-identifier:18.0.0`.

Không dùng mediation (đã xác nhận lại `pubspec.yaml`: chỉ có `google_mobile_ads`, không có adapter nào) → **không cần** bước `exclude com.google.android.gms`.

## 4. Lệnh build/run bắt buộc kèm cờ Next-Gen

Cờ `USE_NEXT_GEN_SDK` **không có giá trị mặc định** — thiếu cờ thì app rơi về SDK GMA cũ. Mọi lệnh Android phải kèm:

```bash
flutter run                    --dart-define USE_NEXT_GEN_SDK=true
flutter build apk    --debug   --dart-define USE_NEXT_GEN_SDK=true
flutter build apk    --release --dart-define USE_NEXT_GEN_SDK=true
flutter build appbundle --release --dart-define USE_NEXT_GEN_SDK=true
```

Trong IDE: khai báo dart-define trong launch configuration (VS Code `.vscode/launch.json` → `"toolArgs": ["--dart-define", "USE_NEXT_GEN_SDK=true"]`; Android Studio → Run/Debug Configurations → Additional run args). **Chưa tạo file launch configuration** ở task này vì không được yêu cầu và `.vscode/` không được track trong repo — Team Lead quyết định có thêm hay không.

## 5. Trạng thái kiểm tra

| Lệnh | Kết quả |
|---|---|
| `flutter clean` + `flutter pub get` | pass |
| `flutter build apk --debug --dart-define USE_NEXT_GEN_SDK=true` | **pass (exit 0)**, APK 172 MB |
| `flutter analyze` | **42 issue**, 0 error (baseline Gate 1: 47) |

Chưa build release / AAB / kiểm 16KB alignment — thuộc task #11 (qa-test-engineer) theo đúng phân công.
