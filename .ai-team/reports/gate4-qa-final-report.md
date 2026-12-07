<!-- ai-team-framework: Gate 4 QA final report (task G4-2) -->
# Gate 4 — QA Test Matrix đầy đủ (G4-2)

- Dự án: spin_app2 (lucky_round), branch `production`, HEAD `59c7235` (working tree, chưa commit)
- Ngày chạy: 2026-07-29, 02:00–02:40 (+07)
- Agent: `qa-gate4` (qa-test-engineer)
- Token profile: `balanced` (mặc định, `.ai-team/token-profile.json` chưa tồn tại)
- Log đầy đủ: `.ai-team/reports/gate4-build-release-full.log`, `.ai-team/reports/gate4-build-aab-retry.log`

## 0. Tóm tắt

| Nhóm | PASS | FAIL | KHÔNG KIỂM ĐƯỢC |
|---|---|---|---|
| Baseline (format/analyze/test/build) | 6 | 0 | 0 |
| API thật | 12 | 0 | 0 |
| UMP / Consent | 5 | 0 | 3 |
| App Update (force/optional) | 7 | 0 | 0 |
| Android 16 / 16KB / large-screen | 6 | 0 | 2 |
| AdMob policy audit | — | 0 POLICY_BLOCKER | — |

**Không có lỗi Critical/Major nào được phát hiện trong mã nguồn ở vòng Gate 4 này.**
Blocker duy nhất vẫn là **OWNER_ACTION**: API release trả `ads.units = []`.

**Thay đổi QA đã thực hiện**: chỉ thêm/sửa file test (13 test mới) + chạy `dart format` trên `test/`.
**Không sửa bất kỳ dòng business logic nào** — không phát hiện lỗi code nào cần sửa.

---

## 1. Baseline — xác nhận lại đúng như Gate 3.1

| Lệnh | Kết quả |
|---|---|
| `dart format test/` | PASS — 2 file được format lại (`real_server_payload_test.dart` tồn từ Gate 3.1, `remote_config_api_real_socket_test.dart` mới) |
| `flutter analyze` | PASS — **42 issues, 0 error, 0 warning** (đếm bằng `grep -cE "^\s+(error\|warning) -"` = 0). Đúng baseline Gate 3.1. |
| `flutter test` | PASS — **52/52** (Gate 3.1 là 39/39; +13 test QA mới thêm ở vòng này) |
| `flutter build apk --debug` | PASS (lần 2) — xem mục 6.1 về lần 1 thất bại do môi trường |
| `flutter build apk --release` | PASS — 61.8 MB |
| `flutter build appbundle --release` | PASS (lần 2) — 55.7 MB, xem mục 6.1 |

---

## 2. API production — gọi thật, không giả lập

Endpoint thật `POST https://api.huongnguyenads.com/api/v1/config`, mỗi lần một `installation_id` khác nhau.

### 2.1 Thay đổi `build_number` — server có đổi `app_update.decision` không?

| # | environment | build_number | version_name | HTTP | `app_update.decision` | `ads.units` |
|---|---|---|---|---|---|---|
| A1 | release | `1` | 0.0.1 | 200 | `off` | `[]` |
| A2 | release | `2` (hiện tại) | 1.0.1 | 200 | `off` | `[]` |
| A3 | release | `999` | 9.9.9 | 200 | `off` | `[]` |
| A4 | release | `0` | 0.0.0 | 200 | `off` | `[]` |

**Kết luận (đã xác nhận, không phải giả thuyết)**: với dữ liệu cấu hình hiện tại, server **KHÔNG** thay đổi `app_update.decision` theo `build_number` — luôn trả `off` kể cả build cực cũ (`1`/`0`) lẫn build tương lai (`999`). Đây là trạng thái cấu hình phía Admin (tính năng đang tắt), **không phải lỗi client**: client cố tình không tự so version mà chỉ đọc `decision` (đúng thiết kế Gate 2).

Hệ quả kiểm thử: **không thể** kích hoạt nhánh `optional`/`force` bằng đường API thật. Nhánh này đã được phủ bằng widget test thay thế — xem mục 4.

### 2.2 Nhánh lỗi — gọi thật

| # | Kịch bản | HTTP thật | Body thật | Client map thành | Cache ads |
|---|---|---|---|---|---|
| B1 | `environment=debug` | 200 | `units` là **object** chứa `rewarded` = `ca-app-pub-3940256099942544/5224354917` (Google sample) | hợp lệ | giữ |
| B2 | `app_code` sai | 404 | `{"error":{"code":"app_not_found"}}` | `appNotFound` | **vô hiệu hoá** (đúng) |
| B3 | `application_identifier` sai | 404 | `{"error":{"code":"app_not_found"}}` | `appNotFound` | **vô hiệu hoá** (đúng) |
| B4 | thừa field `bogus_field` | 422 | `{"message":"Unexpected fields: bogus_field",...}` | `validation` | giữ (đúng) |
| B5 | thiếu `build_number` | 422 | `{"message":"The build number field is required.",...}` | `validation` | giữ (đúng) |
| B6 | `environment=prod` (enum sai) | 422 | `{"message":"The selected environment is invalid.",...}` | `validation` | giữ (đúng) |

Xác nhận `ConfigRequestPayload` gửi đúng contract: B4 chứng minh server thật sự bật `additionalProperties: false`, và client hiện **không** gửi field thừa (test `payload không gửi field thừa...` PASS).

### 2.3 Timeout / offline / DNS — đo thật trên socket thật

Phương pháp (ghi rõ theo yêu cầu): **không** dùng adapter giả cho nhóm này. Dùng `Dio` với adapter mặc định, mở socket thật.

| # | Kịch bản | Phương pháp | Kết quả |
|---|---|---|---|
| C1 | Timeout trên **chính endpoint production** | `RemoteConfigApi` thật trỏ `AppConfig.baseUrl`, `connect/send/receiveTimeout = 1ms` | `kind=network`, `invalidatesAdsCache=false` — **PASS**. Chạy một lần dạng probe rồi xoá file probe (không để lại test phụ thuộc internet trong suite). |
| C2 | Connect timeout | host không định tuyến `10.255.255.1:81`, timeout 300ms | `network`, giữ cache — PASS |
| C3 | Lỗi DNS (mô phỏng offline) | `https://config.huongnguyenads.invalid` (`.invalid` luôn NXDOMAIN theo RFC 2606) | `network`, giữ cache — PASS |
| C4 | Connection refused | `127.0.0.1:1` | `network`, giữ cache — PASS |

C2–C4 đã được đưa vào suite cố định: `test/services/remote_config/remote_config_api_real_socket_test.dart` (3 test, deterministic, **không cần internet**).

**Lý do bổ sung**: suite cũ chỉ mô phỏng timeout bằng `DioException` ném từ `FakeAdapter` — tức là kiểm chính cái mình tự dựng, không chứng minh tầng HTTP thật quy lỗi đúng. 3 test mới bịt khoảng trống đó.

### 2.4 Malformed response

Chạy lại nhóm test có sẵn từ Gate 3.1 — PASS:
- `real_server_payload_test.dart`: payload **nguyên văn** server thật ở cả `debug` (`units` object) và `release` (`units` = `[]`) đều parse được, `rewarded = null` ở release, không ném lỗi.
- `remote_config_models_test.dart`: `cache_ttl_sec <= 0`, enum lạ, chuỗi rỗng, `ads` rỗng → chuẩn hoá fail-safe, không ném.
- `remote_config_api_test.dart`: body 200 không phải JSON object → `malformed`.

### 2.5 Kill-switch

Đối chiếu lại `docs/openapi.yaml` (schema `Ads`, dòng 152–164): **không có field kill-switch riêng biệt**. Vai trò đó do `ads.enabled` (boolean) + `ads.access.status` (`trusted|limited|blocked|unknown|not_required`) đảm nhiệm. Kết luận của Gate 3.1 được **xác nhận lại**, không thay đổi.

Trạng thái thật hiện tại ở release: `ads.enabled=true`, `access.status=not_required` → không bị kill-switch chặn; ads không chạy được **chỉ vì thiếu unit**.

---

## 3. UMP / Consent — test thật nhánh EEA

Dùng đúng cơ chế chính thức của SDK (`ConsentDebugSettings(debugGeography: debugGeographyEea)` chỉ ở `kDebugMode`, do Team Lead thêm ở G4-1), APK **debug** trên emulator `Pixel_9_API_36_16K` (API 36, `PAGE_SIZE=16384`).

Bằng chứng đọc thẳng từ SharedPreferences của app trên máy thật:

`/data/data/com.alotoday.luckyround/shared_prefs/__GOOGLE_FUNDING_CHOICE_SDK_INTERNAL__.xml`:
```
<string name="privacy_options_requirement_status">REQUIRED</string>
<boolean name="is_pub_misconfigured" value="false" />
<int name="consent_status" value="2" />
```
`/data/data/com.alotoday.luckyround/shared_prefs/com.alotoday.luckyround_preferences.xml`:
```
<int name="IABTCF_gdprApplies" value="1" />
<int name="IABTCF_CmpSdkID" value="300" />
<string name="UMP_consentModeValues">0000</string>
```

| # | Mục | Kết quả |
|---|---|---|
| D1 | Debug geography EEA có hiệu lực | **PASS** — `IABTCF_gdprApplies=1`. Gate 3.1 trước đó là `0`, nên đây là lần đầu nhánh EEA thật sự được kích hoạt. |
| D2 | Consent được yêu cầu | **PASS** — `consent_status=2` (REQUIRED) |
| D3 | Publisher cấu hình đúng phía AdMob | **PASS** — `is_pub_misconfigured=false` |
| D4 | **Consent form thật hiện lên** | **PASS** — form TCF thật hiển thị: "LuckyRound asks for your consent to use your personal data…", 3 lựa chọn `Consent` / `Do not consent` / `Manage options`, "210 partners". Ảnh: `scratchpad/s1_after_launch.png`. `mCurrentFocus` xác nhận cửa sổ thuộc `com.alotoday.luckyround` tại thời điểm chụp. |
| D5 | `privacy_options_requirement_status = REQUIRED` | **PASS** — điều kiện để entry point "Privacy choices" phải xuất hiện |
| D6 | Entry point "Privacy choices" hiện đúng điều kiện | **KHÔNG KIỂM ĐƯỢC bằng UI** (xem 6.2). Đã xác minh ở tầng mã: `lib/features/user_point/screens/point_screen.dart:265-289` — `FutureBuilder` trên `ConsentGateway.instance.ensureReady()`, trả `SizedBox.shrink()` khi `!result.privacyOptionsRequired`, ngược lại hiện `TextButton` gọi `showPrivacyOptionsForm()`. Logic đúng; chưa quan sát được trên màn hình. |
| D7 | Bấm "Consent" → `canRequestAds=true` → rewarded load | **KHÔNG KIỂM ĐƯỢC** (6.2) |
| D8 | Bấm "Do not consent" → không gửi request quảng cáo | **KHÔNG KIỂM ĐƯỢC** (6.2) |

Lưu ý mức bằng chứng cho D4: đây là bằng chứng **mạnh** (form thật của Google, không phải mô phỏng), nhưng dừng ở mức "form đã hiện đúng điều kiện" — hệ quả sau khi người dùng chọn thì chưa đo được.

---

## 4. App Update — nhánh `force`/`optional` (khoảng trống của Gate 3.1 đã được lấp)

Gate 3.1 ghi "không kiểm được" cho nhánh này vì API luôn trả `off`; mục 2.1 ở trên xác nhận điều đó vẫn đúng kể cả khi đổi `build_number`. Vì không thể ép server, nhánh này được phủ bằng **widget test dựng gate thật**, bơm snapshot qua đúng kênh production (`RemoteConfigRepository.instance.snapshot`) — không mock, không sửa logic.

File mới: `test/features/app_update/app_update_gate_test.dart` (10 test, tất cả PASS).

| # | Mục | Kết quả |
|---|---|---|
| E1 | `decision=off` → không dựng UI cập nhật | PASS |
| E2 | `decision=none` → không dựng UI cập nhật | PASS |
| E3 | `decision=force` → **thay hẳn cây app**, màn hình chính biến mất, hiện `title`/`body` do server cấp | PASS |
| E4 | `force` → **nút back bị nuốt**: `didPopRoute()` trả `true`, và sau khi phát sự kiện back thật qua `tester.binding.handlePopRoute()` màn chặn vẫn còn, màn chính vẫn không xuất hiện | PASS |
| E5 | `force` → không có nút đóng/bỏ qua (đúng 1 `ElevatedButton`, 0 `TextButton`) | PASS |
| E6 | `decision=optional` → prompt đè lên màn chính, màn chính vẫn dùng được | PASS |
| E7 | `optional` chỉ nhắc **một lần mỗi phiên** (dựng gate lần 2 trong cùng process không hiện lại) | PASS |

---

## 5. Android 16 / API 36 / 16KB / large-screen

| # | Mục | Kết quả |
|---|---|---|
| F1 | `targetSdkVersion=36`, `compileSdkVersion=36`, platform build 16 | **PASS** — đọc từ chính artifact bằng `aapt2 dump badging` |
| F2 | 16KB page alignment (zip) | **PASS** — `zipalign -c -P 16 -v 4` → "Verification successful" trên `app-release.apk` mới |
| F3 | 16KB page alignment (ELF) | **PASS** — `llvm-readelf -l` trên `lib/arm64-v8a/`: `libapp.so` `p_align=0x10000`, `libflutter.so` `0x10000`, `libdatastore_shared_counter.so` `0x4000` — tất cả ≥ 16KB |
| F4 | Large-screen không tràn layout | **PASS ở tầng widget** — màn force update dựng đúng ở 2560x1600 (tablet ngang), 1600x2560 (tablet dọc), 320x640 (điện thoại nhỏ), `tester.takeException()` = null. **Không phải** test trên AVD tablet thật (xem 6.2). |
| F5 | Manifest không khoá xoay / không khoá resize | **PASS** — không có `screenOrientation`, không có `resizeableActivity=false`; `configChanges` đã gồm `screenSize\|smallestScreenSize\|screenLayout\|density` |
| F6 | Predictive back mặc định bật | **PASS ở tầng cấu hình** — `targetSdk=36` nên predictive back bật mặc định và manifest **không** khai báo `enableOnBackInvokedCallback="false"` (không opt-out). |
| F7 | Edge-to-edge thật (status/nav bar không che nội dung) | **KHÔNG KIỂM ĐƯỢC ở vòng này** (6.2). Bằng chứng gián tiếp: ảnh `s1_after_launch.png` cho thấy nội dung app và consent form hiển thị đầy đủ, không bị cắt bởi thanh hệ thống. Gate 3.1 đã ghi nhận 12 PASS runtime trên chính emulator này. |
| F8 | Predictive back thật bằng thao tác vuốt | **KHÔNG KIỂM ĐƯỢC ở vòng này** (6.2). Nhánh back của màn force update đã được phủ bằng E4. |

---

## 6. Sự cố môi trường (ảnh hưởng phạm vi kiểm thử — cần Product Owner biết)

### 6.1 Máy build hết RAM — 2 lệnh build thất bại rồi chạy lại thành công

Đây là **lỗi môi trường, không phải lỗi mã nguồn**. Ghi lại đầy đủ vì nguyên tắc không được báo pass cho lệnh chưa chạy thành công:

1. `flutter build apk --debug` **lần 1 THẤT BẠI**: "Gradle build daemon disappeared unexpectedly". Crash log `android/hs_err_pid11460.log` ghi rõ: *"There is insufficient memory for the Java Runtime Environment to continue. Native memory allocation (mmap) failed to map 247463936 bytes"*. Thời điểm đó máy còn 2.9 GB/32 GB RAM trống, trong khi `org.gradle.jvmargs=-Xmx8G -XX:MaxMetaspaceSize=4G`. Chạy lại → **PASS** (73.2s). Không sửa `gradle.properties` (không nằm trong nguyên nhân gốc, và sửa sẽ làm lệch cấu hình build đã được duyệt).
2. `flutter build appbundle --release` **lần 1 THẤT BẠI**: `IconTreeShakerException: ConstFinder failure ... zone.cc: 96: error: Out of memory`. Chạy lại khi RAM trống 5.5 GB → **PASS** (23.5s, 55.7 MB). **Không** dùng `--no-tree-shake-icons` để né lỗi.

Ghi chú: file `android/hs_err_pid11460.log` do JVM sinh ra khi crash, QA không xoá (nằm ngoài phạm vi sửa của QA) — Team Lead cân nhắc dọn trước khi commit.

### 6.2 Emulator dùng chung + máy hết RAM/đĩa → phần test tương tác UI phải dừng

Đây là lý do **duy nhất** cho mọi mục "KHÔNG KIỂM ĐƯỢC" ở trên. Bằng chứng cụ thể:

- **Nhiễu chéo đã xác nhận**: lấy mẫu `topResumedActivity` 5 lần cách nhau 6s trên `emulator-5554` cho ra **3 app khác nhau**: `com.alotoday.salarypal`, `com.alotoday.luckyround`, `com.alotoday.zencalc`. Một lần `dumpsys` báo `mCurrentFocus` là `luckyround` nhưng ảnh chụp màn hình lại là splash `SalaryPal` → **mọi thao tác `input tap` đều không đáng tin**. Một cú tap "Do not consent" đã bị mất theo cách này (`consent_status` không đổi). QA **không** ghi nhận kết quả nào từ các thao tác không tin cậy đó.
- **AVD tablet không chạy được**: `QA_Tablet_API36` thiếu file đăng ký `.ini`. QA đã đăng ký lại **trong thư mục scratchpad** qua `ANDROID_AVD_HOME` (không sửa file nào ngoài repo/scratchpad). Emulator vẫn không khởi động: lần 1 segfault, lần 2 báo rõ *"Remaining: 1334 MB / Needed: 3072 MB"*.
- **Cả 2 emulator sập** giữa chừng do máy hết RAM; khởi động lại `Pixel_9_API_36_16K` thất bại với *"Your device does not have enough disk space"* — ổ **C: chỉ còn 1.55–1.8 GB trống** (D: còn 66 GB, nhưng AVD nằm trên C:).
- QA **không** xoá bất kỳ file nào trên C: để lấy chỗ trống (nằm ngoài repo, thuộc nhóm hành động cần Product Owner duyệt).

**Khuyến nghị**: cấp một emulator/thiết bị riêng + giải phóng ổ C: rồi chạy lại đúng 5 mục D6, D7, D8, F7, F8. Toàn bộ phần còn lại của Gate 4 không phụ thuộc vào việc này.

---

## 7. AdMob policy audit — phân loại theo yêu cầu Product Owner

### POLICY_BLOCKER
**Không có.** Không phát hiện vi phạm chính sách nào trong mã nguồn.

### OWNER_ACTION (chặn phát hành, ngoài repo)
1. **API release trả `ads.units = []`** — chưa có Rewarded Ad Unit cho `app_code=luckyround` / `platform=android` / `environment=release` thuộc publisher `8286460050735630`. Tái lập **4/4 lần** ở vòng Gate 4 này (mục 2.1). Hệ quả đúng như thiết kế: `AdUnitResolver` trả `AdUnitBlocked(missingUnit)`, **0 request quảng cáo được gửi**, UI hiện "Quảng cáo không khả dụng", không có fallback hardcode. **Không được tuyên bố production Rewarded ready cho tới khi mục này xong.**

### RISK (không chặn, nên xử lý)
2. **Nhánh release của `AdUnitResolver.resolveRewarded` không có test tự động.** `lib/services/ads/ad_unit_resolver.dart:50` trả sớm ở `!kReleaseMode`, mà `kReleaseMode` là hằng số biên dịch → trong `flutter test` luôn là `false`. Hệ quả: 7 nhánh bảo vệ quan trọng nhất (`adsDisabled`, `accessNotAllowed`, `missingUnit`, `malformedId`, `publisherMismatch`, `sampleIdInRelease`, `forceUpdate`) **chỉ chạy được trên build release thật**, không có lưới an toàn hồi quy. QA **không tự sửa** vì phải đổi chữ ký hàm production — nằm ngoài phạm vi được giao. Đề xuất (backlog): tách phần quyết định thành hàm thuần nhận tham số `isRelease`.
3. **Chưa quan sát được entry point "Privacy choices" trên màn hình** dù `privacy_options_requirement_status=REQUIRED`. Mã đúng, nhưng với người dùng EEA đây là yêu cầu bắt buộc của UMP — nên xác nhận bằng mắt trước khi phát hành (mục D6).

### BEST_PRACTICE (đạt — ghi nhận để đối chiếu)
4. Rewarded **chỉ** hiển thị sau thao tác chủ động: bấm nút → dialog xác nhận `DialogWatchAdWidget` → mới `showOnce()`. Không auto-show.
5. Thưởng **chỉ** cộng trong `onUserEarnedReward`, có cờ `_rewardGranted` chống cộng trùng (`rewarded_ad_session.dart:134`); `UserPointRepository.addPoint(1)` nằm trong callback đó.
6. Một đối tượng quảng cáo **không bao giờ** được show lại: `_showAttemptedThisSession`, `_rewardedAd = null` ngay khi show, `dispose()` ở cả `onAdDismissed` lẫn `onAdFailedToShow`.
7. Không retry/reload sau `onAdFailedToLoad` — trạng thái cuối `unavailable`, không có Timer/backoff.
8. Không thêm banner/interstitial/app-open. Không thêm daily-cap/cooldown xuyên phiên.
9. Build không phải release **luôn** dùng Google sample ID → không tạo invalid traffic khi phát triển.
10. UMP chạy trước mọi request quảng cáo; `canRequestAds=false` → chặn tại `prepareOnce`, không gọi `RewardedAd.load()`.
11. Không hardcode Rewarded ID production; publisher iOS/sample bị từ chối ở nhánh release.
12. `store_url` do server cấp bị giới hạn scheme `https`/`market` (`store_launcher.dart:5`) — server không đẩy được app mở scheme tuỳ ý.

### Minor (ghi nhận, không chặn)
13. Server trả `ads.units` là **array `[]`** ở nhánh release trong khi `docs/openapi.yaml` khai báo `units` là **object** — lệch schema phía server. Client chịu được (đã có test với payload nguyên văn). Nên báo đội vận hành API.
14. Body lỗi 422 dùng định dạng Laravel (`{"message":…,"errors":{…}}`) chứ không phải envelope `{"error":{"code":…}}` như 403/404 → `RemoteConfigApiException.errorCode` là `null` cho 422. Không phải lỗi: phân loại `kind` dựa trên HTTP status nên vẫn đúng.
15. APK release chỉ ký **v2** (v1/v3/v3.1 tắt) — không chặn phát hành, cân nhắc bật v3 nếu sau này cần xoay key. (Đã nêu từ Gate 3.1, chưa đổi.)
16. `android/hs_err_pid11460.log` do JVM crash sinh ra trong thư mục `android/` — rác build, nên dọn trước khi commit.

### An toàn AdMob trong lúc test
Chỉ dùng **APK debug** (Google sample Rewarded ID) cho mọi thao tác trên máy. **Không** bấm xem hết quảng cáo lần nào ở vòng Gate 4 này, **không** bấm Install/CTA, **không** tạo traffic lặp lại trên cấu hình production. Cấu hình release chỉ được gọi ở tầng API (`POST /config`), không phát sinh request quảng cáo nào.

---

## 8. Artifact cuối cùng (rebuild sạch từ `flutter clean`)

Sinh bởi `tool/build_android_release.ps1` (có `--dart-define USE_NEXT_GEN_SDK=true`); bước AAB chạy lại riêng sau sự cố RAM ở 6.1, cùng cây mã nguồn, không `clean` lại giữa chừng.

| Mục | Giá trị |
|---|---|
| APK | `build/app/outputs/flutter-apk/app-release.apk` — **64,814,705 byte**, SHA-256 `35A439BF342770D289CEDD8FE67DC3B975D61D6784FC82A737A3F5ABBD13F3BE`, 2026-07-29 02:31:39 |
| AAB | `build/app/outputs/bundle/release/app-release.aab` — **58,452,565 byte**, SHA-256 `B71672CCA7CE03807118058B3C59769FBE451A78BDB6E5B619955C3981768667`, 2026-07-29 02:34:11 |
| Package / version | `com.alotoday.luckyround`, versionCode `2`, versionName `1.0.1`, targetSdk 36, compileSdk 36 |
| **AdMob App ID trong artifact** | `ca-app-pub-8286460050735630~1889653319` — xác nhận bằng `aapt2 dump xmltree` trên chính APK. Quét App ID cũ `3671223354020315` → **0 kết quả**. |
| **Next-Gen SDK** | `classes.dex`: **22** tham chiếu `ads/mobile/sdk`, **0** `com/google/android/gms/ads/AdActivity` (legacy) |
| Firebase | **0** class descriptor `Lcom/google/firebase` trong `classes.dex` |
| 16KB page | `zipalign -c -P 16` → "Verification successful"; ELF `p_align` ≥ 0x4000 trên toàn bộ `.so` arm64 |
| Ký | `apksigner verify`: **Verifies**, v2 scheme = true (v1/v3/v3.1 = false), cert SHA-256 `b7fc1abe02e06c02dd2df811091243e1539b835d68ee93c66297d16efc0733b2`, DN `CN=My LuckyRound, OU=Dev, O=MyCompany, L=Hanoi, ST=HN, C=VN` — **trùng khớp chính xác** chứng chỉ Gate 3.1 ⇒ đúng keystore release thật, không đổi key |

So sánh với Gate 3.1: kích thước APK **giống hệt** (64,814,705 byte); AAB lệch 144 byte (58,452,565 vs 58,452,421) — bình thường với AAB do metadata/nén không tất định. SHA-256 khác Gate 3.1 là **đúng như kỳ vọng** vì Dart/Gradle không cho build tất định theo mặc định (timestamp, thứ tự file).

### Secret scan
- `git ls-files` → **0** file nhạy cảm được track (`key.properties`, `*.jks`, `*.keystore`, `google-services.json`, `.env`).
- `android/key.properties` tồn tại nhưng **đã được** `android/.gitignore:12` loại trừ. QA **không đọc** nội dung file này.
- Quét chuỗi dạng `api_key|secret|password|token = "…"` trong `lib/`, `test/`, `tool/` → **0 kết quả**.

---

## 9. File QA đã thay đổi

Chỉ file test (đúng phạm vi QA), **0 dòng business logic**:

1. `test/services/remote_config/remote_config_api_real_socket_test.dart` — **mới**, 3 test socket thật (mục 2.3)
2. `test/features/app_update/app_update_gate_test.dart` — **mới**, 10 test nhánh force/optional + large-screen (mục 4, F4)
3. `test/services/remote_config/real_server_payload_test.dart` — chỉ `dart format`, không đổi nội dung test

Tổng: **39 → 52 test**, tất cả PASS.

---

## 10. Kết luận

- **Mã nguồn**: không phát hiện lỗi Critical/Major nào ở vòng Gate 4. Không có thay đổi business logic nào cần thiết.
- **Artifact**: đã rebuild sạch, đầy đủ bằng chứng App ID / Next-Gen / Firebase / 16KB / chữ ký.
- **Khoảng trống Gate 3.1 đã lấp**: nhánh App Update `force`/`optional` + back trong force (widget test), timeout/DNS thật (socket test), và **consent form EEA thật đã hiển thị được** — lần đầu tiên.
- **Còn lại 5 mục chưa kiểm được** (D6, D7, D8, F7, F8) — nguyên nhân **hoàn toàn là môi trường** (emulator dùng chung + máy hết RAM/đĩa), không phải giới hạn của sản phẩm. Cần thiết bị riêng để hoàn tất.
- **Không tuyên bố production ready**: `ads.units` vẫn rỗng ở release → **OWNER_ACTION_REQUIRED** vẫn còn nguyên.
