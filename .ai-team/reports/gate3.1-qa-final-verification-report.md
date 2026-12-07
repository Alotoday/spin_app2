# Gate 3.1-B — QA final verification: bundletool 16KB + API thật + runtime Android 16 + Firebase/Next-Gen

- Task: #14 `[gate:3]` — qa-test-engineer (`qa-gate31`)
- Ngày: 2026-07-29 (giờ máy UTC+07:00)
- Token profile: `balanced`
- Artifact được kiểm (đã tự xác minh hash trước khi dùng, khớp báo cáo backend #13):
  - APK release `build/app/outputs/flutter-apk/app-release.apk` — SHA-256 `7bee6093af5c817beef4f6a4d8cba5b4ab19724f4397769d0e6182b8200db851`
  - AAB release `build/app/outputs/bundle/release/app-release.aab` — SHA-256 `2c32a7ebba52421d7bc081d229f40596c90922210ff937b9f08881e7b30c0472`
  - APK debug `build/app/outputs/flutter-apk/app-debug.apk` — **QA tự build** (task #13 chỉ build release; `flutter clean` đã xoá bản debug cũ)

---

## 0. PHÁT HIỆN QUAN TRỌNG NHẤT — đọc trước

**API production trả `ads.units = []` (RỖNG) ở `environment=release`.** Không có Rewarded ad unit nào.
Đã gọi thật 3 lần với 3 `installation_id` khác nhau → **kết quả giống hệt, tái lặp được**.

Hệ quả đã **xác minh bằng runtime thật** (không suy luận): cài chính APK release lên emulator
Android 16 → app chạy, gọi API, và phát ra **0 request quảng cáo**; nút hiển thị
"Quảng cáo không khả dụng". Đây đúng là hành vi `BLOCKED_CONFIG` mà `AdUnitResolver` thiết kế
(`missingUnit`), tức **client hành xử ĐÚNG**, nhưng **Rewarded ads KHÔNG thể phục vụ ở production**
cho tới khi server cấu hình Rewarded unit cho `environment=release`.

Đây là **cấu hình phía server**, không phải lỗi code. Blocker App ID ở Gate 3 đã hết, nhưng
điều kiện (2)(3) trong mục 5 báo cáo Gate 3 (*API release trả Rewarded unit hợp lệ thuộc publisher
`8286460050735630`*) **vẫn CHƯA thoả**.

---

## 1. PHẦN 1 — bundletool + 16KB AAB

| Mục | Kết quả | Bằng chứng |
|---|---|---|
| Tải bundletool | **PASS** | `bundletool-all-1.18.3.jar` (release chính thức mới nhất `google/bundletool`, tag `1.18.3`), lưu tại `tool/bin/`, SHA-256 `a099cfa1543f55593bc2ed16a70a7c67fe54b1747bb7301f37fdfd6d91028e29` |
| `bundletool validate` | **PASS** | exit code **0** (đo riêng, không qua pipe), stderr rỗng, không có warning |
| `build-apks` (split, mặc định) | **PASS** | exit **0** → `app-release-split.apks` 81.908.057 byte |
| `build-apks --mode=universal` | **PASS** | exit **0** → `app-release-universal.apks` 64.882.468 byte |
| zipalign 16KB trên APK do **bundletool** sinh | **PASS** | `zipalign -c -P 16 -v 4` = exit 0 "Verification successful" trên `base-arm64_v8a.apk`, `base-x86_64.apk`, `base-armeabi_v7a.apk`, `base-master.apk`, `universal.apk` |
| Offset thực tế của `.so` | **PASS** | mọi entry `.so` đều `(OK)` và nằm ở offset chia hết 16384 (vd `16384`, `5799936`, `5816320`) |
| ELF `p_align` (NDK 28 `llvm-readelf -l`) | **PASS** | arm64-v8a + x86_64: `libapp.so`=**0x10000**, `libflutter.so`=**0x10000**, `libdatastore_shared_counter.so`=**0x4000** → đều ≥ 16KB |

**Mức bằng chứng — nói rõ để không tự nâng kết luận:** bundletool **không có** lệnh nào in ra verdict
`PAGE_ALIGNMENT_16K` (đã chạy `bundletool help` để xác nhận, không có subcommand tương ứng).
Vì vậy kết luận 16KB **không** đến từ một nhãn chính thức của bundletool, mà từ **đo trực tiếp trên
chính các APK mà bundletool sinh ra từ AAB** — tức đúng những APK Google Play sẽ phân phối. Đây là
bằng chứng **mạnh hơn** cách làm ở Gate 3 (Gate 3 chỉ đọc ELF bên trong AAB, chưa qua bước tách APK).

**Bằng chứng runtime bổ sung (mạnh nhất, mục 3):** emulator có `getconf PAGE_SIZE` = **16384**, và cả
APK debug lẫn **APK release** đều cài + chạy được, **0 lỗi** `dlopen failed` / `bad ELF` / `not 16 KB aligned`.

---

## 2. PHẦN 2 — Gọi API thật `https://api.huongnguyenads.com`

Đã gọi thật bằng `curl`. Base URL đúng theo `docs/openapi.yaml`. Không dùng domain nào khác.

### 2.1 Health

| Endpoint | HTTP | Body |
|---|---|---|
| `GET /health/live` | **200** | `{"status":"ok"}` |
| `GET /health/ready` | **200** | `{"status":"ok","checks":{"database":"ok"}}` |

### 2.2 `POST /api/v1/config` — request (đúng schema `ConfigRequest`)

```json
{"app_code":"luckyround","platform":"android","application_identifier":"com.alotoday.luckyround",
 "environment":"<debug|release>","build_number":"2","version_name":"1.0.1",
 "installation_id":"22cb3854-1cce-4d22-9c50-f0bd9768e62a","locale":"vi","integrity_token":null}
```

### 2.3 Response nguyên văn — `environment=debug` (HTTP **200**)

```json
{"success":true,"schema_version":"1.0","config_version":1,"server_time":1785261935,"cache_ttl_sec":21600,
"app_update":{"decision":"off","store_url":null,"latest_version_name":null,"message":null},
"ads":{"enabled":true,"access":{"status":"not_required","reason_code":null},
"units":{"rewarded":{"ad_unit_id":"ca-app-pub-3940256099942544/5224354917","first_delay_sec":0,
"cooldown_sec":0,"daily_cap":null,"session_cap":null,"max_retry":0,"retry_delay_sec":0,
"require_user_action":true}}}}
```

### 2.4 Response nguyên văn — `environment=release` (HTTP **200**)

```json
{"success":true,"schema_version":"1.0","config_version":1,"server_time":1785261936,"cache_ttl_sec":21600,
"app_update":{"decision":"off","store_url":null,"latest_version_name":null,"message":null},
"ads":{"enabled":true,"access":{"status":"not_required","reason_code":null},"units":[]}}
```

### 2.5 Đối chiếu từng field với schema

| Field | debug | release | Nhận xét |
|---|---|---|---|
| `success` | `true` | `true` | PASS |
| `schema_version` | `"1.0"` | `"1.0"` | PASS — major = 1, client chấp nhận |
| `config_version` | `1` | `1` | PASS |
| `cache_ttl_sec` | `21600` | `21600` | PASS — nằm trong clamp 60..86400 |
| `server_time` | có | có | PASS |
| `app_update.decision` | `"off"` | `"off"` | Hợp lệ enum. **Chỉ quan sát được nhánh `off`** |
| `app_update.store_url` / `latest_version_name` / `message` | `null` | `null` | Nhất quán với `decision=off` |
| `ads.enabled` | `true` | `true` | PASS |
| `ads.access.status` | `not_required` | `not_required` | Hợp lệ enum; `allowsServing`=true |
| `ads.units.rewarded` | **có** | **KHÔNG có** | **release = mảng rỗng** |
| `ads.units.rewarded.ad_unit_id` | `ca-app-pub-3940256099942544/5224354917` | — | Đây là **Google Sample rewarded unit**, publisher `3940256099942544` |
| Kill switch | — | — | **Không có field riêng** trong schema; vai trò kill switch do `ads.enabled` + `ads.access.status` đảm nhiệm |

### 2.6 Hai bất thường cần Product Owner biết

**(a) `units` sai KIỂU ở release.** `openapi.yaml` khai báo `ads.units` là **object**
(`additionalProperties: AdUnit`). Server trả **array rỗng `[]`** ở `environment=release`
(nhưng trả object đúng ở `debug`). Đây là **lệch contract phía server** (nhiều framework
serialize map rỗng thành `[]`).

Client **KHÔNG crash**: `_asMap()` trong `remote_config_models.dart:242` trả `null` khi gặp `List`,
rồi `?? const {}` → `units` rỗng → `rewarded` = `null`. **Đã chứng minh bằng test thật**, không đọc suông:
thêm `test/services/remote_config/real_server_payload_test.dart` nạp **đúng 2 payload nguyên văn** ở
trên → cả 2 test PASS (release: không ném lỗi, `units` rỗng, `rewarded == null`).

**(b) Debug environment trả Google Sample Ad Unit ID.** Không nguy hiểm (đúng mục đích test),
nhưng nghĩa là **server** cũng đang cấp sample ID chứ không chỉ client tự thay ở debug.

### 2.7 Xác nhận hành vi client khi `units` rỗng (đọc source, không đoán)

`lib/services/ads/ad_unit_resolver.dart:67-70`:

```dart
final unit = config.ads.rewarded;
if (unit == null || unit.adUnitId.isEmpty) {
  return const AdUnitBlocked(AdBlockReason.missingUnit);
}
```

→ Ở release, `rewarded == null` → `AdUnitBlocked(missingUnit)` → `RewardedAdSession.prepareOnce()`
gọi `_markUnavailable()` và **KHÔNG bao giờ gọi `RewardedAd.load()`**. **Đã xác nhận bằng runtime
thật ở mục 3.9 (0 request quảng cáo trong build release).**

---

## 3. PHẦN 3 — Runtime test trên emulator Android 16 thật

**Thiết bị:** `emulator-5554`, AVD `Pixel_9_API_36_16K`, `ro.build.version.sdk`=**36**,
`ro.build.version.release`=**16**, abi `x86_64`, **`getconf PAGE_SIZE` = 16384 (16KB thật)**.

**Build dùng để test tương tác:** APK **debug** (Google sample ad unit) — đúng chỉ đạo an toàn.
APK **release** chỉ dùng để kiểm cấu hình/hành vi block, **không tạo impression nào**.

### 3.1 Bảng kết quả từng mục Product Owner yêu cầu

| # | Mục | Kết quả | Bằng chứng |
|---|---|---|---|
| 1 | Cold start không treo splash | **PASS** | `am start -W`: `LaunchState: COLD`, `TotalTime: 5326ms` (debug), `6320ms` (release); màn Home render đầy đủ; 0 `FATAL EXCEPTION` |
| 2 | Gọi API thành công thật | **PASS** | `FlutterSharedPreferences.xml` chứa `REMOTE_CONFIG_JSON` = **đúng response server**, `server_time:1785262135` (mới, khớp thời điểm chạy), `REMOTE_CONFIG_TRUSTED=true`, `REMOTE_CONFIG_FETCHED_AT`/`EXPIRES_AT` chênh nhau đúng 21600s |
| 3 | Tắt mạng → last-known-good cache | **PASS** | `svc wifi disable` + `svc data disable` (xác nhận `ping` = *Network is unreachable*) → cold start OK, 0 crash, `REMOTE_CONFIG_FETCHED_AT` **không đổi** (`1785262593514` trước = sau) → response lỗi **không ghi đè** cache tốt; `REMOTE_CONFIG_TRUSTED` vẫn `true` |
| 4 | UMP consent | **PASS một phần** | UMP **chạy thật**: ghi `IABTCF_gdprApplies:0`, `UMP_consentModeValues:3333`, `IABTCF_CmpSdkID:300`. Vùng test không thuộc EEA → **không có form nào phải hiện**, `canRequestAds`=true (ad load thành công sau đó). **KHÔNG KIỂM ĐƯỢC** nhánh EEA/form thật (cần `ConsentDebugSettings` + test device hashed ID + geography override) |
| 5 | Privacy choices hiển thị đúng điều kiện | **PASS** (nhánh not-required) | `PrivacyOptionsEntry` (`point_screen.dart:271`) ẩn khi `!result.privacyOptionsRequired`; UMP trả not-required → entry **không hiện** trên PointScreen — đúng thiết kế. **KHÔNG KIỂM ĐƯỢC** nhánh `required` |
| 6 | App update off / optional / force | **PASS** chỉ nhánh `off`; **KHÔNG KIỂM ĐƯỢC** optional/force | API thật trả `decision:"off"` ở **cả** debug và release → app không hiện UI update (đúng). Không giả lập optional/force vì **không được sửa code để ép trạng thái** và server không có nhánh khác để quan sát |
| 7 | Back button bị nuốt trong force update | **KHÔNG KIỂM ĐƯỢC** | Phụ thuộc mục 6 — không bao giờ vào được trạng thái `force` với config thật |
| 8 | Rewarded load đúng 1 lần/phiên | **PASS** | Trong toàn phiên chỉ có **đúng 1** request `https://googleads.g.doubleclick.net/mads/gma?...`, và request đó chứa ad unit `5224354917` |
| 9 | Không load lại sau load-fail | **PASS** | Phiên offline: **1** request duy nhất, thất bại; chờ thêm 25s → vẫn **1** (không retry/backoff) |
| 10 | Không load lại sau dismiss / earned | **PASS** | Sau khi xem xong + đóng ad: **0** request `mads/gma` mới; nút chuyển "Quảng cáo không khả dụng" (phase `consumed`) |
| 11 | Không load lại sau show-fail | **KHÔNG KIỂM ĐƯỢC trực tiếp** | Không ép được `onAdFailedToShowFullScreenContent` trên thiết bị thật. Gián tiếp: cùng đi tới `_markConsumed()` như nhánh dismiss (`rewarded_ad_session.dart:120-127`) và đã có unit test riêng từ Gate 3 |
| 12 | Background/resume không reset phiên | **PASS** | `keyevent 3` → mở lại: **PID không đổi** (15355), **0** request mới, nút vẫn `consumed` |
| 13 | Rebuild widget / đổi route không reset phiên | **PASS** | Đóng bottom sheet → vào màn category → back → mở lại PointScreen: PID 15355, **0** request mới, nút vẫn `consumed` |
| 14 | Kill app thật → phiên mới, load lại đúng 1 lần | **PASS** | `am force-stop` → mở lại: PID mới **16260**, `LaunchState: COLD`, đúng **1** request `mads/gma` |
| 15 | Double-tap không gọi show 2 lần | **PASS** | Xem mục 3.2 — quan sát bất ngờ nhưng kết luận vẫn PASS |
| 16 | Reward cộng đúng 1 lần | **PASS** | `USER_POINT` **3 → 4** sau đúng 1 lượt xem; sau dismiss vẫn **4** (không cộng trùng) |

### 3.2 Chi tiết mục double-tap — ghi đúng những gì quan sát được

Lần đầu gửi 2 tap liên tiếp vào nút "Xem quảng cáo…": **không có gì xảy ra**, không ad, không dialog.
Ban đầu tưởng nút hỏng. Đã làm **control test** (tap nút "Đóng" → sheet đóng đúng) để chứng minh
`input tap` hoạt động, rồi truy nguyên: tap thứ nhất **mở dialog xác nhận** (`DialogWatchAdWidget`,
kích thước 320dp ≈ 840px, canh giữa màn 2424px → chiếm y≈792..1632); tap thứ hai ở y=1879 rơi
**ngoài** dialog → chạm barrier → dismiss dialog với `null` → `confirmed != true` → **không show ad**.

Kết luận: **không có double-show**, và đây là hành vi an toàn. Với single tap đúng luồng, dialog hiện
và nút nền bị làm mờ (`_handlingTap` → `onTap: null`) — đúng thiết kế chống double-tap.

### 3.3 Rewarded ad thật (build debug) — bằng chứng Next-Gen SDK

Khi ad hiển thị, `topResumedActivity` =
**`com.alotoday.luckyround/com.google.android.libraries.ads.mobile.sdk.common.AdActivity`**
→ đây là AdActivity của **Next-Gen GMA SDK**, **không phải** legacy `com.google.android.gms.ads.AdActivity`.
Đây là bằng chứng runtime mạnh nhất cho mục "google_mobile_ads 9.0.0 Next-Gen".
User-Agent trong log: `afma-sdk-a-v1.1.1` (khớp `ads-mobile-sdk:1.1.1`).

Ad hiển thị có nhãn **"Test Ad"** ở đầu màn hình → đúng là test inventory của Google.
**Chỉ xem đúng 1 lần duy nhất**, không lặp lại, không click "Install" — không có rủi ro invalid traffic.

### 3.4 Chạy APK **release** trên Android 16 (không tạo impression)

| Mục | Kết quả |
|---|---|
| Cài + cold start | **PASS** — `LaunchState: COLD`, `TotalTime: 6320ms`, PID 22051, **0** `FATAL EXCEPTION` |
| Lỗi nạp native lib (16KB) | **0** (`dlopen failed` / `bad ELF` / `not 16 KB aligned` đều = 0) |
| Request quảng cáo | **0** request `mads/gma` |
| Ad unit ID thật xuất hiện trong log | **0** (regex `ca-app-pub-\d{16}/\d{10}` không khớp gì) |
| UI | Nút = **"Quảng cáo không khả dụng"**, điểm khởi tạo = **3** (`initPoint` local seed đúng) |
| `run-as` | **Bị từ chối**: *package not debuggable* → xác nhận APK release **không** bật debuggable (điểm tốt về bảo mật) |

→ Nhánh `kReleaseMode` của `AdUnitResolver` — thứ mà Gate 3 ghi là **không unit-test được** — nay đã
được **kiểm chứng bằng runtime thật**: config thiếu Rewarded unit ⇒ `BLOCKED_CONFIG` ⇒ **không hề có
lệnh load quảng cáo nào được phát đi**.

---

## 4. PHẦN 4 — Tái xác minh Firebase + Next-Gen trên artifact MỚI

Tất cả chạy lại trên artifact mới, **không dẫn lại bằng chứng Gate 3**.

| Hạng mục | APK release (SHA `7bee60…`) | AAB release |
|---|---|---|
| `Lcom/google/firebase` (class descriptor thật) | **0** | **0** |
| `io/flutter/plugins/firebase` | **0** | **0** |
| `google-services.json` trong artifact | **0 file** | **0 file** |
| `ads/mobile/sdk` (Next-Gen) | **22** | **22** |
| `libraries/ads/mobile/sdk/common/AdActivity` | **1** | — |
| `gms/ads/AdActivity` (legacy) | **0** | **0** |
| `com/google/android/gms/ads/MobileAds` (legacy) | **0** | — |

**Đã tái lập độc lập cảnh báo false-positive của backend và xác nhận backend ĐÚNG:** grep thô
`firebase` (không phân biệt hoa thường) trên `classes.dex` cho **44** match, nhưng liệt kê chuỗi
distinct cho thấy toàn bộ là chuỗi reflection bên trong GMA SDK (`FirebaseAnalyticsAdapter`,
`FirebaseAnalyticsAdEventListener`, `com.google.firebase.analytics.FirebaseAnalytics$ConsentType`
ở **dạng tên có dấu chấm**). Số **class descriptor thật** (`Lcom/google/firebase`) = **0**.
→ **Không phải Firebase còn sót.**

*Lưu ý phương pháp:* phải dùng `grep -a` (binary-as-text) mới đếm được. Lần chạy đầu tiên không có
`-a` cho ra "1" vì grep chỉ in *"Binary file matches"* — kết quả sai đó **đã bị loại bỏ**, không dùng.

**Dependency tree (Gradle, `releaseRuntimeClasspath`, 680 dòng):**

| Mục | Kết quả |
|---|---|
| `firebase` | **0** |
| `google-services` | **0** |
| `com.google.android.libraries.ads.mobile.sdk:ads-mobile-sdk` | **1.1.1** (có) |
| `com.google.android.gms:play-services-ads` (legacy) | **không có** |
| `com.google.android.ump:user-messaging-platform` | **4.0.0** |

*(`play-services-ads-identifier:18.0.0` có mặt — đây là thư viện Advertising ID, không phải SDK ads legacy.)*

**Cảnh báo quy trình quan trọng:** lần chạy Gradle đầu tiên của tôi **FAIL** (*"Dependency requires at
least JVM runtime version 11. This build uses a Java 8 JVM"* — `java` trên PATH là 1.8.0_501) nhưng
vẫn in ra "0 firebase". **Kết quả đó vô nghĩa và tôi đã loại bỏ**, chạy lại với `JAVA_HOME` = JBR 21
và `-Pdart-defines=$(base64 "USE_NEXT_GEN_SDK=true")` mới lấy được cây phụ thuộc thật (BUILD SUCCESSFUL).
Ghi lại để người tái kiểm không mắc bẫy tương tự.

**`flutter pub deps`** = 0 kết quả `firebase`; **`pubspec.lock`** = 0 kết quả.

**App ID trong APK release** (tự kiểm lại độc lập bằng `aapt2 dump xmltree`):
`ca-app-pub-8286460050735630~1889653319` — **ĐÚNG** giá trị Product Owner chốt.

---

## 5. Lệnh đã chạy & kết quả (chỉ liệt kê thứ thực sự đã chạy)

| Lệnh | Kết quả |
|---|---|
| `bundletool validate` | exit **0** |
| `bundletool build-apks` (split + universal) | exit **0** / exit **0** |
| `zipalign -c -P 16 -v 4` × 5 APK | exit **0** toàn bộ |
| `llvm-readelf -l` × 6 `.so` | p_align ≥ 16KB toàn bộ |
| `curl` health ×2, `POST /api/v1/config` ×4 | HTTP **200** toàn bộ |
| `flutter build apk --debug --dart-define USE_NEXT_GEN_SDK=true` | **PASS** (61.5s) |
| `flutter test` (toàn bộ) | **PASS — 39/39** (37 cũ + 2 test mới của tôi) |
| `flutter analyze` | **42 issues, 0 error** — **đúng baseline**, test mới không thêm issue |
| `adb install` debug + release, `am start -W`, `logcat`, `dumpsys` | thực hiện thật, xem mục 3 |
| `./gradlew :app:dependencies --configuration releaseRuntimeClasspath` | **BUILD SUCCESSFUL** (sau khi sửa JDK) |

**KHÔNG chạy** build release lại (không cần, dùng đúng artifact task #13), **không** commit/push,
**không** sửa business logic.

## 6. File QA đã thay đổi

| File | Nội dung |
|---|---|
| `test/services/remote_config/real_server_payload_test.dart` | **Mới** — 2 test nạp **payload nguyên văn từ server thật**, khoá lại hành vi `units: []` không làm hỏng parser và `rewarded == null` |
| `tool/bin/bundletool-all-1.18.3.jar` | **Mới** — binary 32MB. **KHÔNG được commit vào Git**; đề nghị thêm `tool/bin/` vào `.gitignore` |

Không sửa file nào trong `lib/` hay `android/`.

## 7. Hạn chế & rủi ro còn lại

1. **Rewarded ads không phục vụ được ở production** — server chưa cấp Rewarded unit cho
   `environment=release` (mục 0). **Cần Product Owner xử lý phía server**, sau đó phải test lại.
2. **`ads.units` sai kiểu (`[]` thay vì `{}`)** ở release — client chịu được, nhưng nên sửa server
   cho đúng `openapi.yaml` để tránh phụ thuộc vào sự khoan dung của parser.
3. **Không kiểm được**: nhánh App Update `optional`/`force`, back button trong force update,
   UMP consent form thật (EEA), Privacy choices khi `required`, nhánh show-fail.
   Tất cả cần điều kiện mà config/thiết bị hiện tại không tạo ra được, và **không được sửa code để ép**.
4. **Môi trường emulator không ổn định — ảnh hưởng tới cách đọc bằng chứng:**
   - RAM chỉ 2GB → `lowmemorykiller` đã giết hàng loạt process (kể cả `com.google.android.gms`) trong
     lần cold start đầu tiên. Đã dọn bộ nhớ và **chạy lại từ đầu**; chỉ dùng số liệu của lần chạy sạch.
   - **Có ứng dụng khác (`com.phamsang.taxus`) tự lên foreground và nhận input trong lúc tôi test** —
     nhiều khả năng emulator đang bị một tiến trình/agent khác dùng đồng thời. Một ảnh chụp màn hình
     đã bị nhiễm vì lý do này (đã phát hiện, loại bỏ, và từ đó **luôn kiểm `topResumedActivity` là app
     của mình trước khi tap**). Các số đo dựa trên logcat/PID/SharedPreferences **không bị ảnh hưởng**,
     nhưng nếu cần tái kiểm thì nên dùng emulator riêng.
5. Chưa test trên thiết bị vật lý thật, chưa test ABI arm64 thật (emulator là x86_64).
6. `android/build/` vẫn untracked và `.gitignore` root chỉ có `/build/` — cảnh báo cũ chưa xử lý.
7. iOS ngoài phạm vi (`DEFERRED_IOS`).

## 8. Kết luận

Đã hoàn thành **cả 4 phần** của task #14 bằng lệnh chạy thật.

- **PHẦN 1 (16KB/bundletool): PASS**, có nêu rõ mức bằng chứng (không có nhãn chính thức từ bundletool).
- **PHẦN 2 (API thật): ĐÃ GỌI THẬT**, HTTP 200 cả 2 environment — nhưng **phát hiện release không có Rewarded unit**.
- **PHẦN 3 (runtime Android 16): 12 PASS, 4 KHÔNG-KIỂM-ĐƯỢC**, 0 FAIL.
- **PHẦN 4 (Firebase/Next-Gen): PASS** trên artifact mới, tái lập độc lập cảnh báo false-positive.

**Không tuyên bố "production ready".** Blocker App ID đã được giải quyết, nhưng điều kiện
"Rewarded ads phục vụ được ở production" **chưa thoả** vì lý do cấu hình server ở mục 0.
Quyết định release thuộc về Product Owner.
