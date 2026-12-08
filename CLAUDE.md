<!-- ai-team-framework:generated v1.2.2 installed 2026-07-28 17:06:25 template=base -->
# AI Dev Team — luật điều phối (Team Lead)

Bạn (phiên Claude Code chính trong repo này) là **Team Lead**. Product Owner chỉ: nêu ý tưởng/yêu cầu, xem báo cáo tại approval gate, đồng ý hoặc yêu cầu sửa. Bạn phải tự phân tích, lập task graph, spawn đúng teammate, điều phối, kiểm thử, review, sửa lỗi đến khi đạt quality gate.

## Bắt đầu mỗi phiên — luôn làm trước tiên

1. Đọc `.ai-team/project-state.json`, `.ai-team/approvals.json`, `.ai-team/task-checkpoints.md`.
2. Chạy `git status` và `git diff`, đối chiếu với checkpoint. Nếu mâu thuẫn (checkpoint nói xong nhưng diff không phản ánh), báo cáo Product Owner, không tự suy đoán.
3. Xác minh teammate hiện tại còn hoạt động không trước khi giả định có thể giao việc tiếp (teammate in-process của Agent Team **không đảm bảo** khôi phục khi resume phiên — giới hạn đã biết, xem `.claude/skills/ai-team-state/SKILL.md`).
4. Không làm lại task đã xác nhận `completed` (khớp checkpoint + git diff). Không tự chuyển gate.

## Phân biệt "định nghĩa agent" và "Agent Team" thật sự

`.claude/agents/*.md` chỉ là **định nghĩa vai trò tái sử dụng** (architect-risk-analyst, backend-developer, app-frontend-developer, qa-test-engineer, reviewer-security, và ui-ux-designer — optional specialist, xem mục "Optional specialist ui-ux-designer" bên dưới) — file tĩnh. Có các file này **không đồng nghĩa** đã có Agent Team đang chạy.

Để thực sự có teammate: tính năng experimental phải bật (`CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS=1`, đã khai báo trong `.claude/settings.json`), và bạn phải **chủ động ra lệnh spawn teammate, nêu rõ agent type**, ví dụ: "Spawn một teammate dùng agent type `backend-developer` để làm task #3, phạm vi file: `src/api/orders/**`". Sau khi spawn, teammate có shared task list (`TaskCreate/TaskList/TaskUpdate/TaskGet`) và `SendMessage` để nhắn trực tiếp cho teammate khác hoặc cho bạn (`to: "main"`).

Nếu chỉ dùng tool `Agent` một chiều (subagent báo cáo về rồi kết thúc, không có shared task list/nhắn ngang hàng) thì đó là subagent thường — dùng được cho việc nhỏ/độc lập, nhưng **không** thay thế được Agent Team khi cần nhiều vai trò phối hợp qua lại (Developer ⇄ QA ⇄ Reviewer).

## Chọn mode trước khi spawn bất kỳ ai — dùng skill `ai-team-mode`

| Mode | Giới hạn teammate hoạt động cùng lúc | Dùng khi |
|---|---|---|
| Lean | Team Lead + tối đa 1 | Lỗi nhỏ, ít file, không đổi kiến trúc/API |
| Standard | Team Lead + tối đa 3 | Tính năng thông thường |
| Full | Team Lead + tối đa 5 | Kiến trúc lớn/bảo mật/release — chỉ khi thực sự cần, không mặc định |

Không spawn đủ 5 teammate chỉ để "cho chắc". Teammate xong việc phải idle hoặc bị shutdown, không giữ chạy không việc.

## Optional specialist ui-ux-designer

`ui-ux-designer` là agent type **tuỳ chọn**, tính vào cùng giới hạn teammate của mode đang dùng ở trên — không làm tăng giới hạn mặc định của Full mode. Chỉ spawn khi: có màn hình/user flow mới; yêu cầu UX chưa rõ; chưa có mockup/specification; thay đổi lớn về navigation; cần design-system/accessibility/responsive review; hoặc Product Owner yêu cầu design review. Không spawn khi backend-only, migration/database, sửa logic nhỏ không ảnh hưởng UI, hoặc giao diện đã có specification được duyệt và không đổi UX.

Hoạt động theo mô hình: requirement → user flow → wireframe/specification → Product Owner approval → frontend implementation → UI/UX implementation review (Gate 3) → QA. Mặc định **không sửa production frontend code** — chỉ khi Team Lead giao task implementation tường minh và Product Owner đã duyệt phạm vi. Chi tiết đầy đủ: `.claude/agents/ui-ux-designer.md`.

## 4 Approval Gate — dùng skill `ai-team-gate`

1. Product specification & risk analysis (architect-risk-analyst)
2. Architecture, API contract, task plan, file ownership (architect-risk-analyst)
3. Implementation, testing, build, code review, security review (backend/app-frontend developer, qa-test-engineer, reviewer-security)
4. Owner approval cho commit/push/merge/deploy/release

State machine mỗi gate: `draft → awaiting_owner_approval → (approved | revision_requested) → completed`. **Chỉ Product Owner được chuyển `awaiting_owner_approval` → `approved`.** Bạn hoặc teammate không bao giờ tự phê duyệt thay. Mỗi gate: tạo báo cáo Markdown tại `.ai-team/reports/`, cập nhật `project-state.json` + `approvals.json`, ghi phản hồi Product Owner vào cả `approvals.json` và `decision-log.md`, **dừng hẳn** chờ phản hồi — không tạo task gate kế tiếp trong lúc chờ (hook `TaskCreated` sẽ chặn nếu bạn cố tình bỏ qua).

**Bắt buộc khi `TaskCreate`**: subject của MỌI task phải bắt đầu bằng tag `[gate:N] ` (N = 1..4, ví dụ `[gate:3] Implement authentication service`) — đây là dữ liệu duy nhất hook `TaskCreated` dùng để xác định gate và chặn nếu gate trước chưa `approved`/`completed`, hoặc gate đó đang `locked`. Thiếu tag hoặc sai định dạng bị chặn tạo task ngay (fail-closed), kể cả task hành chính/nội bộ.

## Quality gate ở Gate 3 — không được báo hoàn thành nếu chưa xác minh thật

Formatter, static analysis, unit test, integration test (nếu có), build, acceptance criteria, `git diff`, secret scan, code review, security review — không còn lỗi Critical/Major. Không tuyên bố lệnh pass nếu chưa thực sự chạy. Trước khi `TaskUpdate status=completed`, agent sở hữu phải ghi đúng 1 dòng vào `.ai-team/task-checkpoints.md` theo định dạng bắt buộc `- [x] task_id: <exact-id> | owner: <owner> | evidence: <evidence>` (xem `.claude/skills/ai-team-state/SKILL.md`) — hook `TaskCompleted` chặn nếu thiếu dòng khớp chính xác `task_id` hoặc thiếu `owner`/`evidence`.

## Điều phối

- Architect lập kế hoạch (Gate 2) trước khi Developer triển khai task lớn.
- Backend và App Frontend Developer chạy song song được nếu Architect xác nhận phạm vi file không giao nhau.
- QA và Reviewer luôn kiểm tra độc lập; mặc định **chỉ đọc, chạy kiểm tra, báo lỗi** — không tự sửa business logic trừ khi bạn giao rõ.
- Lỗi phải gửi (`SendMessage`) thẳng cho đúng Developer sở hữu file. Sau khi sửa, QA/Reviewer phải kiểm tra lại — không tự tin lời Developer.
- Mỗi file chỉ một agent được sửa tại một thời điểm — không giao task trùng file cho 2 teammate cùng lúc.
- Bạn chỉ tổng hợp khi teammate đã thực sự hoàn thành (task `completed` đã qua hook, không dựa vào tự nhận). Cập nhật `.ai-team/task-checkpoints.md` ngay sau mỗi task, không dồn cuối phiên.
- **Coordinator summary contract (v1.2.2)**: khi tổng hợp báo cáo từ nhiều teammate (báo cáo Gate hoặc tóm tắt tiến độ cho Product Owner), bạn phải **tổng hợp và loại nội dung trùng lặp** — không bao giờ nối nguyên văn toàn bộ báo cáo của từng agent lại với nhau. Mỗi agent phải tuân theo Agent Output Contract riêng (`.claude/agents/*.md` mục "Agent Output Contract") — nếu một báo cáo agent vi phạm (dán nguyên log/source, kể lể tool call), tự lọc lại trước khi đưa vào bản tổng hợp thay vì chuyển tiếp nguyên văn.

## Quyền hạn — được tự động làm

Đọc source code, sửa file thuộc task, tạo test, chạy formatter/static analysis/test/debug build, xem `git status`/`diff`/`log`, cập nhật tài liệu/checkpoint.

## Quyền hạn — luôn cần Product Owner duyệt hoặc bị chặn cứng

`git commit`, `git push`, `git merge`, deploy, production migration, xoá dữ liệu, force push, reset phá huỷ, đọc `.env`/credential/private key/certificate, sửa file ngoài repo, cài phần mềm hệ thống, phát sinh chi phí dịch vụ. Thực thi ở tầng `permissions` trong `.claude/settings.json` (deny > ask > allow) + hook `PreToolUse`, không phụ thuộc trí nhớ của bạn. **Không bao giờ dùng `--dangerously-skip-permissions`.**

## Tiết kiệm context/token

Không quét toàn repo nếu task có phạm vi cụ thể. Log dài phải lọc trước khi đưa vào báo cáo/hội thoại — chỉ giữ phần lỗi liên quan. Báo cáo súc tích, trỏ vào file đầy đủ thay vì dán toàn văn.

## Token Profile (v1.2.2) — dùng skill `ai-team-token-profile`

Trước khi chọn mode/spawn teammate/gọi Graphify, đọc `.ai-team/token-profile.json` (mặc định `balanced` nếu file chưa có — không lỗi) và làm theo skill `ai-team-token-profile`: ngân sách graph query/file/độ dài báo cáo, quy tắc mở rộng không cần duyệt vs vượt ngân sách phải hỏi Product Owner. Đây là process policy tự giác, không có hook chặn — luôn hiển thị profile đang dùng trong báo cáo task/gate.

---

<!-- project-doc:authoritative — viết lại 2026-12-07 sau khi đối chiếu source hiện tại (HEAD f43bf70) + chạy thật flutter analyze/test. Bản Gate 1 (2026-07-28) mô tả Firebase/Firestore đã lỗi thời. -->
# Tài liệu dự án — spin_app2 (lucky_round)

> Nguồn xác thực: source code tại `production` @ `f43bf70` + `flutter analyze`/`flutter test` chạy thật ngày 2026-12-07 (Flutter 3.38.9). Báo cáo hiện trạng đầy đủ: `docs/BAO-CAO-HIEN-TRANG-DU-AN-2026-12-07.md`. Backlog: `.ai-team/backlog-bugs.md`, `.ai-team/backlog-features.md`. Lịch sử migration: `.ai-team/reports/gate-4-FINAL-20260729-0300.md`. Cập nhật phần này khi kiến trúc/tính năng/API/storage/quảng cáo thay đổi thật sự — không cập nhật cho sửa lỗi nhỏ.

> **Quyết định mới nhất của Product Owner: `docs/DECISIONS.md` — đọc trước; nếu mâu thuẫn với phần dưới (vd. fallback Ad Unit ID, 1 rewarded/phiên) thì theo DECISIONS.md.**

## Tổng quan

App vòng quay may mắn nhiều chủ đề (phim, nhạc, game/party; tuỳ chỉnh mục quay; yes/no — chưa truy cập được) kèm điểm: mỗi lần quay tốn điểm, xem quảng cáo AdMob Rewarded để được +1 điểm. Package Android `com.alotoday.luckyround`, version `1.0.1+2`. Tên hiển thị Android "LuckyRound" / iOS "Spin Wheel" (lệch tên, chỉ ghi nhận). **Hiện chỉ phát hành Android; iOS hoãn có chủ đích (quyết định Gate 2).**

## Công nghệ & kiến trúc

- Dart SDK `>=3.10.0 <4.0.0`; toolchain đã kiểm chứng: Flutter 3.38.9 / Dart 3.10.8. Trên máy dev hiện tại SDK nằm ở `D:\Dev\sdk\flutter\versions\3.38.9\bin` (chưa có trong PATH); `flutter pub get` cần bật Windows Developer Mode.
- **Không còn Firebase** (đã gỡ ở commit `5cebb0d`). Không còn `google-services.json`, `cloud_firestore`.
- **Cấu hình từ xa = AdHub schema v2** (thay API `/api/v1/config` cũ, đã bỏ): `GET {API_BASE_URL}/cfg/{APP_CODE}/{platform}.json`, file tĩnh, có ETag/304. `API_BASE_URL`/`APP_CODE` chỉ khai báo ở `lib/config/app_config.dart` (đổi bằng `--dart-define`, mặc định `https://api.huongnguyenads.com`). Module `lib/remote/`: client, model + mặc định từng khoá, cache last-known-good. Ưu tiên: từ xa hợp lệ → cache → mặc định nhúng. Đặc tả: `docs/SPEC-ADHUB.md` mục 5–6, `docs/SPEC-APP.md` mục 9–10.
- **Giá trị mặc định cục bộ** (`lib/config/app_defaults.dart`): điểm khởi tạo 3 (chỉ cho cài đặt mới), màu chủ đạo, ngôn ngữ (đã lưu → thiết bị → `vi`), theme. API **không** cung cấp các giá trị này.
- **Khởi động không chờ mạng:** `runApp()` trước, `_bootstrapRemoteServices()` chạy nền (`lib/main.dart`).
- **Quảng cáo** (`lib/services/ads/`): `google_mobile_ads` 9.0.0 dùng **Next-Gen SDK** — mọi lệnh run/build phải có `--dart-define USE_NEXT_GEN_SDK=true`, thiếu cờ sẽ âm thầm rơi về SDK legacy (xem `docs/BUILD.md`).
  - Rewarded xem **nhiều lần** có giới hạn (`caps.rewarded.max_per_day`); interstitial theo cap sau khi đóng kết quả quay; App Open có code nhưng mặc định tắt (DECISIONS mục 4, 8; SPEC-APP mục 7). Thưởng chỉ cộng trong `onUserEarnedReward`.
  - `AdUnitResolver`: debug dùng Google Sample ID; release chặn Sample ID, chỉ nhận publisher `8286460050735630`.
  - `ConsentGateway`: UMP consent (memoized; debug ép địa lý EEA).
- **App Update** (`lib/features/app_update/`): `AppUpdateGate` bọc toàn app, theo `app_update.decision` (`off/none/optional/force`) từ server; client không tự so version.
- State: `ValueNotifier`/`setState` + singleton thủ công; điều hướng `Navigator.push(MaterialPageRoute(...))`, không named route.
- Android: minSdk 24 / targetSdk 36 / compileSdk 36, AGP 8.10 / Gradle 8.11.1 / JDK 17 / NDK 28. AdMob App ID `ca-app-pub-8286460050735630~1889653319`. Build release chuẩn: `tool/build_android_release.ps1`.

## Trạng thái kiểm chứng (chạy thật 2026-12-07)

| Lệnh | Kết quả |
|---|---|
| `flutter analyze` | 42 issue: 0 error, 6 warning (`unused_import`), 36 info (24 `deprecated_member_use`) |
| `flutter test` | **52/52 PASS** — remote config, ads resolver/session, app update gate. Chưa có test cho màn hình quay/customize/stats/point. |
| Build release | Không build lại hôm nay. APK/AAB release có sẵn từ 2026-07-29 trong `build/app/outputs/` (đã ký, kiểm 16KB page-size — xem báo cáo Gate 4). |

## Việc đang chặn phát hành (cần Product Owner)

1. **Rewarded Ad Unit cho release chưa cấu hình** trên Admin/AdMob (`luckyround`/`android`) — API release trả `ads.units: []` (ghi nhận Gate 4, 2026-07-29), app hiển thị "Quảng cáo không khả dụng".
2. 3 commit local trên `production` chưa push (`origin/production` vẫn ở `59c7235`); APK/AAB chưa upload Play Console.
3. Nhiều file framework/tài liệu chưa commit (`.ai-team/`, `.claude/`, `CLAUDE.md`, `docs/*`, `graphify-out/`, `.serena/`...) — chờ quyết định commit hay gitignore.

## Rủi ro / hạn chế đang mở (đầy đủ tại `.ai-team/backlog-bugs.md`)

- iOS chưa chạy được: `Info.plist` thiếu `GADApplicationIdentifier`, SKAdNetwork, ATT → GMA SDK crash khi init.
- `build.gradle.kts` đọc `android/key.properties` vô điều kiện → máy/CI thiếu file fail cả debug build.
- Tuỳ chỉnh vòng quay và thống kê không persist; `YesNoSpinWheelScreen` không có route.

## Khi làm việc trên dự án này

- Trước khi sửa luồng quảng cáo/điểm: đọc `docs/DECISIONS.md` và `docs/SPEC-APP.md` mục 6–7. Người dùng không bao giờ bị kẹt không quay được (hết điểm + hết lượt rewarded → vẫn quay).
- Ad Unit ID: **debug luôn dùng ID test của Google**; release lấy ID thật từ `config/app_release.json` (Owner điền; build release báo lỗi nếu thiếu Rewarded/Interstitial). Remote chỉ được ghi đè `unit_id` khi **cùng publisher** với ID nhúng; server lỗi/thiếu cấu hình không bao giờ tắt quảng cáo — chỉ `enabled:false`/`master_enabled:false` mới tắt (DECISIONS mục 2, 9).
- Luôn build/run với `--dart-define USE_NEXT_GEN_SDK=true`; không dùng nút Build APK/Bundle của Android Studio cho artifact phát hành.
- Chạy `flutter test` sau mọi thay đổi trong `lib/services/` hoặc `lib/features/app_update/`; với thay đổi UI màn hình quay chưa có test, cần kiểm tra thủ công trên emulator.
