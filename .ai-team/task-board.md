<!-- ai-team-framework: task board cho che do AUTONOMOUS UNTIL COMPLETE (Gate 4), thay the phu thuoc vao shared TaskList de tranh su co reset da gap o Gate 3.1 -->
# Task Board — Gate 4 Autonomous Execution

Bat dau: 2026-07-29. Che do: Product Owner uy quyen chay tu dong den khi hoan tat, chi bao cao 1 lan cuoi. Khong hoi lai Product Owner tru khi gap quyet dinh khong the suy ra duoc va co the lam sai san pham/mat du lieu.

## Trang thai API production (kiem tra ngay dau Gate 4)

`POST /api/v1/config` that, `environment=release`: `ads.units = []` (RONG), `ads.enabled=true`, `access.status=not_required`, `app_update.decision=off`. Van chua co Rewarded unit tren Admin/AdMob. Day la OWNER_ACTION_REQUIRED da duoc Product Owner luong truoc trong chi dao - tiep tuc hoan tat moi phan khong phu thuoc, khong dung lai hoi.

## G4-1 [backend] Bo sung UMP debug-geography test hook (trong pham vi UMP)
- Kiem tra ConsentGateway (lib/services/ads/consent_gateway.dart) da co ConsentDebugSettings/debugGeography chua. Neu chua, them (chi kDebugMode) de QA test duoc nhanh "consent required" that qua co che chinh thuc cua SDK (khong phai gia lap response).
- Khong doi logic production.

## G4-2 [qa] Chay Gate 4 test matrix day du — DA XONG (2026-07-29 02:40)

Ket qua: `.ai-team/reports/gate4-qa-final-report.md`. Checkpoint: `task_id: G4-2`.
Tom tat: analyze 42/0/0 giu nguyen, test **52/52** (them 13 test), APK+AAB release rebuild sach (hash o muc 8 bao cao).
0 POLICY_BLOCKER, 0 loi Critical/Major trong ma nguon, **0 dong business logic bi sua**.
Da lap khoang trong Gate 3.1: nhanh App Update force/optional + back (10 widget test), timeout/DNS that (3 socket test),
va **consent form EEA that da hien duoc lan dau** (gdprApplies=1, consent_status=REQUIRED, is_pub_misconfigured=false).
Con **5 muc khong kiem duoc** (D6/D7/D8/F7/F8) — nguyen nhan hoan toan la moi truong (emulator dung chung + host het RAM/dia C: con 1.55GB), khong phai gioi han san pham.
**OWNER_ACTION van con**: `ads.units=[]` o release (tai lap 4/4 lan) → khong duoc tuyen bo production ready.

<details><summary>Pham vi goc</summary>
- Xac nhan lai nhanh: build/test/analyze con dung nhu Gate 3.1 (39/39, 42/0).
- API: thu goi that voi build_number khac nhau (vd "1", "999", "0") xem server co doi app_update.decision theo version khong (day la request THAT, chi doi input hop le, khong fake response) - ghi lai ket qua that.
- API: test timeout (giam timeout client tam thoi trong test hoac dung network throttling / vo hieu DNS tam thoi qua host that khong ton tai de mo phong that - ghi ro phuong phap), offline (tat wifi/data qua adb), malformed response (dung test unit voi payload dut/sai kieu - da co tu Gate 3.1, chi chay lai xac nhan), ads disabled/kill-switch neu server ho tro field rieng (doi chieu lai schema).
- UMP: dung ConsentDebugSettings(debugGeography: EEA) tren debug build (sau G4-1) de test that nhanh "consent required" + Privacy choices xuat hien dung dieu kien.
- Android 16 rieng: edge-to-edge that tren emulator (kiem status/nav bar khong bi che noi dung), predictive back that (vuot PopScope/WidgetsBindingObserver da sua o Gate 3), large-screen neu co AVD tablet (QA_Tablet_API36 da co san).
- AdMob policy audit cuoi cung theo checklist Product Owner (muc 7 chi dao), phan loai POLICY_BLOCKER/RISK/BEST_PRACTICE/OWNER_ACTION.
- Sua loi trong pham vi neu phat hien (Firebase/API/AppUpdate/UMP/Rewarded/Android16/NextGen/build/test/policy/UI truc tiep lien quan) - co bang chung + test truoc khi sua.
- Sau khi sua xong: chay lai tool/build_android_release.ps1 tu dau (clean state), ghi lai hash/fingerprint/kich thuoc artifact cuoi cung.
- KHONG tu tao Rewarded production ID, KHONG dung sample ID lam fallback release, KHONG tu bam xem het rewarded that nhieu lan.
</details>

## G4-3 [teamlead] Tong hop bao cao cuoi cung duy nhat — DA XONG (2026-07-29 03:00)
Bao cao: .ai-team/reports/gate-4-FINAL-20260729-0300.md. 3 commit local: 5cebb0d, 5727ae6, f43bf70.

## TRANG THAI CUOI CUNG (2026-07-29 03:30) — Product Owner da DUYET, du an BAN GIAO

| Hang muc | Trang thai |
|---|---|
| Source implementation | **PASS - DONG** |
| Release artifact (APK/AAB) | **PASS - DONG, CHOT LAM ARTIFACT PHAT HANH CUOI** (SHA-256: APK 35a439bf.../AAB b71672cc...) |
| Production Rewarded configuration | **BLOCKED_CONFIG / OWNER_ACTION_REQUIRED - MO, thuoc Product Owner** |
| 5 muc UI chua xac nhan truc quan | Ghi nhan, khong phai blocker, Product Owner tu kiem tra them neu muon |

Du an da duoc Product Owner duyet va ban giao. AI team DUNG HOAN TOAN tu day: khong Gate moi, khong sua source, khong rebuild, khong commit them, khong push, khong upload Google Play. Cac buoc con lai (cau hinh AdMob Admin, xac nhan API, review commit, push, upload) do Product Owner tu thuc hien.
