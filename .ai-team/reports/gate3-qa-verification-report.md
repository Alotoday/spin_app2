# Gate 3 — QA 3F: Automated tests + full build verification

- Task: #11 `[gate:3]` — qa-test-engineer
- Ngày: 2026-07-29
- Token profile: `balanced`
- Phạm vi: chỉ viết test + chạy verification. **Không sửa business logic** (0 file trong `lib/` bị thay đổi bởi task này).

---

## 1. Tổng kết PASS/FAIL

| # | Lệnh / hạng mục | Kết quả | Ghi chú |
|---|---|---|---|
| 1 | `dart format --set-exit-if-changed --output=none .` | **PASS** (exit 0) | 45 file, 0 changed. Chỉ 5 file test mới do QA viết cần format, đã format; **0 file `lib/` bị đụng**. |
| 2 | `flutter analyze` | **PASS** (42 issue, **0 error**) | Baseline Gate 1 = 47 → **giảm 5**. Bằng đúng con số của task #8/#12. Test mới thêm **0 issue**. |
| 3 | `flutter test` | **PASS** (exit 0) | **37/37 test pass**, 7 file test (trước task này dự án có **0 test**). |
| 4 | `flutter build apk --debug --dart-define USE_NEXT_GEN_SDK=true` | **PASS** (exit 0) | 19.0s. |
| 5 | `flutter build apk --release --dart-define USE_NEXT_GEN_SDK=true` | **PASS** (exit 0) | **Lần đầu tiên dự án build release thật.** 189.9s, `app-release.apk` 61.8 MB. |
| 6 | `flutter build appbundle --release --dart-define USE_NEXT_GEN_SDK=true` | **PASS** (exit 0) | 30.3s, `app-release.aab` 55.7 MB. |
| 7 | R8 / minify + manifest merge | **PASS** | Xem mục 4. |
| 8 | 16KB page-size alignment | **PASS** (APK), **PARTIAL** (AAB) | Xem mục 5 — bundletool chưa cài. |
| 9 | Dependency tree (Firebase / Next-Gen) | **PASS** | Xem mục 6 — kèm 1 phát hiện quan trọng. |
| 10 | Ad Unit publisher trong release | **PASS** về sample ID, **FAIL về mismatch App ID** | Xem mục 7. |

**Blocker Critical còn lại: 1** (AdMob App ID publisher mismatch — mục 7). Không có Major mới.

Log build đầy đủ: `scratchpad/build-release-apk.log`, `build-release-aab.log`, `gradle-deps.log`, `gradle-deps-nextgen.log`
(thư mục scratchpad phiên QA, không commit vào repo).

---

## 2. Automated tests đã viết (7 file, 37 test)

Dự án trước đó có **0 test**. Không thêm dependency mới nào (`mockito`/`build_runner` **không** được thêm) — toàn bộ dùng `flutter_test` sẵn có.

| File | Số test | Bao phủ |
|---|---|---|
| `test/support/fake_gma_platform.dart` | (harness) | Giả lập platform channel của `google_mobile_ads`: ghi lại lời gọi Dart→native và bơm ngược sự kiện native→Dart. |
| `test/services/ads/rewarded_ad_session_happy_path_test.dart` | 1 | load 1 lần · show 1 lần · double-tap bị chặn · **cộng thưởng đúng 1 lần** · sau `consumed` không load/show lại. |
| `test/services/ads/rewarded_ad_session_dismiss_without_reward_test.dart` | 1 | dismiss trước earned → **không cộng thưởng**. |
| `test/services/ads/rewarded_ad_session_load_failure_test.dart` | 1 | load fail → `unavailable`, **không retry**, show bị từ chối. |
| `test/services/ads/rewarded_ad_session_consent_blocked_test.dart` | 1 | UMP từ chối → **không gọi `MobileAds.initialize()`, không gọi `load()`**. |
| `test/services/ads/ad_unit_resolver_test.dart` | 5 | `publisherOf`, phân biệt App ID (`~`) với Ad Unit ID (`/`), malformed, publisher mẫu ≠ publisher production. |
| `test/services/remote_config/remote_config_models_test.dart` | 15 | parse hợp lệ · `success != true` · schema_version sai/thiếu · TTL clamp · enum lạ → fail-safe · ads rỗng · chuỗi rỗng → null. |
| `test/services/remote_config/remote_config_cache_test.dart` | 9 | ghi/đọc · **không lưu `integrity_token`** · cache hết hạn → `isStale`/`isUsable=false` · JSON hỏng → null (không ném) · `invalidate`. |
| `test/services/remote_config/remote_config_api_test.dart` | 6 | payload không field thừa · 200 · **403/404 → `invalidatesAdsCache=true`** · **422/429/5xx/timeout → giữ cache** · body sai kiểu → malformed. |

**Điểm quan trọng về chất lượng test**: các test rewarded **không** chỉ đọc trạng thái nội bộ — chúng đếm số lời gọi `loadRewardedAd` / `showAdWithoutView` thực sự phát ra qua platform channel, nên xác minh được đúng bất biến "một-lần-mỗi-phiên" mà Gate 2 yêu cầu.

### 2.1 Hạn chế đã biết của bộ test (nêu rõ, không che giấu)

1. **Nhánh release của `AdUnitResolver.resolveRewarded` KHÔNG thể unit test.** Hàm `return` sớm khi `!kReleaseMode`, mà `kReleaseMode` là hằng số biên dịch nên `flutter test` (luôn debug) không bao giờ chạm tới nhánh kiểm `missingConfig` / `adsDisabled` / `sampleIdInRelease` / `publisherMismatch` / `forceUpdate`. **Phải kiểm thủ công trên build release.**
2. **`RewardedAdSession` là singleton không có API reset** → mỗi kịch bản vòng đời phải là một file test riêng (mỗi file `flutter test` chạy trong isolate riêng). Đây là hệ quả thiết kế, đã ghi chú trong file test; không đề nghị sửa business logic chỉ để dễ test.
3. **`RemoteConfigRepository._refresh()` chưa được test end-to-end** vì repository tự khởi tạo `RemoteConfigApi()` bên trong (không inject được) và `refresh()` memoize `_refreshFuture` (một lần/process). Đã test riêng từng nửa: `RemoteConfigApi.fetchConfig` (inject được `Dio`) và `loadFromCache`. Nhánh `AdsAccessStatus.unknown` giữ `ads` từ cache tin cậy **chưa có test**.
4. Harness dùng 2 `implementation_imports` vào `package:google_mobile_ads/src/...` (kèm `// ignore:` từng dòng, chỉ trong file test). Nếu plugin đổi cấu trúc nội bộ khi nâng version, harness có thể phải sửa.

---

## 3. `flutter analyze` — đối chiếu baseline

- Gate 1 baseline: **47 issue**
- Hiện tại: **42 issue, 0 error, 0 warning mới**
- 42 issue còn lại đều là `info`/`warning` **có từ trước** (2 `unused_import` liquid_glass, `deprecated_member_use` cho `withOpacity`/`red`/`green`/`blue`, `library_private_types_in_public_api` trong liquid_glass, `depend_on_referenced_packages` cho `flutter_native_splash`). Không có issue nào đến từ code Gate 3 hoặc từ test mới.

---

## 4. R8 / minify + manifest merge — PASS

`android/app/build.gradle.kts:56-61` bật thật: `isMinifyEnabled = true`, `isShrinkResources = true`, `proguard-android-optimize.txt` + `proguard-rules.pro`.

| Kiểm tra | Kết quả |
|---|---|
| `ClassNotFoundException` / `NoSuchMethodError` / `Missing class` trong log release | **0 kết quả** |
| `build/app/outputs/mapping/release/missing_rules.txt` | **KHÔNG tồn tại** → R8 không cần keep-rule bổ sung nào. `mapping.txt` (31.8 MB) tồn tại → R8 đã thực sự chạy và obfuscate. |
| `android/app/proguard-rules.pro` | File rỗng — và đúng là **không cần** thêm rule, chứng minh bằng việc không có `missing_rules.txt`. Rủi ro Gate 2 nêu về reflection `cloud_firestore` đã biến mất cùng Firebase. |
| Merged manifest release — component thiếu `exported` | **0 component thiếu** (parse XML, 18 component). |

Component `exported="true"`: `MainActivity` (launcher, đúng), `androidx.work SystemJobService`, `androidx.work DiagnosticsReceiver`, `androidx.profileinstaller ProfileInstallReceiver` — đều là component thư viện chuẩn, được bảo vệ bằng permission của hệ thống, không phải bề mặt tấn công do dự án tạo ra.

Merged manifest chứa `com.google.android.libraries.ads.mobile.sdk.common.AdActivity` (Next-Gen) và **không** có `com.google.android.gms.ads.AdActivity` (legacy).

`extractNativeLibs=false`, `minSdkVersion=24`, `targetSdkVersion=36`, `compileSdkVersion=36` trong APK release.

---

## 5. 16KB page-size alignment

### 5.1 APK release — PASS (2 bằng chứng độc lập)

**(a) Alignment trong file zip** — `zipalign -c -P 16 -v 4 app-release.apk` → **exit 0, "Verification successful"**, cả 9 file `.so` đều `(OK)`, tất cả đều `Stored` (không nén):

```
 2523136 lib/arm64-v8a/libapp.so (OK)
 8306688 lib/arm64-v8a/libdatastore_shared_counter.so (OK)
 8323072 lib/arm64-v8a/libflutter.so (OK)
```

**(b) Alignment segment ELF** (`llvm-readelf -l`, NDK 28.0.13004108) — đây mới là điều kiện thật sự khiến app chạy được trên thiết bị 16KB, và **không** suy ra được từ việc đã nâng NDK:

| Thư viện | LOAD `p_align` | Kết luận |
|---|---|---|
| `arm64-v8a/libapp.so` | `0x10000` (64 KB) | ≥ 16KB → OK |
| `arm64-v8a/libflutter.so` | `0x10000` (64 KB) | ≥ 16KB → OK |
| `arm64-v8a/libdatastore_shared_counter.so` | `0x4000` (16 KB) | = 16KB → OK |
| `x86_64/*` (cả 3 file) | như trên | OK |

`armeabi-v7a` là ABI 32-bit — yêu cầu 16KB **không áp dụng**, không kiểm.

### 5.2 AAB release — PARTIAL

- Đã kiểm ELF `p_align` của `base/lib/arm64-v8a/*.so` và `base/lib/x86_64/*.so` trong AAB: **giống hệt APK, tất cả ≥ 16KB → PASS**.
- **`bundletool` CHƯA CÀI trên máy build** (`which bundletool` = rỗng, không tìm thấy `bundletool*.jar`). Vì vậy **chưa xác minh được** thuộc tính `PAGE_ALIGNMENT_16K` trên APK do bundletool sinh ra từ AAB, đúng như yêu cầu ADDENDUM mục 8 của Gate 2. **Cần cài `bundletool` rồi chạy `bundletool build-apks --bundle=app-release.aab ...` để đóng hạng mục này** — QA không tự cài phần mềm hệ thống (thuộc quyền cần Product Owner duyệt).

---

## 6. Dependency tree

### 6.1 Firebase — PASS (đã sạch hoàn toàn)

| Kiểm tra | Kết quả |
|---|---|
| `flutter pub deps --style=compact \| grep -i firebase` | **0 kết quả** |
| `pubspec.lock` | **0 dòng** chứa firebase/cloud_firestore |
| Gradle `releaseRuntimeClasspath` (665 dòng) | **0 kết quả** firebase/firestore/`com.google.gms` |

### 6.2 GMA Next-Gen SDK — PASS, kèm phát hiện quan trọng

Chạy `./gradlew :app:dependencies --configuration releaseRuntimeClasspath` (bắt buộc đặt `JAVA_HOME` sang JBR 21 — `java` trên PATH là 1.8 và làm Gradle fail ngay):

| Cách chạy | `ads-mobile-sdk` (Next-Gen) | `play-services-ads` (Legacy) |
|---|---|---|
| **CÓ** `-Pdart-defines=<base64 "USE_NEXT_GEN_SDK=true">` | **có: 1.1.1** | không có |
| **KHÔNG** có flag | không có | **có: 25.3.0** |

**Cơ chế đã được xác minh trực tiếp trong source** `google_mobile_ads-9.0.0/android/build.gradle:29-73`: plugin decode property `dart-defines` (base64 CSV) → `useNextGenSdk` → chọn **cả** source set (`src/adsNextGenSdk/java` vs `src/playServices/java`) **lẫn** dependency Gradle. Điều này **đóng lại nghi vấn ở Gate 2 ADDENDUM mục 8**: flag `USE_NEXT_GEN_SDK` là **có thật** trong plugin chính thức `google_mobile_ads` 9.0.0 (khả năng (a)/(b) mà Team Lead nêu — không phải nhầm với package bên thứ ba).

**RỦI RO (Major, cần Team Lead/Product Owner ghi nhận, chưa cần sửa code)**: thiếu cờ thì build **âm thầm** rơi về Legacy SDK, không có warning nào. Mọi đường build không đi qua đúng lệnh `flutter build ... --dart-define USE_NEXT_GEN_SDK=true` (build từ Android Studio bằng Gradle trực tiếp, CI gọi `./gradlew assembleRelease`, IDE run configuration chưa khai báo dart-define) sẽ tạo ra artifact **khác** với artifact đã kiểm ở đây. Hiện repo **chưa có** file launch configuration nào khai báo cờ này (task 3C đã nêu, vẫn còn nguyên).

### 6.3 Next-Gen thực sự nằm trong artifact release — PASS

Không chỉ dựa vào build pass:

- `classes.dex` của APK release: **12 tham chiếu** `ads.mobile.sdk` / `ads/mobile/sdk`; **0 tham chiếu** `com/google/android/gms/ads/AdActivity` (legacy).
- Merged manifest release khai báo `com.google.android.libraries.ads.mobile.sdk.common.AdActivity`.
- UMP: `com.google.android.ump:user-messaging-platform:4.0.0` có trong `releaseRuntimeClasspath`.

---

## 7. Ad Unit publisher

### 7.1 Sample ID trong build release — PASS

| Vị trí | `3940256099942544` |
|---|---|
| `classes.dex` | 0 |
| `resources.arsc` | 0 |
| `AndroidManifest.xml` (binary) | 0 |
| `lib/arm64-v8a/libflutter.so` | 0 |
| `lib/arm64-v8a/libapp.so` | **1** |

Đã kiểm ngữ cảnh của hit duy nhất trong `libapp.so`: đó là chuỗi **`3940256099942544` đứng một mình**, tức hằng `AdUnitResolver.samplePublisherId` — chính là hằng dùng để **CHẶN** sample ID trong release (`_validateId` → `AdBlockReason.sampleIdInRelease`), nên nó **bắt buộc phải còn** trong binary release.

Quét toàn bộ APK theo pattern Ad Unit ID đầy đủ (`ca-app-pub-<16 số>[/~]<số>`) chỉ ra **duy nhất** `ca-app-pub-0000000000000000~0000000000` (placeholder mặc định của SDK). **Không có Ad Unit ID sample `ca-app-pub-3940256099942544/5224354917` nào trong APK release** — nhánh `!kReleaseMode` đã bị Dart AOT tree-shake. Đạt yêu cầu mục 6 của task.

### 7.2 MISMATCH AdMob App ID — VẪN CÒN, chưa ai sửa (CRITICAL)

Xác nhận lại trên **artifact release thật** (không phải chỉ đọc source), bằng `aapt2 dump xmltree` trên `app-release.apk`:

```
com.google.android.gms.ads.APPLICATION_ID = "ca-app-pub-3671223354020315~4990318161"   → publisher 3671223354020315
lib/config/app_config.dart:15  expectedAdMobPublisherId = "8286460050735630"
```

Hai giá trị **vẫn khác nhau**, đúng như Team Lead mô tả — không có ai âm thầm sửa. `android/app/src/main/AndroidManifest.xml:37` giữ nguyên.

**Hệ quả logic (đã xác minh bằng đọc code, không phải suy đoán)** — trong build release, luồng rewarded **không thể hoạt động với bất kỳ giá trị nào**:

- Nếu API trả Ad Unit ID thuộc publisher `8286460050735630` → `AdUnitResolver` chấp nhận, nhưng App ID trong manifest thuộc tài khoản AdMob khác → SDK không phục vụ được.
- Nếu API trả Ad Unit ID thuộc publisher `3671223354020315` (khớp App ID) → `_validateId` trả `AdBlockReason.publisherMismatch` → `BLOCKED_CONFIG`, **không bao giờ gọi `RewardedAd.load()`**.

Cần Product Owner quyết định giá trị đúng (đổi App ID trong manifest, hay đổi `expectedAdMobPublisherId`). **QA không sửa** — thuộc phạm vi cần Product Owner duyệt theo CLAUDE.md (không tự đổi AdMob App ID / Ad Unit ID).

---

## 8. Việc CHƯA làm được / cần kiểm thủ công

1. **`bundletool` chưa cài** → chưa xác minh `PAGE_ALIGNMENT_16K` trên AAB (mục 5.2).
2. **Chưa chạy trên thiết bị/emulator Android 16 (API 36) thật** — không có thiết bị/emulator trong phiên này. Test matrix Gate 2 mục E yêu cầu hạng mục này; toàn bộ kiểm chứng ở trên là tĩnh trên artifact.
3. **Nhánh release của `AdUnitResolver`** (mục 2.1) — không unit test được, phải kiểm trên build release thật.
4. **Luồng UMP/consent thật** (form hiển thị, `privacyOptionsRequired`) chỉ được giả lập ở tầng channel; chưa kiểm với UMP thật.
5. **Test matrix Gate 2 mục C (App Update)** — `AppUpdateGate`/`ForceUpdateScreen`/`OptionalUpdatePrompt` **chưa có widget test** trong task này (task #11 chỉ yêu cầu smoke test cho `RewardedAdSession` và `RemoteConfigRepository`). Đề nghị Team Lead cân nhắc bổ sung trước Gate 4.
6. **API thật chưa được gọi lần nào** — `https://api.huongnguyenads.com/api/v1/config` chưa từng được kiểm với server thật; test chỉ dùng adapter giả.

---

## 9. File QA đã tạo (không đụng `lib/`)

```
test/support/fake_gma_platform.dart
test/services/ads/ad_unit_resolver_test.dart
test/services/ads/rewarded_ad_session_happy_path_test.dart
test/services/ads/rewarded_ad_session_dismiss_without_reward_test.dart
test/services/ads/rewarded_ad_session_load_failure_test.dart
test/services/ads/rewarded_ad_session_consent_blocked_test.dart
test/services/remote_config/remote_config_models_test.dart
test/services/remote_config/remote_config_cache_test.dart
test/services/remote_config/remote_config_api_test.dart
.ai-team/reports/gate3-qa-verification-report.md
```

Working tree hiện có nhiều file `lib/`, `android/`, `pubspec.*` ở trạng thái modified — đó là **thay đổi chưa commit của task #6–#12**, không phải của QA. Task #11 **chỉ thêm mới** thư mục `test/` và báo cáo này; `dart format .` do QA chạy báo đúng 5 file changed và **cả 5 đều nằm trong `test/`**.
