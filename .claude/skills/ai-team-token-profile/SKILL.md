---
name: ai-team-token-profile
description: Doc va tuan thu ngan sach token/context (economy|balanced|deep) tu .ai-team/token-profile.json, dieu phoi graph-first flow (Graphify query -> shortlist file -> doc source that -> implementation -> test/review -> checkpoint refresh) va cac quy tac vuot ngan sach. Day la process policy, KHONG co hook nao chan/thuc thi - Team Lead va skill nay tu chiu trach nhiem. Dung truoc khi spawn teammate, truoc khi goi Graphify, va khi viet bao cao task/gate.
---

<!-- ai-team-framework:generated -->
# ai-team-token-profile

v1.2.2. Ngan sach o day KHONG phai lop an toan — no khong dung cung hang voi 4 Approval Gate, Safe Autopilot, project-root containment, hay dangerous-command protection (xem `docs/security-permissions.md`). Khong hook nao doc/dem/chan dua tren cac field trong file nay. Ban (Team Lead) va cac teammate tu chiu trach nhiem tuan thu, va **phai hien thi cac field ngan sach trong bao cao task/gate**.

## 1. Doc token-profile.json — luon lam truoc khi chon mode/spawn teammate/goi Graphify

Doc `.ai-team/token-profile.json`:

- **File khong ton tai**: coi nhu `balanced` (mode `standard`, max_teammates 2, max_graph_queries 6, initial_file_budget 16, max_report_words 1200, max_full_test_runs 1, max_build_runs 1, allow_full_audit false) — **khong loi**, day la backward-compat mac dinh cho project chua nang cap.
- **File ton tai nhung JSON khong parse duoc, hoac thieu/sai field bat buoc** (schema_version, profile, mode, max_teammates, max_graph_queries, initial_file_budget, max_report_words, max_full_test_runs, max_build_runs, allow_full_audit, suppress_progress_messages): coi runtime la `TOKEN_PROFILE_INVALID` — tam dung `balanced` cho phien lam viec nay, **ghi ro trong bao cao dau tien** rang profile dang invalid va Product Owner can chay `installer/install-team.ps1 -TargetRepo <repo> -Validate` hoac `installer/update-team.ps1 -TargetRepo <repo> -TokenProfile <economy|balanced|deep>` de sua. **Khong tu sua/ghi de file** — day khong phai viec cua agent trong phien lam viec thuong.
- **File hop le**: dung dung `profile`/`mode`/cac field so cua no cho phien lam viec.

## 2. Tich hop voi Lean/Standard/Full (skill `ai-team-mode`)

`max_teammates` cua token-profile la **tran chat hon, khong bao gio long hon** tran mode goc (Lean=1/Standard=3/Full=5, khong tinh Team Lead — xem `docs/modes.md`):

| Profile | mode goc | tran mode goc | tran token-profile (hieu luc thuc te) |
|---|---|---|---|
| economy | lean | 1 | 1 |
| balanced (mac dinh) | standard | 3 | **2** |
| deep | full | 5 | 5 |

Standard mode **goc** (khi khong dung Token Profile) van la toi da 3 teammate — `balanced` chi siet con 2 **trong luc profile do dang hieu luc**. Chon mode qua skill `ai-team-mode` nhu binh thuong, sau do ap dung tran token-profile len tren neu chat hon.

## 3. Graph-first flow co ngan sach

Giu nguyen 100% chinh sach graph-first da co (`docs/graphify-integration.md` muc 7): tim node qua `graphify query`/`path`/`explain` (goi qua MCP tool Graphify da duoc allowlist tuong minh trong `permissions.allow` — xem muc 5, **khong bao gio** dung wildcard hay tool refresh/extract/update) → phan biet node trung ten qua `source_file` → phan biet EXTRACTED/INFERRED/AMBIGUOUS → chi `Read` file graph chi ra → xac minh source that → implementation → test/review → checkpoint refresh (co san, khong doi).

Ngan sach lop tren:

- **`max_graph_queries`**: so lan goi `graphify query`/`path`/`explain` toi da cho **1 task cu the** (khong phai toan phien). Tu dem trong ngu canh lam viec cua task do (khong co co che dem tu dong).
- **`initial_file_budget`**: so file toi da trong shortlist ban dau truoc khi mo rong pham vi. Khong gioi han tong so file doc trong ca task — chi gioi han buoc dau.

**Khong duoc:**
- Dump toan bo `graph.json` vao context.
- Doc toan bo `GRAPH_REPORT.md` trong task thuong (chi trich doan can thiet).
- Quet toan repository truoc khi dung Graphify.
- De nhieu agent doc trung cung mot module ma khong co ly do (kiem tra `TaskList`/bao cao truoc khi giao trung).
- Dung ket qua Graphify thay the xac minh source — EXTRACTED van phai doi chieu source that khi can dong chinh xac; INFERRED/AMBIGUOUS bat buoc xac minh.

## 4. Mo rong shortlist KHONG can doi profile / khong can Product Owner duyet

Duoc tu mo rong Read/Grep vuot `initial_file_budget` khi co bang chung ro rang ve **mot trong** cac dieu kien sau — ghi ro ly do mo rong trong bao cao, **khong can doi profile, khong can hoi Product Owner** (mien la khong chuyen sang full audit hay mo rong toan repository):

- graph missing/invalid/stale (`Get-GraphifyGraphStatus` tra ve khac `GRAPH_OK`);
- file dang dirty (chua checkpoint refresh);
- node ambiguous (nhieu node trung ten, chua phan biet duoc qua `source_file`);
- source mau thuan voi graph;
- test/build that bai, can doc them de sua;
- lien quan bao mat, config/manifest/Gradle/plist/CI-CD, native bridge/reflection/dynamic invocation;
- can file hoac dong chinh xac ma graph khong chi ro du.

## 5. Vuot ngan sach thuc su (khong thuoc muc 4) — bat buoc hoi Product Owner

Khi can vuot mot gioi han ngan sach ma **khong** roi vao dieu kien mo rong hop le o muc 4 (vi du: da dung het `max_graph_queries` nhung van muon query them chi vi tien loi, hoac muon `allow_full_audit` khi profile hien tai la `false`):

1. Neu ro ly do.
2. Xac dinh ro budget nao can mo rong va mo rong bao nhieu.
3. Ghi vao `.ai-team/decision-log.md`.
4. **Dung lai, cho Product Owner duyet** truoc khi tiep tuc — khong tu y vuot.

**Nang profile tam thoi cho 1 task kho** (vi du `economy` → `deep` chi cho task do) la quyet dinh Team Lead **tu lam duoc**, khong can Product Owner duyet truoc — chi can ghi ly do vao `decision-log.md`, giong dung khuon mau nang Lean→Full da co (`ai-team-mode` SKILL.md). Diem khac biet voi muc nay: day la **doi profile** (thay doi tuong minh, minh bach), con muc nay la **vuot ngam** so voi profile dang cong bo — hai truong hop can duoc phan biet ro trong bao cao.

## 6. Ngan/log dai va so lan test/build

- `max_report_words`: gioi han do dai bao cao task/gate (uoc luong, khong dem tuyet doi tung chu). Vuot dang ke → cat bot, tro vao file day du thay vi dan nguyen van. Ap dung dong bo voi Agent Output Contract trong tung `.claude/agents/*.md` — khong bao gio la ly do bo sot loi Critical/Major hoac bang chung bat buoc.
- `suppress_progress_messages` (true o ca 3 profile mac dinh): khong gui ping tien do du thua giua chung, chi bao cao khi co ket qua/moc quan trong.
- **`run-validation.ps1` (v1.2.2 Phase 2)** — wrapper dung chung tai `.claude/scripts/run-validation.ps1`, goi qua:

  ```
  powershell.exe -NoProfile -ExecutionPolicy Bypass -File "<project_root>\.claude\scripts\run-validation.ps1" -Label <field>
  ```

  `<field>` la ten field trong `.claude/validation-commands.json` cua stack hien tai (vd `format`/`analyze`/`test`/`build_debug`/`syntax_check`/`setup`) — **khong co tham so nhan chuoi lenh tuy y**. PASS chi in summary ngan (label/duration/exit_code/log_path); FAIL in them tail gioi han (toi da 100 dong hoac 32KB, da redact secret) — log day du nam o `.ai-team/runtime/logs/**` (khong commit) cho nguoi van hanh kiem tra thu cong khi can. **Gioi han da biet**: cac command dang duong dan tuong doi kieu Unix khong co duoi thuc thi Windows (vd `./vendor/bin/pint`, `./vendor/bin/phpunit` — mot so field cua laravel/wordpress) tra ve `VALIDATION_UNSUPPORTED_COMMAND_SHAPE` (script tu choi doan cach thuc thi an toan) — trong truong hop nay, chay truc tiep qua `Bash` tool nhu quy uoc truoc v1.2.2 (permission.allow khong doi).
- `max_full_test_runs`/`max_build_runs`: so lan chay **full** test suite / build (KHONG tinh test/build co pham vi hep chay trong luc dang sua loi — vd chi chay 1 file test lien quan) toi da cho 1 task truoc khi phai hoi Product Owner neu can chay them — mac dinh 1 lan cuoi (economy/balanced) hoac 2 lan (deep, da duoc Product Owner phe duyet o Phase 1). Duoc phep chay lai khi lan truoc **FAIL va source da duoc sua** kem theo — lan chay lai nay **phai ghi ro trong bao cao** (vi du: "full test lan 2, sau khi sua loi X phat hien o lan 1"). Khong chay lai chi de tao lai cung mot bang chung da co (da PASS roi ma chay lai "cho chac" khong co ly do moi).
- `allow_full_audit`: chi `true` o `deep` — cac profile khac khong duoc tu y quet toan repository "cho chac" du co Graphify hay khong.

## 7. Hien thi trong bao cao

Moi bao cao task/gate phai neu ro **profile dang dung** va bat ky lan **mo rong (muc 4)** hoac **vuot ngan sach da duoc Product Owner duyet (muc 5)** — khong can liet ke chi tiet tung con so budget neu khong co gi bat thuong.

## 8. Tiet kiem context/token (nhac lai, khong doi so voi `docs/modes.md`)

Khong quet toan repo neu task co pham vi cu the. Log dai phai loc truoc khi dua vao bao cao/hoi thoai — chi giu phan loi lien quan. Bao cao suc tich, tro vao file day du thay vi dan toan van.
