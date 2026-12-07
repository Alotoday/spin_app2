# Gate 3.1-A — Sửa AdMob App ID + rebuild release + verify artifact

- Task: #13 `[gate:3]` — backend-developer
- Ngày: 2026-07-29 (giờ máy build UTC+07:00)
- Token profile: `balanced`
- Log build đầy đủ, không lọc: `.ai-team/reports/gate3.1-build-release-full.log` (183 dòng)

---

## 1. Thay đổi source

| File | Thay đổi |
|---|---|
| `android/app/src/main/AndroidManifest.xml:37` | `com.google.android.gms.ads.APPLICATION_ID`: `ca-app-pub-3671223354020315~4990318161` → **`ca-app-pub-8286460050735630~1889653319`** |
| `tool/build_android_release.ps1` | **Mới** — build script release (mục 3) |
| `docs/BUILD.md` | **Mới** — tài liệu build authoritative (mục 4) |

`git diff` của Manifest (thay đổi duy nhất, 1 dòng):

```diff
-        <meta-data android:name="com.google.android.gms.ads.APPLICATION_ID" android:value="ca-app-pub-3671223354020315~4990318161"/>
+        <meta-data android:name="com.google.android.gms.ads.APPLICATION_ID" android:value="ca-app-pub-8286460050735630~1889653319"/>
```

Không sửa file nào khác trong `lib/`, `android/`, `test/`.

## 2. Kết quả rà soát các nơi khác có thể chứa App ID

Tự quét lại độc lập, không chỉ tin báo cáo Team Lead. Kết quả **khớp** với báo cáo:

| Nơi kiểm tra | Kết quả |
|---|---|
| `android/app/src/debug/AndroidManifest.xml` | Tồn tại, **chỉ có** `uses-permission INTERNET` — không có App ID |
| `android/app/src/profile/AndroidManifest.xml` | Tồn tại, nội dung y hệt debug — không có App ID |
| Manifest flavor khác | Không có (`find android -name AndroidManifest.xml` = đúng 3 file main/debug/profile) |
| `android/app/build.gradle.kts` | **Không có** `manifestPlaceholders`, không có productFlavors, không có resValue nào chứa App ID |
| Dart-define / resource / `strings.xml` | Không nơi nào chứa App ID |
| `ios/` | Không có `GADApplicationIdentifier` (ngoài phạm vi, đúng backlog `DEFERRED_IOS`) |

**Quét toàn repo chuỗi `3671223354020315`** (trừ `build/`, `.git/`): còn xuất hiện ở
`test/services/ads/ad_unit_resolver_test.dart:16,21` và các file tài liệu `.ai-team/`, `docs/`.

Đã **đọc lại test này để tự xác nhận** thay vì bỏ qua theo lời người khác: 2 assert dùng chuỗi
`ca-app-pub-3671223354020315~4990318161` để kiểm tra `publisherOf(...)` trả `null` và
`isWellFormedAdUnitId(...)` trả `false` — tức test khẳng định **chuỗi có dấu `~` không phải Ad Unit ID
hợp lệ**. Đây là test về ĐỊNH DẠNG, giá trị publisher trong đó chỉ là dữ liệu ví dụ và không có ý nghĩa
khẳng định publisher nào đúng. **Giữ nguyên, không sửa** (đúng chỉ đạo task).

`lib/config/app_config.dart:15` — `expectedAdMobPublisherId = '8286460050735630'` đã đúng từ trước,
**không đổi gì**. Sau thay đổi này, App ID trong Manifest và publisher trong `AppConfig` đã **cùng
publisher `8286460050735630`** — mismatch cấu hình build-time đã hết.

## 3. Build script `tool/build_android_release.ps1`

Chạy tuần tự, `$ErrorActionPreference='Stop'` + kiểm `$LASTEXITCODE` sau **mỗi** lệnh, throw và
`exit 1` ngay tại bước fail đầu tiên. Không đọc/ghi/log `key.properties` hay bất kỳ credential ký nào.
Kết thúc in SHA-256 + kích thước APK/AAB, và fail nếu artifact không tồn tại.

**Một điểm cần Team Lead/PO biết — không phải tự ý nới lỏng, mà là ngưỡng fail khai báo tường minh:**
`flutter analyze` **thoát exit code 1** trên chính dự án này vì còn **42 issue mức warning/info tồn đọng
từ trước Gate 3** (`unused_import`, `deprecated_member_use`), **0 error**. Nếu script fail cứng theo exit
code trần của `analyze`, nó sẽ **không bao giờ chạy tới bước build** — trong khi dọn 42 lint nằm ngoài
phạm vi task #13 và vi phạm quy tắc "không tái cấu trúc phần không liên quan".

Xử lý: dùng flag chính thức của Flutter `--no-fatal-infos --no-fatal-warnings` → **chỉ error mới chặn
build**, exit code vẫn được kiểm tra nghiêm ngặt (đã verify: cùng 42 issue, exit code 0). Đây là khai
báo ngưỡng, **không phải nuốt exit code** — không có `try/catch` bỏ qua lỗi, không có `| Out-Null`.
Đã ghi rõ lý do trong comment của script và trong `docs/BUILD.md §4`. Nếu số issue tăng so với mốc 42
thì phải xử lý riêng chứ không nới thêm ngưỡng.

## 4. Tài liệu build `docs/BUILD.md`

Gồm: 4 lệnh bắt buộc kèm `--dart-define USE_NEXT_GEN_SDK=true`; **cảnh báo rõ** nút
Build → Flutter → Build APK/App Bundle của Android Studio và `./gradlew assembleRelease` gọi trực tiếp
**KHÔNG tự truyền** dart-define này và sẽ âm thầm tạo artifact dùng SDK legacy; hướng dẫn cấu hình
Android Studio (Edit Configurations → Additional run args) và VS Code (`launch.json` → `toolArgs`), kèm
lưu ý launch config chỉ ảnh hưởng `flutter run` chứ không ảnh hưởng nút Build; bảng toolchain đã chốt;
cách chạy script; cảnh báo `key.properties`; cách verify App ID trong artifact bằng aapt2; bảng phân
biệt App ID (`~`) / Publisher ID / Ad Unit ID (`/`).

## 5. Rebuild toàn bộ — kết quả thật

Lệnh đã chạy (1 lần, từ đầu, sau khi đã sửa Manifest):

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tool\build_android_release.ps1
```

tương đương chuỗi lệnh:

```
flutter clean
flutter pub get
flutter analyze --no-fatal-infos --no-fatal-warnings
flutter test
flutter build apk       --release --dart-define USE_NEXT_GEN_SDK=true
flutter build appbundle --release --dart-define USE_NEXT_GEN_SDK=true
```

| Bước | Kết quả |
|---|---|
| `flutter clean` | PASS |
| `flutter pub get` | PASS |
| `flutter analyze` | **42 issues, 0 error** (đúng baseline Gate 3) |
| `flutter test` | **37/37 PASS** (`All tests passed!`) |
| `flutter build apk --release` | **PASS** — `assembleRelease` 191.6s |
| `flutter build appbundle --release` | **PASS** — `bundleRelease` 23.2s |
| Exit code script | **0** — `BUILD OK in 255s` |

## 6. Bằng chứng artifact

### 6.1 Trạng thái source tại thời điểm build

- HEAD: `59c72357127f54188aaf1018f5c5fcb6698c9049` (branch `production`) — **chưa commit** thay đổi nào
  (đúng quy định: backend-developer không được commit).
- `git diff --stat`: **36 files changed, 1097 insertions(+), 1170 deletions(-)** (đã bao gồm 1 dòng Manifest).
- Untracked thuộc task này: `tool/`, `docs/BUILD.md`.
- Nội dung `AndroidManifest.xml:37` tại thời điểm build: đã là App ID mới (verify bằng `sed -n 37p` trước khi chạy build).

### 6.2 Artifact

| Hạng mục | APK release | AAB release |
|---|---|---|
| Đường dẫn | `build\app\outputs\flutter-apk\app-release.apk` | `build\app\outputs\bundle\release\app-release.aab` |
| Kích thước | **64.814.705 byte** (61,81 MiB / 64,81 MB) | **58.452.421 byte** (55,74 MiB / 58,45 MB) |
| SHA-256 | `7bee6093af5c817beef4f6a4d8cba5b4ab19724f4397769d0e6182b8200db851` | `2c32a7ebba52421d7bc081d229f40596c90922210ff937b9f08881e7b30c0472` |
| Thời điểm tạo | 2026-07-29 00:53:26 +0700 | 2026-07-29 00:53:54 +0700 |

SHA-256 được lấy **2 lần bằng 2 công cụ độc lập** (`Get-FileHash` trong script và `certutil -hashfile`)
— **khớp nhau hoàn toàn**.

Lưu ý đọc số: kích thước này **không** khác artifact Gate 3 cũ về mặt hồi quy — báo cáo Gate 3 ghi
"64.8 MB / 58.5 MB" (đơn vị thập phân, byte/10⁶), script mới in "61.81 MB / 55.74 MB" (thực chất là MiB).
Cùng một cỡ file.

### 6.3 Định danh app

`aapt2 dump badging` (build-tools **36.1.0**):

```
package: name='com.alotoday.luckyround' versionCode='2' versionName='1.0.1'
         platformBuildVersionName='16' platformBuildVersionCode='36' compileSdkVersion='36'
minSdkVersion:'24'
targetSdkVersion:'36'
```

Khớp `applicationId` trong `build.gradle.kts` và `version: 1.0.1+2` trong `pubspec.yaml`.
**Không đổi** package/applicationId.

### 6.4 Chữ ký release

`apksigner verify --print-certs --verbose` (đã lọc, không in credential):

```
Verifies
Verified using v2 scheme (APK Signature Scheme v2): true
   (v1 JAR signing: false, v3: false, v3.1: false, v4: false)
Number of signers: 1
Signer #1 certificate DN: CN=My LuckyRound, OU=Dev, O=MyCompany, L=Hanoi, ST=HN, C=VN
Signer #1 certificate SHA-256: b7fc1abe02e06c02dd2df811091243e1539b835d68ee93c66297d16efc0733b2
Signer #1 certificate SHA-1  : 8e2bb2814aa330b80c06325b6aea8ac6073c5799
Signer #1 key algorithm      : RSA, 2048 bit
```

APK được ký hợp lệ bằng keystore release (không phải debug key). Không đọc/hiển thị nội dung
`key.properties`.

*Quan sát Minor (không chặn, ngoài phạm vi task #13):* APK chỉ có **v2 scheme**, không bật v1/v3/v3.1.
Với `minSdk = 24` thì v2 là đủ và Google Play chấp nhận, nhưng nếu sau này cần key rotation thì phải bật
v3. Nêu ra để minh bạch, **không tự sửa** signing configuration.

## 7. Xác minh App ID **trong artifact** (không chỉ grep source XML)

### 7.1 Giá trị cuối cùng trong APK release — `aapt2 dump xmltree`

```
E: meta-data (line=109)
  A: android:name (0x01010003)="com.google.android.gms.ads.APPLICATION_ID"
  A: android:value(0x01010024)="ca-app-pub-8286460050735630~1889653319"
```

→ **ĐÚNG** giá trị Product Owner chốt. Đây là binary XML đã qua manifest merger + AAPT2 compile trong
chính APK release, không phải file source.

### 7.2 Quét publisher cũ trong nội dung nhị phân artifact

Giải nén toàn bộ **545 entry của APK** và **578 entry của AAB**, quét mọi file (kể cả `classes*.dex`,
`resources.arsc`, `libapp.so`, binary `AndroidManifest.xml`):

| Chuỗi tìm | Mã hoá | APK | AAB |
|---|---|---|---|
| `3671223354020315` (publisher cũ) | UTF-8 | **0** | **0** |
| `3671223354020315` | UTF-16LE | **0** | **0** |
| `4990318161` (hậu tố App ID cũ) | UTF-8 | **0** | **0** |
| `4990318161` | UTF-16LE | **0** | **0** |
| `8286460050735630` (publisher đúng) — **đối chứng dương** | UTF-8 | `lib/*/libapp.so` (3 ABI) | `base/lib/*/libapp.so` (3 ABI) + `base/manifest/AndroidManifest.xml` |
| `8286460050735630` — **đối chứng dương** | UTF-16LE | `AndroidManifest.xml` (binary AXML) | — |

**Ghi chú phương pháp (quan trọng cho ai tái kiểm):** binary AXML trong APK lưu chuỗi ở **UTF-16LE**,
nên grep UTF-8 thông thường **cho âm tính giả** trên `AndroidManifest.xml` của APK. Vì vậy đã quét bổ sung
bằng PCRE với pattern UTF-16LE (`grep -P '3\x{00}6\x{00}7...'`), và **chứng minh phương pháp hoạt động
bằng đối chứng dương**: cùng phương pháp đó tìm thấy publisher mới trong đúng file `AndroidManifest.xml`
nhị phân. Nghĩa là kết quả "0" cho publisher cũ là âm tính thật, không phải do phương pháp sai.
(Lần quét UTF-16 đầu tiên dùng `$'...'` của bash đã bị bash cắt chuỗi tại byte NUL → kết quả vô nghĩa,
đã phát hiện và làm lại; không dùng kết quả đó.)

**Kết luận mục 7: publisher cũ `3671223354020315` đã bị loại bỏ hoàn toàn khỏi cả 2 artifact release.**

## 8. Kiểm tra hồi quy nhanh trên artifact mới (không thay thế task #14)

| Hạng mục | Kết quả trên APK release mới |
|---|---|
| Next-Gen GMA SDK | `ads/mobile/sdk` xuất hiện **7 lần** trong `classes*.dex` |
| GMA legacy | `gms/ads/AdActivity` — **0** |
| Firebase class thật | `Lcom/google/firebase` — **0**; `io/flutter/plugins/firebase` — **0** |
| `google-services.json` trong APK | **0 file** |
| Resource `google_app_id` trong `resources.arsc` | **0** |

**Cảnh báo cho QA task #14 để tránh false positive:** grep chữ "firebase" thô trên `classes*.dex` sẽ ra
**13 match**, nhưng kiểm tra chi tiết cho thấy **toàn bộ đều là chuỗi phản chiếu (reflection) nằm bên
trong chính GMA SDK và Flutter engine**, ví dụ `FirebaseAnalyticsAdapter`,
`gads:firebase_analytics_class_name`, `"Failed to invoke the Firebase static method"`,
`"deferred components. No Firebase class found."`. Chuỗi
`com.google.firebase.analytics.FirebaseAnalytics` xuất hiện ở **dạng tên có dấu chấm** (chuỗi tra cứu
runtime), **không phải** class descriptor `Lcom/google/firebase/...;` — và số descriptor thật = 0.
Đây là tích hợp tuỳ chọn của GMA SDK, kích hoạt chỉ khi app có Firebase; app này không có.
**Không phải Firebase còn sót.**

## 9. Trạng thái / giới hạn

**Đã hoàn thành đúng phạm vi task #13**: sửa Manifest, rà soát toàn bộ nơi có thể chứa App ID, build
script, tài liệu build, rebuild thật từ đầu, thu thập bằng chứng hash/fingerprint/định danh, verify App ID
trong artifact bằng aapt2 + quét nhị phân 2 mã hoá.

**Ngoài phạm vi task này, chưa làm (thuộc task #14 hoặc còn tồn đọng):**

1. **Chưa runtime test** — chưa cài APK lên thiết bị/emulator Android 16, chưa quan sát request quảng cáo
   thật. Task này chỉ chứng minh **cấu hình build-time đã đúng**; **không** khẳng định Rewarded ads phục
   vụ được ở production. Điều kiện (2)(3)(4) trong mục 5 báo cáo Gate 3 (API release trả Rewarded unit hợp
   lệ, unit thuộc publisher `8286460050735630`, runtime request được kiểm tra) **vẫn chưa thoả**.
2. **Chưa gọi API `api.huongnguyenads.com` thật** lần nào.
3. **16KB alignment chưa kiểm lại** trên artifact MỚI này (`bundletool`/`zipalign`) — kết quả PASS trước
   đây là của artifact cũ, hash khác.
4. `android/build/` vẫn untracked, `.gitignore` root chỉ có `/build/` — cảnh báo cũ từ Gate 3 chưa xử lý.
5. Không commit/push bất kỳ thay đổi nào (đúng quyền hạn backend-developer).
