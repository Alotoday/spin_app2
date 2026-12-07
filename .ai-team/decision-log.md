<!-- ai-team-framework:generated -->
# Decision Log

Ghi moi quyet dinh kien truc/nghiep vu quan trong va moi phan hoi phe duyet cua Product Owner. Khong ghi tieu tiet vun vat.

Dinh dang moi entry:

```
## <YYYY-MM-DD HH:mm> - <tieu de ngan>
- Gate: <so gate hoac "N/A">
- Quyet dinh: <noi dung>
- Ly do: <ly do>
- Nguoi quyet dinh: <product-owner | team-lead | ten teammate>
```

---

## 2026-07-28 17:10 - Full Mode takeover + tam thoi nang token-profile cho audit
- Gate: 1
- Quyet dinh: Chuyen project-state.json mode "lean" -> "full" theo yeu cau truc tiep cua Product Owner ("dung TeamDevAI Full Mode tiep quan du an"). Tam thoi nang gioi han token-profile cho DUY NHAT task audit nay tu balanced (max_teammates=2, allow_full_audit=false) len tuong duong deep (max_teammates=5, allow_full_audit=true). token-profile.json khong bi sua doi vinh vien - chi ap dung tam thoi trong pham vi task takeover audit nay theo skill ai-team-token-profile muc 5.
- Ly do: Day la buoi tiep quan du an dau tien (current_gate truoc do = 0), Product Owner yeu cau tuong minh Full Codebase Audit bao trum toan bo kien truc/tinh nang/loi/rui ro/baseline test-build - vuot pham vi "mo rong khong can duyet" cua profile balanced (allow_full_audit=false), nhung duoc chinh Product Owner yeu cau truc tiep nen khong can dung lai hoi lai.
- Pham vi thuc te: spawn 3 teammate song song (architect-risk-analyst, qa-test-engineer, reviewer-security), khong dung het tran 5 cua Full mode vi khong can backend-developer/app-frontend-developer/ui-ux-designer cho audit read-only.
- Nguoi quyet dinh: team-lead (theo yeu cau truc tiep product-owner)

## 2026-07-28 17:25 - Nop Gate 1 (Full Codebase Audit takeover)
- Gate: 1
- Quyet dinh: Nop bao cao Gate 1 tai .ai-team/reports/gate-1-20260728-1725.md, chuyen approvals.json gate 1 -> awaiting_owner_approval, cap nhat CLAUDE.md (them muc "Tai lieu du an - spin_app2"), tao .ai-team/takeover-baseline.md, backlog-bugs.md, backlog-features.md. 3 teammate (architect-risk-analyst, qa-test-engineer, reviewer-security) da idle sau khi hoan tat task #1/#2/#3, khong giu chay them.
- Ly do: Hoan tat pham vi audit read-only Product Owner yeu cau; dung lai dung quy tac Gate state machine de cho phe duyet, khong tu chuyen sang Gate 2.
- Nguoi quyet dinh: team-lead

## 2026-07-28 17:35 - Product Owner duyet Gate 1 + quyet dinh minSdk + mo Gate 2
- Gate: 1 -> 2
- Quyet dinh: Product Owner DUYET Gate 1. Ve minSdk: GIU minSdk=24 (khong khoi phuc 23), KHONG commit rieng thay doi nay tai Gate 2, dua vao pham vi trien khai chinh thuc cua Gate 3 sau khi xac minh tuong thich day du voi Flutter/GMA Next-Gen/dependency. Team Lead da revert cac file side-effect KHONG lien quan (pubspec.lock, generated_plugin_registrant.* cua linux/macos/windows) ve nguyen trang qua `git checkout --`, CHI giu lai thay doi minSdk trong android/app/build.gradle.kts (van dang unstaged, chua commit) dung theo yeu cau. Mo Gate 2 voi pham vi lon: loai bo Firebase hoan toan, migrate sang API rieng (app_code=luckyround), App Update feature, AdMob Rewarded one-load/one-show state machine, UMP, GMA Next-Gen SDK, Android 16/API 36 migration. Gate 2 chi doc/phan tich/lap ke hoach, khong sua source.
- Ly do: Yeu cau truc tiep, chi tiet cua Product Owner (13 muc pham vi + 13 muc deliverable).
- Nguoi quyet dinh: product-owner

## 2026-07-28 18:30 - Nop Gate 2 (Firebase removal + API migration + App Update + Ads Next-Gen + Android 16)
- Gate: 2
- Quyet dinh: Nop bao cao Gate 2 tai .ai-team/reports/gate-2-20260728-1830.md, chuyen approvals.json gate 2 -> awaiting_owner_approval. Hop nhat 2 bao cao con (gate2-firebase-api-plan.md task #4, gate2-ads-android-plan.md task #5) + phan Team Lead tu tra cuu web (GMA Next-Gen SDK, UMP version 6.0.0, Android 16 behavior changes, 16KB page size, AGP/JDK). Chot quy uoc thu muc thong nhat lib/services/remote_config + lib/services/ads (thay vi 2 de xuat khac nhau tu 2 sub-agent). Sua lai ket luan Gate 1 ve proguard-rules.pro (BUG-C3 ha xuong Minor/BUG-N21) dua tren bang chung moi tu source Flutter SDK. KHONG xac minh duoc co che --dart-define=USE_NEXT_GEN_SDK=true trong google_mobile_ads chinh thuc - can PO lam ro truoc Gate 3. Phat hien moi R1 Critical: iOS Bundle ID sai (com.example.spinWheel thay vi com.alotoday.luckyround). 2 teammate da idle sau khi hoan tat task #4/#5.
- Ly do: Hoan tat pham vi Gate 2 Product Owner yeu cau; dung lai dung quy tac Gate state machine de cho phe duyet, khong tu tao task Gate 3.
- Nguoi quyet dinh: team-lead

## 2026-07-28 19:00 - Product Owner duyet Gate 2 + tra loi day du 9 cau hoi + mo Gate 3
- Gate: 2 -> 3
- Quyet dinh: DUYET Gate 2. Dinh chinh: USE_NEXT_GEN_SDK xac nhan chinh thuc qua developers.google.com/admob/flutter/android-next (Team Lead da fetch va verify lai, dung); android.suppressUnsupportedCompileSdk CHUA TUNG duoc ap dung vao repo (kiem tra lai git status + grep toan repo, 0 ket qua) - chi la 1 phuong an neu trong van ban bao cao, khong phai thay doi that, da ghi ro trong ADDENDUM bao cao Gate 2, khong can hoan nguyen gi. 9 quyet dinh chinh: (1) Gate 3 CHI Android, iOS -> backlog DEFERRED_IOS, Bundle ID du kien sau nay com.alotoday.luckyround; (2) google_mobile_ads 9.0.0 + USE_NEXT_GEN_SDK=true moi run/build; (3) initPoint=3 (chi cho cai dat moi, KHONG reset diem user hien co), primaryColor/defaultLanguage/theme = local default, KHONG lay tu API; (4) AdMob publisher Android chinh thuc = 8286460050735630 (pub-8286460050735630) - PHAT HIEN MAU THUAN: AndroidManifest.xml hien dang co ca-app-pub-3671223354020315~4990318161, KHAC voi gia tri PO cung cap, can Gate 3 xac minh lai truoc khi sua; (5) chap nhan 1 diem/phien, khong daily cap, khong cooldown xuyen phien; (6) PRELOAD MOT LAN MOI PHIEN (khong phai lazy-load); (7) Dart SDK nang >=3.10.0, package_info_plus ^8.3.1 (khong dung 9.x/10.x); (8) AGP 8.10.0/Gradle wrapper 8.11.1/JDK17/NDK 28.0.13004108, khong dung suppressUnsupportedCompileSdk; (9) dong y xoa google-services.json + toan bo Firebase, khong rewrite git history. Mo Gate 3 (current_gate=3, gate_status=draft) de trien khai code that.
- Ly do: Yeu cau truc tiep, chi tiet cua Product Owner sau khi xem bao cao Gate 2.
- Nguoi quyet dinh: product-owner

## 2026-07-29 00:30 - Nop Gate 3 (implementation Firebase removal + API + Ads Next-Gen + Android 16)
- Gate: 3
- Quyet dinh: Nop bao cao Gate 3 tai .ai-team/reports/gate-3-20260729-0030.md, chuyen approvals.json gate 3 -> awaiting_owner_approval. 3 teammate (backend-gate3, frontend-gate3, qa-gate3) da hoan tat 7 task (#6-#12), tat ca da idle. Build debug/release APK/release AAB PASS THAT lan dau tien trong lich su du an. 37/37 test pass (du an truoc do 0 test). Next-Gen SDK xac nhan qua dependency tree + classes.dex that. BLOCKER CRITICAL con lai: mismatch AdMob App ID (Manifest publisher 3671223354020315 vs AppConfig publisher 8286460050735630 PO cung cap) - KHONG tu sua, can PO xac nhan gia tri dung truoc khi tuyen bo Rewarded production-ready. Team Lead da tu xac minh doc lap nhieu claim quan trong tren source/artifact that truoc khi tong hop (khong chi tin loi agent). KHONG tu mo Gate 4.
- Ly do: Hoan tat pham vi Gate 3 Product Owner yeu cau; dung lai dung quy tac Gate state machine de cho phe duyet.
- Nguoi quyet dinh: team-lead

## 2026-07-29 (tiep) - Mo Gate 3.1: sua AdMob App ID + hoan tat xac minh release
- Gate: 3 (sub-phase 3.1, khong tao gate moi trong approvals.json vi framework chi co 4 gate co dinh)
- Quyet dinh: PO CHUA duyet Gate 3. Xac nhan App ID dung: ca-app-pub-8286460050735630~1889653319 (publisher 8286460050735630), App ID cu (publisher 3671223354020315) la SAI. Da dinh chinh cau ket luan trong bao cao Gate 3 theo dung yeu cau PO. Da quet repo xac nhan App ID cu chi con o AndroidManifest.xml (can sua) va 1 test-case dung lam vi du format (khong can sua). Da phat hien moi truong co san: Android SDK day du (build-tools 34-36.1), emulator Pixel_9_API_36_16K DANG CHAY (Android 16/API 36, ho tro 16KB), mang goi duoc that toi api.huongnguyenads.com (health/live tra 200). Tao task #13 (backend: sua App ID + build script PowerShell + rebuild + hash/fingerprint + verify aapt2) va #14 (QA: bundletool AAB 16KB + goi API that debug/release + runtime test tren emulator that + tai xac minh Firebase/Next-Gen tren artifact moi).
- Ly do: Yeu cau truc tiep, rat chi tiet cua Product Owner (9 muc) sau khi xem bao cao Gate 3.
- Nguoi quyet dinh: product-owner

## 2026-07-29 01:30 - Hoan tat Gate 3.1, nop bao cao cuoi, dung cho duyet
- Gate: 3 (sub-phase 3.1)
- Quyet dinh: Task #13 (sua App ID + rebuild) va #14 (bundletool/API that/runtime Android 16/tai xac minh Firebase-NextGen) da hoan tat, checkpoint hop le. Nop bao cao .ai-team/reports/gate-3.1-20260729-0130.md thay the ket luan cu. KET QUA CHINH: App ID da dung, artifact rebuild verify day du (hash/chu ky/16KB/Next-Gen/Firebase sach), da goi API that (debug+release) va test runtime that tren emulator Android 16 (12 PASS/0 FAIL/4 khong kiem duoc do du lieu server). BLOCKER DUY NHAT CON LAI: API production tra ads.units RONG - can Product Owner cau hinh Rewarded Ad Unit tren Admin/AdMob console, khong phai loi code. Da bo sung tool/bin/ vao .gitignore (khong commit bundletool 32MB).
- Su co ky thuat: shared TaskList bi RESET giua chung (mat toan bo task #1-14 khoi danh sach), la gioi han da biet cua Agent Team khi resume phien. KHONG anh huong ket qua cong viec - da doi chieu task-checkpoints.md + file/hash tren dia, khop hoan toan bao cao cac agent. Khong yeu cau lam lai bat ky phan nao.
- Ly do: Hoan tat pham vi Gate 3.1 Product Owner yeu cau; dung lai dung quy tac Gate state machine de cho phe duyet, khong tu mo Gate 4.
- Nguoi quyet dinh: team-lead

## 2026-07-29 (autonomous) - Product Owner uy quyen AUTONOMOUS UNTIL COMPLETE, hoan tat Gate 4
- Gate: 3 (tu duyet noi bo) -> 4
- Quyet dinh: Product Owner uy quyen Team Lead tu dong dieu phoi den khi hoan tat, khong bao cao trung gian, tu duyet Gate 3.1 va mo Gate 4. Da thuc hien: (1) them ConsentDebugSettings debugGeography=EEA cho kDebugMode trong consent_gateway.dart (Team Lead tu sua truc tiep, verify analyze/test khong doi); (2) spawn qa-gate4 chay toan bo test matrix Gate 4 - ket qua test 39->52 (+13), 0 loi can sua trong pham vi, lap duoc 3/8 khoang trong Gate 3.1 (App Update force/optional that, timeout/DNS that, UMP EEA consent form that lan dau); 5 muc con lai khong kiem duoc do MOI TRUONG (emulator dung chung, het RAM/dia) khong phai san pham; (3) Team Lead tu xac minh hash APK/AAB cuoi cung khop bao cao QA; (4) tao 3 commit local ro rang (khong push): app-layer Firebase-removal+API+Ads rewrite, Android toolchain+AdMob AppID fix, build script+docs. Working tree con lai chi con file framework/docs co truoc phien lam viec nay (.ai-team/, .claude/, .mcp.json, .graphifyignore, CLAUDE.md, docs/openapi.yaml, docs/ADMOB_REMOTE_CONFIG_API_FLUTTER.md, graphify-out/) - co y khong commit, thuoc quyet dinh rieng cua Product Owner.
- BLOCKER DUY NHAT CON LAI (OWNER_ACTION_REQUIRED, da bao truoc boi PO): API production tra ads.units rong, tai lap nhieu lan voi nhieu build_number khac nhau - can cau hinh Rewarded Ad Unit tren Admin/AdMob cho publisher 8286460050735630.
- Ly do: Yeu cau truc tiep cua Product Owner, uy quyen tu dong hoa toan bo quy trinh con lai.
- Nguoi quyet dinh: product-owner (uy quyen), team-lead (thuc thi)

## 2026-07-29 03:30 - Product Owner DUYET Gate 4, chot du an, ban giao
- Gate: 4
- Quyet dinh: DUYET bao cao cuoi voi ket luan CONDITIONAL READY FOR OWNER UPLOAD (Source=PASS, Artifact=PASS, Production Rewarded=BLOCKED_CONFIG/OWNER_ACTION_REQUIRED). Giu nguyen APK/AAB hien tai (SHA-256 APK 35a439bf342770d289cedd8fe67dc3b975d61d6784fc82a737a3f5abbd13f3be, AAB b71672cca7ce03807118058b3c59769fbe451a78bdb6e5b619955c3981768667) lam artifact PHAT HANH CUOI CUNG - KHONG rebuild chi vi Admin duoc bo sung Rewarded Ad Unit (co che cache/TTL runtime se tu nhan cau hinh moi qua API, khong can rebuild/resign). Production Rewarded van O trang thai BLOCKED_CONFIG/OWNER_ACTION_REQUIRED cho toi khi Product Owner tu cau hinh Admin/AdMob.
- Cong viec con lai la cua Product Owner: cau hinh Rewarded Ad Unit tren AdMob (publisher 8286460050735630) + gan vao Admin cho luckyround/android/release; xac nhan lai API; review 3 commit local (5cebb0d, 5727ae6, f43bf70); tu git push; tu upload AAB len Google Play Console. AI team KHONG thuc hien 4 buoc nay.
- Du an duoc BAN GIAO lai cho Product Owner tu day. Team Lead dung hoan toan, khong tao Gate moi, khong sua source, khong rebuild, khong commit them, khong push, khong upload.
- Nguoi quyet dinh: product-owner
