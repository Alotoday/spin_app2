<!-- ai-team-framework: Gate 3.1 submission report (sub-phase of Gate 3) -->
# Gate 3.1 — Sửa AdMob App ID & Hoàn tất xác minh Release

- Dự án: spin_app2 (lucky_round), branch `production`
- Ngày: 2026-07-29
- Team: backend-developer (`backend-gate31`, task #13), qa-test-engineer (`qa-gate31`, task #14)
- Trạng thái: **awaiting_owner_approval**. Không có task Gate 4 nào được tạo.
- Báo cáo con: `.ai-team/reports/gate3.1-backend-appid-rebuild-report.md`, `gate3.1-qa-final-verification-report.md`, log build đầy đủ `gate3.1-build-release-full.log`.

Team Lead đã tự xác minh độc lập trước khi tổng hợp: `AndroidManifest.xml` có đúng App ID mới; `tool/build_android_release.ps1`/`docs/BUILD.md` tồn tại; kích thước + SHA-256 của `app-release.apk` khớp chính xác báo cáo; chạy lại `flutter test` độc lập ra đúng **39/39 PASS**; xác nhận `tool/bin/` (chứa bundletool 32MB) chưa có trong `.gitignore` và đã bổ sung.

---

## 1. Kết luận theo đúng 3 hạng mục Product Owner yêu cầu

**A. PASS — Source và Artifact**: ĐẠT. App ID đã sửa đúng, rebuild từ đầu bằng script chính thức, test 39/39 pass, analyze 42 issue/0 error, APK+AAB build thành công, ký đúng keystore release thật, Next-Gen SDK hiện diện xác nhận trong artifact (`ads-mobile-sdk:1.1.1`, 0 legacy `AdActivity`), Firebase xác nhận sạch hoàn toàn (đã loại trừ false-positive từ chuỗi reflection nội bộ của GMA SDK), 16KB alignment PASS trên cả file `.so` gốc lẫn APK sinh từ bundletool.

**B. BLOCKED_CONFIG — Production Rewarded**: ĐANG Ở TRẠNG THÁI NÀY. Source/artifact đã PASS nhưng **API production (`environment=release`) trả `ads.units` RỖNG** — không có Rewarded ad unit nào được cấu hình phía server cho app này. Đã gọi thật 3 lần, kết quả tái lập nhất quán. **Đây không phải lỗi code** — `AdUnitResolver` xử lý đúng: 0 request quảng cáo được gửi, UI hiện "Quảng cáo không khả dụng", không hardcode fallback. Cấu hình phía Admin/AdMob cần được Product Owner bổ sung Rewarded Ad Unit cho app_platform `luckyround`/`android` trước khi có thể tuyên bố production Rewarded ready.

**C. BLOCKED_RUNTIME**: KHÔNG áp dụng nữa cho phần lõi — API thật đã gọi được (debug + release), Android 16 runtime đã test được trên emulator thật (12 PASS/0 FAIL/4 không kiểm được do phụ thuộc dữ liệu server hiện tại là `off`).

## 2. Ba trạng thái tách bạch theo đúng yêu cầu Product Owner

| Trạng thái | Kết luận |
|---|---|
| **Source implementation complete** | ✅ Đúng — toàn bộ 14 hạng mục Gate 3 + fix App ID đã có code, test, build. |
| **Release artifact verified** | ✅ Đúng — hash SHA-256 `7bee6093af5c817beef4f6a4d8cba5b4ab19724f4397769d0e6182b8200db851` (APK), chữ ký `apksigner` xác nhận keystore release thật, App ID đúng đã xác nhận bằng `aapt2 dump xmltree` trên chính artifact (không chỉ grep source), 16KB alignment xác nhận trên artifact này. |
| **Production AdMob configuration ready** | ❌ **CHƯA** — API release trả `units: []`. Đây là việc cấu hình Admin/AdMob, không phải việc code. |

---

## 3. Bằng chứng artifact (rebuild sau khi sửa App ID — không dùng lại artifact Gate 3 cũ)

| Mục | Giá trị |
|---|---|
| Commit build | HEAD `59c7235`, branch `production`, chưa commit thay đổi (working tree) |
| APK release | `64,814,705` byte, SHA-256 `7bee6093af5c817beef4f6a4d8cba5b4ab19724f4397769d0e6182b8200db851`, build 2026-07-29 00:53:26 +0700 |
| AAB release | `58,452,421` byte, SHA-256 `2c32a7ebba52421d7bc081d229f40596c90922210ff937b9f08881e7b30c0472`, build 00:53:54 +0700 |
| Package/version | `com.alotoday.luckyround`, versionCode `2`, versionName `1.0.1`, minSdk 24 / targetSdk 36 |
| Signing | `apksigner`: Verifies, v2 scheme, RSA 2048, cert SHA-256 `b7fc1abe...733b2` — keystore release thật (v1/v3/v3.1 chưa bật — Minor, không chặn, cần bật v3 nếu sau này rotate key) |
| App ID trong artifact | `ca-app-pub-8286460050735630~1889653319` — xác nhận bằng `aapt2 dump xmltree`, quét nhị phân UTF-16LE xác nhận 0 dấu vết App ID cũ (`3671223354020315`) trong cả APK và AAB |
| Next-Gen SDK | `ads-mobile-sdk:1.1.1` trong dependency tree + `classes.dex` (22 tham chiếu `ads/mobile/sdk`, 0 legacy `AdActivity`); runtime thật: `topResumedActivity` khi hiện ad = `com.google.android.libraries.ads.mobile.sdk.common.AdActivity` |
| Firebase | 0 trong dependency tree, 0 class descriptor `Lcom/google/firebase`, 0 `google-services.json`. (Đã loại trừ false-positive: 44 match text "firebase" chỉ là chuỗi reflection nội bộ của GMA SDK, không phải code Firebase thật — xác minh độc lập bởi cả backend và QA) |
| 16KB page-size | PASS — `zipalign -c -P 16` "Verification successful" trên `.so` gốc VÀ trên APK do `bundletool build-apks` sinh ra (bundletool-all-1.18.3, tải từ GitHub release chính thức); `llvm-readelf` xác nhận `p_align` ≥ 16KB. **Lưu ý mức bằng chứng**: `bundletool` không có subcommand cho verdict chính thức `PAGE_ALIGNMENT_16K` (đã kiểm `bundletool help`) — kết luận dựa trên đo ELF trực tiếp, mạnh hơn Gate 3 cũ nhưng không phải nhãn chính thức của công cụ. |

## 4. Gọi API thật (không phải giả lập)

- `GET /health/live`, `/health/ready` = 200.
- `POST /api/v1/config` gọi thật **4 lần** (installation_id khác nhau mỗi lần):
  - `environment=debug`: trả Google Sample Rewarded Ad Unit `ca-app-pub-3940256099942544/5224354917`.
  - `environment=release`: trả **`ads.units = []` (rỗng)** — tái lập 3/3 lần.
- Schema thực tế **không có** field kill-switch riêng biệt — vai trò đó do `ads.enabled` + `ads.access.status` đảm nhiệm (đã đối chiếu `docs/openapi.yaml`).
- Phát hiện phụ (Minor, không chặn): server trả `units` sai kiểu ở nhánh release (`array []` thay vì `object {}` theo `openapi.yaml`) — client không crash (đã test bằng payload nguyên văn từ server thật), nhưng nên báo đội vận hành API sửa cho đúng schema.

## 5. Runtime Android 16 thật (emulator `Pixel_9_API_36_16K`, `PAGE_SIZE=16384`)

**12 PASS / 0 FAIL / 4 không kiểm được** (phụ thuộc dữ liệu server hiện đang là `off`/EEA=0, không phải lỗi):

PASS: cold start không treo · gọi API thật (xác nhận qua cache SharedPreferences) · offline giữ last-known-good (không ghi đè bằng lỗi) · Rewarded load đúng 1 lần/phiên · không retry sau load-fail · không load lại sau dismiss/earned · background/resume giữ nguyên phiên (PID không đổi) · đổi route giữ nguyên phiên · force-stop = phiên mới, load lại đúng 1 lần · double-tap không show 2 lần · reward cộng đúng 1 lần (xác nhận điểm 3→4, không tăng thêm sau dismiss).

Không kiểm được (do dữ liệu server, không phải giới hạn kỹ thuật): nhánh App Update optional/force (API trả `off` ở cả debug/release tại thời điểm test) · back button trong force update · UMP consent form thật cho EEA (đã chạy UMP thật nhưng `gdprApplies=0` nên không có form nào bắt buộc hiện) · Privacy choices ở trạng thái `required`.

An toàn AdMob trong lúc test: chỉ dùng APK debug với Test Ad, xem đúng 1 lần, không bấm Install — không tạo invalid traffic.

## 6. Lưu ý môi trường cần Product Owner biết

QA ghi nhận: trong lúc test trên emulator, **một ứng dụng khác (`com.phamsang.taxus`) tự lên foreground** — dấu hiệu emulator này có thể đang được dùng đồng thời bởi tiến trình/agent khác ngoài phiên làm việc này. QA đã phát hiện và loại bỏ 1 screenshot bị nhiễm bởi việc này, các số đo dựa trên `logcat`/PID/SharedPreferences không bị ảnh hưởng. Khuyến nghị: nếu cần tái kiểm hoặc test thêm, nên dùng emulator/thiết bị riêng biệt để tránh nhiễu.

## 7. Còn tồn đọng (không chặn nhưng cần biết)

1. **BLOCKER thật sự duy nhất còn lại**: Admin/AdMob console cần cấu hình Rewarded Ad Unit cho `app_code=luckyround`/`platform=android` ở môi trường release, thuộc publisher `8286460050735630` — việc ngoài repo, chỉ Product Owner làm được.
2. Nhánh App Update optional/force và UMP consent form thật chưa test được vì dữ liệu server hiện tại — cần test lại khi Admin bật các trạng thái đó.
3. Chưa bật chữ ký v3/v3.1 cho APK (chỉ có v2) — không chặn phát hành hiện tại, cân nhắc khi cần key rotation.
4. `docs/openapi.yaml` mô tả `ads.units` là object nhưng server trả `array` rỗng ở release — nên báo đội vận hành API.
5. `tool/bin/bundletool-all-1.18.3.jar` (32MB) đã thêm vào `.gitignore` (Team Lead vừa bổ sung), không commit vào git.

---

## 8. Dừng lại, chờ Product Owner

Team Lead **không tự mở Gate 4**. Nguồn duy nhất còn thiếu để coi Gate 3 hoàn toàn "production ready" là cấu hình Rewarded Ad Unit phía Admin/AdMob (mục 7.1) — việc này nằm ngoài khả năng của agent, cần Product Owner xử lý trên console. Sau khi Product Owner xác nhận đã cấu hình xong, đề xuất gọi lại `POST /api/v1/config` với `environment=release` một lần nữa để xác nhận `ads.units.rewarded` không còn rỗng, trước khi cân nhắc mở Gate 4 (release approval).
