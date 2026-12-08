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

> Nguồn xác thực: code tại `production` @ `ea567f7` (bản 2.0.0+10, Phase 1–5) + analyze/test/E2E chạy thật ngày 2026-12-08 (Flutter 3.38.9). Đặc tả: `docs/SPEC-APP.md`, `docs/SPEC-ADHUB.md`. Build/phát hành: `docs/BUILD.md`. Nhật ký: `docs/AI-HANDOFF.md`. Cập nhật phần này khi kiến trúc/tính năng/API/storage/quảng cáo thay đổi thật sự.

> **Quyết định mới nhất của Product Owner: `docs/DECISIONS.md` — đọc trước; mâu thuẫn thì theo DECISIONS.md.**

## Tổng quan

App vòng quay quyết định (VI/EN): 5 chủ đề có sẵn (Ăn gì, Xem gì, Chơi gì, Thật hay Thách, Có/Không), vòng quay tự tạo (5 slot miễn phí, mua thêm bằng rewarded), 4 chế độ (thường, loại trừ, chọn nhiều, chia đội), lịch sử + thống kê, chia sẻ ảnh kết quả, 8 skin (3 miễn phí). Kinh tế điểm: mỗi lượt tốn điểm, quà hằng ngày, xem Rewarded để nhận điểm; hết điểm + hết lượt quảng cáo vẫn quay được. Package `com.alotoday.luckyround`, version `2.0.0+10` (bản Play cũ 1.0.1+2). Chỉ phát hành Android; iOS hoãn.

## Kiến trúc (lib/)

- `config/`: `app_config.dart` (`API_BASE_URL` mặc định `https://api.huongnguyenads.com`, `APP_CODE` — đổi bằng `--dart-define`), `release_config.dart` đọc `config/app_release.json` (ad unit release, privacy URL, email hỗ trợ).
- `remote/`: AdHub schema v2 `GET {base}/cfg/luckyround/android.json`, ETag/304, cache `rc2_*`, theo `ttl_sec`; ưu tiên từ xa hợp lệ → cache → mặc định từng khoá.
- `features/update/`: `AppGate` — bảo trì, bắt buộc cập nhật (ưu tiên hơn bảo trì), cập nhật tuỳ chọn (1 lần/phiên, "Để sau" hoãn 3 ngày).
- `ads/`: `AdManager` (rewarded/interstitial/app-open theo cap), `ConsentGateway` (UMP), `AdUnitResolver` (debug = ID test Google; release = ID nhúng, remote chỉ ghi đè khi cùng publisher `8286460050735630`).
- `economy/`: điểm (key cũ `USER_POINT`), quà ngày, `decideSpin`.
- `data/`: model, store JSON trên SharedPreferences, `migration.dart` (nâng cấp từ 1.0.1 giữ điểm/ngôn ngữ/theme/installation id).
- `telemetry/`: tóm tắt phiên ẩn danh → `POST {base}/api/v2/events` (hàng đợi, gộp, retry).
- `features/*`: splash, onboarding, home, spin, editor, earn, history, settings, share.
- Android: minSdk 24 / targetSdk 36, AGP 8.10, JDK 17. Debug cho phép http tới 127.0.0.1/10.0.2.2 (chỉ debug). Gradle `verifyReleaseConfig` chặn build release khi `config/app_release.json` thiếu/sai; `verifyReleaseSigning` chặn khi thiếu `key.properties`.

## Trạng thái kiểm chứng (2026-12-08)

| Kiểm tra | Kết quả |
|---|---|
| `flutter analyze` | No issues found |
| `flutter test` | 95/95 PASS |
| Integration test `integration_test/screens_test.dart` trên emulator API 36 + AdHub XAMPP | PASS, 25 ảnh màn hình |
| AdHub thật (local): bảo trì, bắt buộc cập nhật, cập nhật tuỳ chọn, telemetry | Đạt (DAU/installs tăng trên admin) |
| Nâng cấp tại chỗ 1.0.1+2 → 2.0.0+10 (cùng chứng chỉ ký) | Giữ điểm/ngôn ngữ/theme, bỏ qua onboarding |
| Build release thử (ID test, `--android-project-arg=allowTestAdUnits=true`) | AAB 49.8 MB, APK 58.3 MB — **không được upload** |

## Việc Owner phải làm trước khi phát hành

1. Điền `config/app_release.json`: ad unit Rewarded + Interstitial thật (publisher 8286460050735630), `privacy_policy_url` (https).
2. Upload AdHub lên hosting theo hướng dẫn của repo adhub, tạo app `luckyround`/android, publish cấu hình.
3. Build `tool/build_android_release.ps1`, upload AAB lên Play (versionCode 10 phải lớn hơn bản đang chạy).

## Khi làm việc trên dự án này

- Luôn build/run với `--dart-define USE_NEXT_GEN_SDK=true`; không dùng nút Build của Android Studio cho artifact phát hành.
- Server lỗi/thiếu cấu hình không bao giờ tắt quảng cáo; chỉ `enabled:false`/`master_enabled:false` mới tắt (DECISIONS mục 2, 9).
- Chạy `flutter test` sau mọi thay đổi; thay đổi UI → chạy lại integration test trên emulator (`docs/BUILD.md`, emulator dùng `-gpu host`, headless/swiftshader bị crash).
- Test thủ công AdHub local: `tool/e2e/adhub_admin.php` (nhớ chờ quá `ttl_sec` trước khi mở lại app).
