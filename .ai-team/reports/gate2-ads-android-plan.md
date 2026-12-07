# Gate 2 — Rewarded Ad State Machine + UMP + AdMob Policy + Android 16/API 36

- **Task**: #5 `[gate:2]`
- **Agent**: architect-risk-analyst
- **Ngày**: 2026-07-28
- **Token profile**: `balanced` (mode `standard`, `max_report_words=1200` áp cho SendMessage, không áp cho báo cáo gate này)
- **Chế độ làm việc**: READ-ONLY. Không sửa source, không nâng dependency, không chạy build. Mọi kết luận dưới đây là **phân tích tĩnh**; các mục cần chạy lệnh thật được đánh dấu rõ `[cần Gate 3 xác minh]`.
- **Ràng buộc từ Product Owner đã áp dụng**: `minSdk = 24` giữ nguyên, không đổi trong Gate 2.

## 0. Nguồn dữ liệu đã đọc

| File | Vai trò |
|---|---|
| `lib/widgets/button_ads_widget.dart` | `AdsManager` + `ButtonAdsWidget` (toàn bộ logic ads) |
| `lib/widgets/dialog_watch_ad_widget.dart` | Dialog xác nhận xem ad |
| `lib/features/user_point/screens/point_screen.dart` | Nơi duy nhất dùng `ButtonAdsWidget` |
| `lib/features/user_point/repositories/user_point_repository.dart` | Cộng/trừ điểm |
| `lib/features/activity/screen/activity_spin_screen.dart` | Gating spin theo điểm (mẫu chung cho 4 spin screen) |
| `lib/main.dart` | Startup sequence |
| `lib/l10n/en.json`, `lib/l10n/vi.json` | Copy nút/dialog phục vụ policy audit |
| `android/app/build.gradle.kts`, `android/build.gradle.kts`, `android/settings.gradle.kts`, `android/gradle.properties`, `android/gradle/wrapper/gradle-wrapper.properties` | Cấu hình build thật |
| `android/app/src/main/AndroidManifest.xml`, `res/values/styles.xml`, `MainActivity.kt` | Cấu hình runtime Android |
| `ios/Runner/Info.plist` | Đối chiếu AdMob iOS |
| `docs/openapi.yaml`, `docs/ADMOB_REMOTE_CONFIG_API_FLUTTER.md` | Contract remote config (đọc trực tiếp) |
| `C:\src\flutter\packages\flutter_tools\gradle\src\main\kotlin\FlutterExtension.kt` + `FlutterPlugin.kt` | Nguồn thật của `flutter.compileSdkVersion` / proguard injection |
| pub cache `google_mobile_ads-5.3.1/lib/google_mobile_ads.dart` + `lib/src/ump/*` | Xác minh API UMP (bản 6.0.0 không có trong cache local) |

---

## 1. Audit sâu implementation Rewarded ad hiện tại

### 1.1 Bảng xác nhận (có/không) — dựa trên code thật

| Hạng mục | Kết quả | Bằng chứng |
|---|---|---|
| `MobileAds.instance.initialize()` được gọi | **KHÔNG** ở bất kỳ đâu | grep `MobileAds\|initialize(\|RequestConfiguration\|testDeviceIds` trên toàn `lib/` → 0 match. Xác nhận lại phát hiện Gate 1. |
| UMP / ConsentInformation / ConsentForm | **KHÔNG** | cùng grep trên, 0 match |
| Retry sau load fail | **CÓ**, không có trần | `button_ads_widget.dart:56-71` — `onAdFailedToLoad` tạo `Timer(adWaitingTime * retryCount)` rồi `retryCount++`, đệ quy vô hạn |
| Preload lại sau dismiss | **CÓ** | `button_ads_widget.dart:83-97` — `onAdDismissedFullScreenContent` → `Future.delayed(adInterval)` → `loadRewardedAd()` |
| Preload lại sau show-failure | **KHÔNG** (vì thiếu hẳn callback) | không có `onAdFailedToShowFullScreenContent` trong `FullScreenContentCallback` (chỉ có `onAdShowed...` và `onAdDismissed...`, dòng 79-98) |
| Preload lại sau khi nhận reward | **CÓ**, gián tiếp qua dismiss | reward → user đóng ad → `onAdDismissed` → reload |
| Nhiều `RewardedAd` instance song song | **CÓ RỦI RO** | `loadRewardedAd()` chỉ guard bằng `_rewardedAd.value != null` (dòng 34). Trong khoảng thời gian đang load (value vẫn `null`), lời gọi thứ hai vẫn đi thẳng vào `RewardedAd.load`. Đường gọi đồng thời thật sự tồn tại: `Timer` retry + `Future.delayed` reload sau dismiss có thể chồng nhau. **KHÔNG có cờ `isLoading`.** |
| Reset cờ load/show khi resume | **KHÔNG** | không có `WidgetsBindingObserver` / `didChangeAppLifecycleState` trong toàn `lib/` |
| Cờ "đã show trong phiên" | **KHÔNG tồn tại** | `showRewardedAd` (dòng 77) không có guard nào ngoài `_rewardedAd.value != null` |
| Tách Ad Unit ID test cho debug | **KHÔNG** | `flutter/foundation.dart` được import (dòng 5) nhưng `kDebugMode` không được dùng; ad unit lấy thẳng từ `SystemConfigStorage` (Firestore) cho cả debug lẫn release |
| Cộng thưởng đúng callback | **CÓ** (đúng) | `onUserEarnedReward` (dòng 100-102) là nơi duy nhất gọi `onReward()`; không có nơi nào cộng điểm trước |
| Chống cộng thưởng 2 lần | **KHÔNG có guard** | không có cờ `rewardGranted`; phụ thuộc hoàn toàn vào SDK gọi callback đúng 1 lần |
| Chống double-tap trên nút xem ad | **KHÔNG** | `DialogWatchAdWidget` `ElevatedButton(onPressed: onWatchAd)` (dialog dòng 68) không bị disable sau lần bấm đầu |
| Load ở startup | **CÓ** | `main.dart:28` `await AdsManager.init()` → `loadRewardedAd()` ngay khi cold start, trước cả `runApp` |

### 1.2 Lỗi/rủi ro bổ sung phát hiện trong lần đọc này (chưa nêu ở Gate 1)

| ID | Mức | Mô tả | Vị trí |
|---|---|---|---|
| ADS-A1 | Major | **Double-tap làm pop 2 lần**: `onWatchAd` gọi `Navigator.of(context).pop()` rồi `await _watchAds()`. Nút không bị vô hiệu hoá sau lần bấm đầu → bấm nhanh 2 lần sẽ pop dialog **và** pop luôn bottom sheet `PointScreen`, đồng thời gọi `showRewardedAd` 2 lần. | `button_ads_widget.dart:146-161`, `dialog_watch_ad_widget.dart:68` |
| ADS-A2 | Major | `AdsManager.init()` được `await` ở `main.dart:28` nhưng `loadRewardedAd()` **resolve trước khi ad thật sự load xong** (`RewardedAd.load` trả về khi request được gửi, kết quả về qua callback) → `await` này chỉ làm chậm startup mà không đảm bảo gì. | `main.dart:28`, `button_ads_widget.dart:19-24` |
| ADS-A3 | Major | `showDialog(...)` **không được await**; ngay sau đó nhánh `else { await widget.onCaculate() }` chạy trong khi dialog còn mở. Hiện vô hại vì `onCaculate` là `() async {}` ở `point_screen.dart:185`, nhưng là bẫy khi có callback thật. | `button_ads_widget.dart:147-168` |
| ADS-A4 | Major | `AdsManager.instance` là `_instance!` — **null assertion**. Nếu `ButtonAdsWidget` được build trước khi `AdsManager.init()` xong (hoặc `init()` bị bỏ khi refactor startup), app crash `Null check operator used on a null value` tại `button_ads_widget.dart:137`. | `button_ads_widget.dart:17, 137, 214` |
| ADS-A5 | Major | `retryCount` **không bao giờ giảm/không có trần** và `adWaitingTime` mặc định 10s → chuỗi delay 10s, 20s, 30s… vô hạn suốt vòng đời process khi mạng lỗi. Vi phạm cả `max_retry`/`retry_delay_sec` của API contract. | `button_ads_widget.dart:56-71` |
| ADS-A6 | Minor | Widget UI truy cập trực tiếp field private `AdsManager.instance._rewardedAd` (hợp lệ về cú pháp Dart vì cùng file) → **khoá cứng manager và widget vào chung một file**, cản trở tách module. | `button_ads_widget.dart:137, 214` |
| ADS-A7 | Minor | `print('Rewarded ad not ready')` — logging bằng `print` trong production. | `button_ads_widget.dart:105` |
| ADS-A8 | Minor | `LAST_AD_TIME` được ghi bằng `DateTime.now().toString()` (không phải ISO/epoch, không await) nhưng **không có nơi nào đọc lại** → cooldown chưa được thực thi. | `button_ads_widget.dart:248` |
| ADS-A9 | Minor | `_rewardedAd` khai báo `ValueNotifier` không `final`, và **không bao giờ được `dispose()`**. | `button_ads_widget.dart:26` |

### 1.3 Đối chiếu với yêu cầu MỚI của Product Owner

Định nghĩa phiên (PO chốt): phiên bắt đầu khi **cold start / process mới**; `background → resume` **không** tạo phiên mới.

| Yêu cầu PO | Hiện trạng | Khoảng cách |
|---|---|---|
| Initialize tối đa 1 lần/phiên | Chưa initialize lần nào | Phải **thêm mới** `MobileAds.instance.initialize()` có guard 1 lần |
| `RewardedAd.load` tối đa 1 lần/phiên | Load ở startup + retry vô hạn + reload sau mỗi dismiss | **Vi phạm nặng** — phải xoá toàn bộ đường reload |
| `RewardedAd.show` tối đa 1 lần/phiên | Không giới hạn, show được bao nhiêu lần tuỳ số lần load thành công | **Vi phạm** — phải thêm `showAttemptedThisSession` |
| KHÔNG retry | Có retry backoff vô hạn | **Vi phạm** — xoá `_retryTimer`, `retryCount` |
| KHÔNG preload lại trong mọi trường hợp | Có preload sau dismiss | **Vi phạm** — xoá `Future.delayed → loadRewardedAd()` |
| KHÔNG có `Timer` retry/backoff | Có `Timer` (dòng 28, 58) | **Vi phạm** — xoá `dart:async Timer` |

**Kết luận mục 1**: `AdsManager` hiện tại đối lập gần như hoàn toàn với mô hình one-load/one-show. Không thể "vá" bằng vài dòng; cần viết lại phần manager (giữ nguyên UI widget).

---

## 2. Thiết kế state machine one-load/one-show theo phiên

### 2.1 Nơi đặt — đề xuất và lý do

**Đề xuất: tạo file mới `lib/core/ads/rewarded_ad_session.dart`, KHÔNG refactor tại chỗ `AdsManager`.**

Lý do:
1. `button_ads_widget.dart` hiện chứa **cả** manager lẫn widget, và widget đọc field private của manager (ADS-A6). Tách file buộc phải chuyển `_rewardedAd` thành API công khai — đó chính là điều ta muốn (widget chỉ nên nghe một `ValueNotifier<RewardedAdPhase>`, không nên cầm `RewardedAd`).
2. Gate 2 song song (task #4) đang thiết kế `lib/core/ads_remote/**` theo `docs/ADMOB_REMOTE_CONFIG_API_FLUTTER.md` §9. Đặt ads session cạnh đó giữ ranh giới module nhất quán và **tránh đụng file** giữa hai developer: frontend giữ `lib/widgets/button_ads_widget.dart`, backend/core giữ `lib/core/ads/**`.
3. Giữ `AdsManager` cũ trong `button_ads_widget.dart` như một shim mỏng sẽ tạo hai nguồn sự thật. Đề xuất **xoá hẳn `AdsManager`** và đổi 4 điểm gọi (`main.dart:28`, `button_ads_widget.dart:137/214/247`).

File ownership đề xuất cho Gate 3:

| File | Owner |
|---|---|
| `lib/core/ads/rewarded_ad_session.dart` (mới) | backend-developer |
| `lib/core/ads/consent_gateway.dart` (mới, mục 3) | backend-developer |
| `lib/core/ads/ad_unit_resolver.dart` (mới, mục 5) | backend-developer |
| `lib/widgets/button_ads_widget.dart`, `lib/widgets/dialog_watch_ad_widget.dart`, `lib/features/user_point/screens/point_screen.dart` | app-frontend-developer |
| `lib/main.dart` | **tuần tự hoá** — backend sửa trước (startup sequence), frontend không đụng |

### 2.2 State cần có

```
enum RewardedPhase { idle, consentPending, loading, ready, showing, consumed, unavailable }
```

| State | Kiểu | Ý nghĩa | Reset khi nào |
|---|---|---|---|
| `_initAttemptedThisSession` | `bool` | đã gọi `MobileAds.instance.initialize()` chưa | **không bao giờ** trong đời process |
| `_loadAttemptedThisSession` | `bool` | đã gọi `RewardedAd.load` chưa | **không bao giờ** |
| `_showAttemptedThisSession` | `bool` | đã gọi `RewardedAd.show` chưa | **không bao giờ** |
| `_isLoading` | `bool` | đang chờ callback load | khi có `onAdLoaded`/`onAdFailedToLoad` |
| `_isShowing` | `bool` | ad đang hiển thị | khi `onAdDismissed`/`onAdFailedToShow` |
| `_rewardGranted` | `bool` | đã cộng thưởng cho lần show này chưa | **không bao giờ** |
| `_rewardedAd` | `RewardedAd?` | instance duy nhất | set `null` ngay sau `show()`, sau dismiss, sau show-fail |
| `phase` | `ValueNotifier<RewardedPhase>` | nguồn duy nhất cho UI | theo transition |

### 2.3 Cách xác định "phiên" đúng nghĩa trong Flutter

- Dùng **`static final` field trên một class singleton** (`static final RewardedAdSession instance = RewardedAdSession._();`). Trong Dart, static field được khởi tạo lazily **một lần cho mỗi isolate** và sống đến khi process chết. Cold start = process mới = isolate mới = cờ sạch. `background → resume` giữ nguyên process → cờ giữ nguyên. Đây chính xác là ngữ nghĩa PO yêu cầu.
- **KHÔNG** dùng `WidgetsBindingObserver` / `AppLifecycleState.resumed` để reset bất kỳ cờ nào. **KHÔNG** dùng `initState` của widget để reset (widget bị rebuild/remount khi mở lại bottom sheet).
- **KHÔNG** persist các cờ này vào `SharedPreferences` — persist sẽ biến "1 lần/phiên" thành "1 lần/lượt cài đặt", sai yêu cầu.
- **Giới hạn đã biết cần ghi vào decision log**: nếu Android **kill process** khi app ở background rồi user quay lại, đó là process mới → theo định nghĩa PO đó là **phiên mới**, ads được phép load/show lại 1 lần nữa. Đây là hệ quả không tránh được của định nghĩa "phiên = process". Nếu PO muốn siết chặt hơn (ví dụ 1 lần/ngày), phải dùng `daily_cap` từ API (`docs/ADMOB_REMOTE_CONFIG_API_FLUTTER.md` §5.3) chứ không phải cờ session. **OWNER_ACTION_REQUIRED**.

### 2.4 Đảm bảo cờ được set TRƯỚC khi gọi SDK (chống double-call/race)

Nguyên tắc: **mọi cờ `*AttemptedThisSession` phải được gán trong đoạn code đồng bộ, trước câu `await` đầu tiên.** Dart chạy đơn luồng theo isolate: nếu không có `await` xen giữa lúc kiểm tra và lúc gán, không thể có lời gọi thứ hai chen vào.

```
Future<void> loadOnce() async {
  if (_loadAttemptedThisSession) return;   // check
  _loadAttemptedThisSession = true;        // set — KHÔNG có await ở giữa
  _isLoading = true;
  phase.value = RewardedPhase.loading;
  await RewardedAd.load(...);              // await đầu tiên nằm SAU khi đã set cờ
}
```

Sai lầm phải tránh (mẫu hiện tại đang mắc): `if (_rewardedAd.value != null) return;` rồi mới `await RewardedAd.load(...)` — giữa hai lệnh, `_rewardedAd.value` vẫn `null` trong suốt thời gian load, nên guard vô tác dụng.

Áp dụng y hệt cho `showOnce()` và `initializeOnce()`.

### 2.5 State machine (transition đầy đủ)

```
idle
 ├─ user tap "Xem quảng cáo" (thao tác chủ động, bắt buộc)
 │    ├─ _showAttemptedThisSession == true  → BLOCKED (telemetry ad_blocked_session_cap), giữ nguyên consumed
 │    ├─ consent chưa sẵn sàng / canRequestAds == false → unavailable (telemetry ad_blocked_consent)
 │    ├─ config không cho load (mục 5) → unavailable (telemetry ad_blocked_server)
 │    └─ ngược lại → loading
loading
 ├─ onAdLoaded          → ready        (telemetry ad_loaded)
 └─ onAdFailedToLoad    → unavailable  (telemetry ad_load_failed) — KHÔNG retry, KHÔNG Timer, TRẠNG THÁI CUỐI
ready
 └─ showOnce() [đặt _showAttemptedThisSession = true trước khi gọi show()] → showing (telemetry ad_show_requested)
showing
 ├─ onAdShowedFullScreenContent      → giữ showing; _rewardedAd = null (không dispose ở đây)
 ├─ onAdImpression                   → telemetry ad_impression
 ├─ onUserEarnedReward               → nếu !_rewardGranted: _rewardGranted = true; addPoint(1); telemetry reward_earned
 ├─ onAdFailedToShowFullScreenContent→ ad.dispose(); consumed; KHÔNG cộng thưởng; KHÔNG retry (telemetry ad_show_failed)
 └─ onAdDismissedFullScreenContent   → ad.dispose(); consumed (telemetry ad_dismissed)
consumed / unavailable  → TRẠNG THÁI CUỐI của phiên. Mọi tap sau đó no-op.
```

Quy tắc bổ sung bắt buộc:
- **Dismiss trước khi earned**: `onUserEarnedReward` không được gọi → `_rewardGranted` vẫn `false` → **không cộng điểm**. Đạt yêu cầu tự nhiên vì chỉ có một nơi cộng điểm.
- **Show fail**: không cộng thưởng, không retry, không load lại.
- **Chỉ show sau thao tác chủ động của user**: không gọi `showOnce()` từ `initState`, `main()`, hay bất kỳ callback tự động nào. `require_user_action` từ API phải được kiểm tra và, nếu `true`, thêm assert/guard runtime.
- **Chống double-tap ở UI** (bổ sung cho guard ở manager): dialog phải chuyển nút sang disabled + spinner ngay khi bấm lần đầu (sửa ADS-A1).
- **Không chạy điều hướng UI trong `onUserEarnedReward`**: chỉ cộng điểm + đặt cờ; hành động tiếp theo (nếu có) thực hiện trong `onAdDismissedFullScreenContent`. Điều này sửa luôn vấn đề "reward dialog không await" nêu ở Gate 1.
- `dispose()` `RewardedAd` **đúng một lần**: chỉ ở `onAdDismissed` hoặc `onAdFailedToShow` (hai nhánh loại trừ nhau).

### 2.6 Ảnh hưởng UX cần PO xác nhận

Với one-load/one-show + spin bị chặn khi `point <= 0` (`activity_spin_screen.dart:231, 392`), người dùng hết điểm chỉ kiếm được **tối đa 1 điểm mỗi phiên**, tức **1 lượt quay mỗi phiên**. Nếu load thất bại (mạng yếu), người dùng **không có cách nào** kiếm điểm cho tới khi kill app và mở lại. → **OWNER_ACTION_REQUIRED**: PO cần xác nhận chấp nhận trade-off này, hoặc cấp điểm miễn phí tối thiểu/ngày.

---

## 3. UMP integration sequence

### 3.1 Package — đã xác minh, KHÔNG cần package riêng

- `pubspec.yaml` khai báo `google_mobile_ads: ^6.0.0`; `pubspec.lock` khoá **6.0.0**.
- Bản 6.0.0 **không có** trong pub cache máy này (cache chỉ có 5.1.0 và 5.3.1), nên không kiểm tra trực tiếp được export list của 6.0.0.
- **Đã kiểm tra trực tiếp bản 5.3.1** (`google_mobile_ads-5.3.1/lib/google_mobile_ads.dart`): package **đã export sẵn UMP**:
  `src/ump/consent_request_parameters.dart`, `src/ump/consent_information.dart`, `src/ump/consent_form.dart`, `src/ump/form_error.dart`.
  API có: `ConsentInformation.instance.requestConsentInfoUpdate(params, onSuccess, onFailure)`, `isConsentFormAvailable()`, `getConsentStatus()`, `canRequestAds()`, `getPrivacyOptionsRequirementStatus()`; `ConsentForm.loadAndShowConsentFormIfRequired(...)`, `ConsentForm.showPrivacyOptionsForm(...)`; `ConsentRequestParameters`, `ConsentDebugSettings`, `DebugGeography`, `PrivacyOptionsRequirementStatus`.
- **Kết luận**: package `user_messaging_platform` riêng **không cần thêm**. UMP nằm trong `google_mobile_ads`, đã có từ ≤5.3.1, và 6.0.0 (bản mới hơn) gần như chắc chắn giữ nguyên.
- `[cần Team Lead xác minh]` — xác nhận trên tài liệu chính thức Google/changelog `google_mobile_ads` rằng 6.0.0 giữ nguyên các export UMP trên và không đổi signature. Tôi không có Internet nên không kiểm chứng được bản 6.0.0.

### 3.2 Thứ tự bắt buộc (startup sequence đề xuất cho `main.dart`)

```
1. WidgetsFlutterBinding.ensureInitialized()
2. SharedPreferences / EasyLocalization / storage  (giữ nguyên)
3. Remote config: POST /api/v1/config  → adsEnabled, access.status, units.rewarded   [task #4]
4. Xử lý app_update; nếu decision == "force" → DỪNG toàn bộ luồng ads (docs §5.4)
5. ConsentGateway.ensureReady():
   5.1 ConsentInformation.instance.requestConsentInfoUpdate(params, onSuccess, onFailure)
       - bọc trong Completer<void> để await được (API là callback-based, không trả Future)
       - debug: ConsentDebugSettings(debugGeography: ..., testIdentifiers: [...]) chỉ khi kDebugMode
   5.2 onSuccess → if (await ConsentInformation.instance.isConsentFormAvailable())
                      await ConsentForm.loadAndShowConsentFormIfRequired((FormError? e) { ... })
   5.3 onFailure(FormError) → LOG + telemetry, KHÔNG throw, KHÔNG crash
   5.4 canRequestAds = await ConsentInformation.instance.canRequestAds()
   5.5 privacyStatus = await ConsentInformation.instance.getPrivacyOptionsRequirementStatus()
6. if (canRequestAds == true) → RewardedAdSession.instance.initializeOnce()
                                 → MobileAds.instance.initialize()   [tối đa 1 lần/phiên]
   else → phase = unavailable; telemetry ad_blocked_consent; KHÔNG initialize, KHÔNG load
7. runApp(...)
8. KHÔNG load rewarded ở bước này. loadOnce() chỉ được gọi từ thao tác chủ động của user.
```

**Không bao giờ** gọi `RewardedAd.load` hay `MobileAds.instance.initialize()` trước khi bước 5.4 trả về `true`.

### 3.3 "Load ở startup" vs "load khi user bấm" — quyết định

Hiện tại app load ở startup (`main.dart:28`). Với ràng buộc PO (1 load/phiên, không retry), **đề xuất chuyển sang lazy load khi user bấm nút**, vì:
- Nếu load ở startup và thất bại, phiên đó mất hẳn cơ hội (không retry) dù sau đó mạng đã tốt.
- `require_user_action: true` trong API contract và `first_delay_sec` đều hướng tới việc không request ad ngay khi mở app.
- Đánh đổi: user phải chờ ~1-3s sau khi bấm. Chấp nhận được nếu có spinner rõ ràng.

Nếu PO muốn giữ preload startup, phải chấp nhận `first_delay_sec` bị bỏ qua và tỉ lệ mất cơ hội cao hơn. **OWNER_ACTION_REQUIRED** — Team Lead trình PO chọn.

### 3.4 Privacy options entry point

- Nếu `getPrivacyOptionsRequirementStatus() == PrivacyOptionsRequirementStatus.required`, app **bắt buộc** có mục "Privacy choices / Tuỳ chọn quyền riêng tư" gọi `ConsentForm.showPrivacyOptionsForm(...)`.
- **App hiện KHÔNG có màn hình Settings nào** (`lib/features/` chỉ có: activity, customize, film, home, stats, system_config, user_point). → phải **tạo mới** entry point. Đề xuất: thêm mục trong `PointScreen` hoặc `HomeScreen`, hiển thị **có điều kiện** theo `privacyOptionsRequirementStatus`.
- Task riêng cho app-frontend-developer ở Gate 3.

### 3.5 Chống race / double-init

- `ConsentGateway` giữ **một** `Future<void>? _readyFuture`; `ensureReady()` trả về `_readyFuture ??= _run();`. Mọi caller await cùng một future → không thể chạy `requestConsentInfoUpdate` hai lần.
- `initializeOnce()` dùng cùng mẫu memoized future (không chỉ cờ bool), vì `MobileAds.instance.initialize()` là async và có thể bị gọi lại trong lúc chưa hoàn tất.
- Toàn bộ `ConsentGateway` bọc `try/catch` ở ngoài cùng; mọi exception → `canRequestAds = false`, ads tắt, **app chính vẫn chạy bình thường**.

### 3.6 iOS — phát hiện chặn phát hành (ngoài phạm vi Android nhưng phải ghi)

`ios/Runner/Info.plist` (51 dòng) **không có** `GADApplicationIdentifier`, **không có** `SKAdNetworkItems`, **không có** `NSUserTrackingUsageDescription`. Với `google_mobile_ads`, thiếu `GADApplicationIdentifier` khiến SDK ném exception khi initialize trên iOS. → **POLICY_BLOCKER cho bản iOS**; cần task riêng ở Gate 3.

---

## 4. AdMob policy audit dựa trên UI/flow thật

Luồng thật (đã đọc code): `HomeScreen → showPointBottomSheet → PointScreen → ButtonAdsWidget(isReward: true) → DialogWatchAdWidget → showRewardedAd`. `ButtonAdsWidget` **chỉ** được dùng ở `point_screen.dart:183`; các nhánh `isReward == false` / `isOutOfPoint` trong widget hiện là **code chết**.

| ID | Phân loại | Checklist PO | Kết quả | Bằng chứng / hành động |
|---|---|---|---|---|
| P1 | **PASS** | Rewarded chỉ sau thao tác chủ động | ĐẠT | `showRewardedAd` chỉ được gọi từ `_watchAds()` ← `onWatchAd` ← user bấm trong dialog. Không có auto-show. |
| P2 | **PASS** | Không tự show khi mở app / sau vòng quay / khi hết điểm | ĐẠT | grep `showRewardedAd` → 1 call site duy nhất (`button_ads_widget.dart:247`). `main.dart` chỉ **load**, không show. |
| P3 | **PASS** | Nút mô tả rõ phần thưởng | ĐẠT | `watch_ad_to_earn_points` = "Watch Advertisement to earn points" / "Xem quảng cáo để nhận điểm thưởng". Dialog nêu rõ "+1 point" / "cộng 1 điểm". |
| P4 | **PASS** | Không dùng từ ngữ ép buộc | ĐẠT | Copy ở `en.json`/`vi.json` mang tính mô tả ("Bạn có thể dễ dàng tích luỹ điểm…"), không có "bắt buộc"/"phải xem". |
| P5 | **PASS** | Không cộng thưởng trước callback earned | ĐẠT | Chỉ cộng trong `onUserEarnedReward` (`button_ads_widget.dart:100-102`). |
| P6 | **PASS** | Không bắt cài app/hành động ngoài quảng cáo | ĐẠT | Không có incentive ngoài luồng; không có deep link/store link nào trong luồng thưởng. |
| P7 | **POLICY_RISK** | Không che nút đóng / navigation | **RỦI RO** | `PointScreen` dùng `DraggableScrollableSheet` với nhiều `Spacer()` (`point_screen.dart:135, 182, 214`). Trên màn hình thấp/khi bật font scale lớn, `ButtonAdsWidget` (cao 50) và nút "Đóng" (cao 50) có thể chồng lên hoặc đẩy nút X (`point_screen.dart:76-85`) ra ngoài vùng nhìn thấy → nút đóng bị che. **Không có `SingleChildScrollView`/`SafeArea` bao nội dung.** Cần QA kiểm thật trên thiết bị nhỏ + font scale 1.3x ở Gate 3. |
| P8 | **POLICY_RISK** | Nút quảng cáo không được gây bấm nhầm | **RỦI RO** | Khi ad chưa load, nút chỉ giảm `Opacity` xuống 0.6 (`button_ads_widget.dart:140`) và im lặng no-op khi bấm — không có thông báo. Người dùng bấm nhiều lần vào nút "chết"; nếu ad load xong đúng lúc, cú bấm tiếp theo mở ad ngoài ý muốn → nguy cơ **accidental click**. Cần state "Đang tải…" / "Không khả dụng" rõ ràng. |
| P9 | **POLICY_RISK** | Double-tap gây hành vi ngoài ý muốn | **RỦI RO** | ADS-A1: double-tap pop 2 lần, đóng luôn bottom sheet trong khi ad đang mở. |
| P10 | **POLICY_BLOCKER** | Consent (GDPR/UMP) trước khi request ads | **VI PHẠM** | Không có UMP ở bất kỳ đâu. App request ad ngay ở `main.dart:28` không qua consent. Đây là điều kiện bắt buộc của Google khi phục vụ user EEA/UK. Bắt buộc sửa (mục 3). |
| P11 | **POLICY_BLOCKER** | Không request ad khi chưa initialize SDK | **VI PHẠM** | `MobileAds.instance.initialize()` không tồn tại. Gọi `RewardedAd.load` trước initialize là hành vi không được hỗ trợ. |
| P12 | **POLICY_BLOCKER** | Debug/dev không được dùng production Ad Unit ID | **VI PHẠM** | Debug build dùng đúng ad unit thật lấy từ Firestore (`button_ads_widget.dart:39-47`), không tách test ID → nguy cơ **invalid traffic**, có thể bị khoá tài khoản AdMob. Xem mục 5. |
| P13 | **BEST_PRACTICE** | Cooldown/cap phải được thực thi | Chưa có | `LAST_AD_TIME` được ghi nhưng không đọc (ADS-A8); `daily_cap`/`session_cap`/`cooldown_sec` từ API chưa được thực thi. |
| P14 | **BEST_PRACTICE** | Xử lý đầy đủ vòng đời ad | Chưa đủ | Thiếu `onAdFailedToShowFullScreenContent`, thiếu `onAdImpression`. |
| P15 | **OWNER_ACTION_REQUIRED** | Trải nghiệm khi hết điểm | Cần quyết định | Xem §2.6 — 1 điểm/phiên có thể khiến app gần như không dùng được sau khi hết điểm. |
| P16 | **OWNER_ACTION_REQUIRED** | AdMob App ID trong Manifest | Cần đối chiếu | `ca-app-pub-3671223354020315~4990318161` (`AndroidManifest.xml:37`) — PO cần xác nhận đây là App ID đúng của app này trên AdMob console và publisher `3671223354020315` khớp với publisher cấp Ad Unit ID qua API. |

---

## 5. Ad unit quản lý từ API — thiết kế safe guard

### 5.1 Phân biệt hai khái niệm (bắt buộc trong thiết kế validate)

| Khái niệm | Định dạng | Nơi khai báo | Giá trị hiện tại |
|---|---|---|---|
| **AdMob App ID** | `ca-app-pub-<16 số>~<10 số>` — dấu **`~`** | `AndroidManifest.xml` meta-data `com.google.android.gms.ads.APPLICATION_ID` (build-time), `Info.plist` `GADApplicationIdentifier` | `ca-app-pub-3671223354020315~4990318161` (Android). **iOS: THIẾU** |
| **Ad Unit ID** | `ca-app-pub-<16 số>/<10 số>` — dấu **`/`** | Runtime, truyền vào `RewardedAd.load(adUnitId:)`; nguồn = API `ads.units.rewarded.ad_unit_id` | Hiện lấy từ Firestore `adIdAndroid`/`adIdIos`, sẽ chuyển sang API (task #4) |

Cả hai dùng chung publisher prefix `ca-app-pub-3671223354020315`. **Không được** validate Ad Unit ID bằng cách so sánh nguyên chuỗi với App ID; phải so sánh phần publisher và kiểm tra đúng ký tự phân tách.

### 5.2 `AdUnitResolver` — thuật toán quyết định

```
const kGoogleTestRewardedAndroid = 'ca-app-pub-3940256099942544/5224354917';
const kGoogleTestRewardedIos     = 'ca-app-pub-3940256099942544/1712485313';
const kSampleAppPublisher        = '3940256099942544';   // publisher demo của Google
const kExpectedPublisher         = '3671223354020315';   // publisher thật, PO xác nhận

sealed class AdUnitDecision { UseUnit(id) | Blocked(BlockReason) }
enum BlockReason { adsDisabled, accessNotAllowed, missingUnit, malformedId,
                   publisherMismatch, sampleIdInRelease, forceUpdate }
```

Luồng quyết định:

| # | Điều kiện | Kết quả |
|---|---|---|
| 1 | `kDebugMode == true` | **Luôn** trả `UseUnit(kGoogleTestRewarded<Platform>)`. Không bao giờ dùng ID từ API/cache trong debug. |
| 2 | `app_update.decision == 'force'` | `Blocked(forceUpdate)` — docs §5.4 |
| 3 | `ads.enabled != true` | `Blocked(adsDisabled)` |
| 4 | `access.status` ∉ {`trusted`, `not_required`, `limited`} | `Blocked(accessNotAllowed)` (chặn `blocked` và `unknown` theo docs §5.5 fail-safe) |
| 5 | `units['rewarded']` null hoặc `ad_unit_id` rỗng | `Blocked(missingUnit)` → **BLOCKED_CONFIG** |
| 6 | ID không khớp regex `^ca-app-pub-\d{16}/\d{10}$` | `Blocked(malformedId)` → **BLOCKED_CONFIG** |
| 7 | publisher trong ID == `kSampleAppPublisher` **và** `kReleaseMode` | `Blocked(sampleIdInRelease)` → **BLOCKED_CONFIG** |
| 8 | publisher trong ID != `kExpectedPublisher` | `Blocked(publisherMismatch)` → **BLOCKED_CONFIG** |
| 9 | còn lại | `UseUnit(id)` |

### 5.3 Ràng buộc bổ sung

- **Không có hard-coded production fallback ID** trong app (docs §15). Nếu API + cache đều không có unit hợp lệ → **tắt ads**, không đoán ID. Trái ngược hiện trạng: `SystemConfigStorage` khởi tạo `AD_ID_ANDROID = ''` và `RewardedAd.load` vẫn được gọi với chuỗi rỗng (`system_config_storage.dart:23-24`, `button_ads_widget.dart:39`).
- **`BLOCKED_CONFIG` là lỗi nội bộ**: log qua logger nội bộ + telemetry `ad_blocked_server` với `metadata.reason = <BlockReason>`. **Không** hiển thị mã lỗi kỹ thuật cho người dùng; UI chỉ hiện "Quảng cáo không khả dụng".
- **Không fallback sang app/platform khác** (docs §16).
- Đối chiếu publisher `kExpectedPublisher` nên đọc từ **hằng số compile-time trong app**, không lấy từ response API (nếu lấy từ API thì việc kiểm tra vô nghĩa).
- `[cần PO xác nhận]` — publisher `3671223354020315` là publisher duy nhất hợp lệ, hay còn publisher khác trong hệ thống huongnguyenads.

---

## 6. Android 16 / API 36 — checklist dựa trên cấu hình THẬT

### 6.1 Cấu hình đang dùng (đọc trực tiếp, không suy đoán)

| Hạng mục | Giá trị khai báo trong repo | Giá trị hiệu dụng | Nguồn |
|---|---|---|---|
| `compileSdk` | `flutter.compileSdkVersion` | **36** | `android/app/build.gradle.kts:19` + `FlutterExtension.kt:23` |
| `targetSdk` | `flutter.targetSdkVersion` | **36** | `build.gradle.kts:37` + `FlutterExtension.kt:34` |
| `minSdk` | `flutter.minSdkVersion` | **24** | `build.gradle.kts:36` + `FlutterExtension.kt:26`. **Khớp giá trị PO chốt.** |
| `ndkVersion` | `"27.0.12077973"` (pin cứng) | 27.0.12077973 | `build.gradle.kts:20`. Ghi đè default của Flutter (`28.2.13676358`). |
| Flutter SDK | `C:\src\flutter` | **3.38.9 stable** (Dart 3.10.8 theo baseline QA) | `local.properties`, `bin/cache/flutter.version.json` |
| Gradle wrapper | — | **8.10.2-all** | `gradle-wrapper.properties:5` |
| AGP | `8.2.2` (pluginManagement) **và** `8.7.0` (root plugins) | **8.7.0** | `settings.gradle.kts:18` vs `:28` |
| Kotlin plugin | `2.1.0` | 2.1.0 | `settings.gradle.kts:22, 29` |
| google-services | `4.3.15` (pluginManagement) **và** `4.4.0` (root) | 4.4.0 | `settings.gradle.kts:20` vs `android/build.gradle.kts:24` |
| Java / jvmTarget | `VERSION_11` | 11 | `build.gradle.kts:22-29` |
| `multiDexEnabled` | `true` | true (thừa ở minSdk 24) | `build.gradle.kts:40` |
| `android.enableJetifier` | `true` | true (**deprecated ở AGP 8**) | `gradle.properties:3` |
| Release minify | `isMinifyEnabled = true`, `isShrinkResources = true` | true | `build.gradle.kts:57-58` |
| MainActivity | `class MainActivity : FlutterActivity()` (rỗng) | — | `MainActivity.kt:5` |
| LaunchTheme parent | `@android:style/Theme.Light.NoTitleBar` (**platform theme, không phải AppCompat/Material**) | — | `res/values/styles.xml:4, 19` |
| Permission | chỉ `INTERNET` | — | `AndroidManifest.xml:3` |

**Phát hiện quan trọng số 1**: dự án **đã build với compileSdk/targetSdk 36 ngay từ bây giờ** (vì dùng `flutter.*` thay vì số cứng, và Flutter 3.38.9 mặc định 36). Việc "nâng lên API 36" **không phải là công việc phải làm** — nó **đã xảy ra rồi và chưa được kiểm chứng về mặt hành vi**. Đây là rủi ro ngược: app đang chạy ở targetSdk 36 mà chưa ai rà soát behavior change.

**Phát hiện quan trọng số 2**: `compileSdk`/`targetSdk`/`minSdk` **trôi theo phiên bản Flutter SDK của máy build**. Cùng repo, build trên máy có Flutter cũ hơn sẽ ra targetSdk khác. Đề xuất **pin số cứng** `compileSdk = 36`, `targetSdk = 36`, `minSdk = 24` ở Gate 3 để build tái lập được — điều này cũng chính là cách thực thi quyết định "minSdk = 24" của PO một cách bền vững.

**Phát hiện quan trọng số 3**: baseline QA (task #2) ghi nhận `flutter build apk --debug` **pass (exit 0)** với chính cấu hình này. Vì vậy các nghi ngờ về xung đột khai báo AGP 8.2.2/8.7.0 và google-services 4.3.15/4.4.0 **không gây lỗi configuration trên thực tế**; chúng là **nợ kỹ thuật gây nhầm lẫn**, không phải lỗi chặn. Vẫn nên dọn ở Gate 3 (Minor).

### 6.2 Checklist rà soát cho targetSdk 36

| # | Hạng mục | Trạng thái theo cấu hình thật | Hành động Gate 3 |
|---|---|---|---|
| A1 | **Edge-to-edge** | `LaunchTheme`/`NormalTheme` kế thừa `@android:style/Theme.Light.NoTitleBar`, đặt `windowDrawsSystemBarBackgrounds=false`, `windowLayoutInDisplayCutoutMode=shortEdges`. `MainActivity` rỗng, không gọi `enableEdgeToEdge()`. Nhiều màn hình dùng `Stack`/`Positioned.fill` **không bọc `SafeArea`** (`point_screen.dart:68`, `activity_spin_screen.dart`). | **Cần kiểm thật trên Android 15/16**: nội dung có bị status bar / navigation bar che không. Rà `SafeArea`/`MediaQuery.padding` cho `PointScreen` + 4 spin screen. `[cần Team Lead tra cứu]` chi tiết mức độ cưỡng chế edge-to-edge của Android 16 với targetSdk 36 và liệu `windowOptOutEdgeToEdgeEnforcement` còn được tôn trọng hay không. |
| A2 | **Predictive back** | `customize_spin_screen.dart:159` dùng `WillPopScope` (**deprecated**, không tương thích predictive back). Manifest **không** khai báo `android:enableOnBackInvokedCallback`. | Đổi `WillPopScope` → `PopScope` (`canPop` + `onPopInvokedWithResult`). Quyết định có bật `enableOnBackInvokedCallback="true"` hay không sau khi đã đổi hết. `[cần Team Lead tra cứu]` yêu cầu predictive back ở API 36 (bắt buộc hay vẫn opt-in). |
| A3 | **Exported components** | Chỉ 1 component: `MainActivity` với `android:exported="true"` + intent-filter LAUNCHER — đúng và bắt buộc. Không có Service/Receiver/Provider tự khai báo. Các plugin (Firebase, GMA) tự merge component của mình. | Kiểm `merged AndroidManifest` sau build release để bảo đảm không plugin nào merge component exported thiếu `exported`. |
| A4 | **PendingIntent** | App code **không** tạo `PendingIntent`. | Không có việc phải làm ở app code. Chỉ cần dependency đủ mới (Firebase/GMA hiện tại đã dùng `FLAG_IMMUTABLE`). |
| A5 | **Notification** | **Không** có `POST_NOTIFICATIONS`, không có FCM messaging (`pubspec.yaml` chỉ có `firebase_core`, `cloud_firestore`). | Không áp dụng. |
| A6 | **Network security config** | Không có `network_security_config.xml`; manifest không đặt `usesCleartextTraffic`. Từ API 28 cleartext mặc định bị chặn. API base URL là HTTPS (`https://api.huongnguyenads.com`). | Không cần thêm. Xác nhận không có endpoint HTTP nào khi task #4 tích hợp. |
| A7 | **16 KB page size** | Có native code: `google_mobile_ads`, `cloud_firestore`, `firebase_core`, Flutter engine. `ndkVersion` pin **27.0.12077973** (NDK r27) — dòng NDK hỗ trợ 16KB alignment. AGP 8.7.0. Flutter 3.38.9. | **Phải kiểm chứng thật** bằng cách unzip APK release và kiểm alignment các `.so` (`lib/arm64-v8a/*.so`). `[cần Team Lead tra cứu]` mốc thời gian bắt buộc của Google Play với 16KB và ngưỡng AGP/NDK tối thiểu chính thức. Cân nhắc bỏ pin `ndkVersion` để dùng default 28.2.13676358 của Flutter — **nhưng chỉ sau khi PO duyệt**, vì đổi NDK là thay đổi toolchain. |
| A8 | **ProGuard/R8 release** | `isMinifyEnabled`/`isShrinkResources` = true; `android/app/proguard-rules.pro` **không tồn tại**. Xem mục 7. | Chạy `flutter build apk --release` thật + smoke test luồng ads/Firestore trên APK release. |
| A9 | **`android.enableJetifier=true`** | Deprecated từ AGP 8; gây chậm build và cảnh báo. | Thử gỡ, chạy lại build. Nếu pass → gỡ hẳn (Minor). |
| A10 | **`multiDexEnabled = true`** | Thừa với `minSdk = 24` (native multidex từ API 21). | Có thể gỡ (Minor, không bắt buộc). |
| A11 | **Khai báo version trùng lặp** | AGP 8.2.2 vs 8.7.0; google-services 4.3.15 vs 4.4.0. Build debug vẫn pass. | Dọn về một giá trị duy nhất mỗi plugin (Minor). |
| A12 | **Java 11** | `sourceCompatibility`/`jvmTarget` = 11 với AGP 8.7 + Gradle 8.10.2. | AGP 8.x cảnh báo/khuyến nghị Java 17 cho một số dependency. `[cần Team Lead tra cứu]` yêu cầu Java tối thiểu của AGP 8.7 + các AndroidX artifact ở compileSdk 36. Không tự nâng khi chưa xác minh. |
| A13 | **`android/app/build.gradle.kts` đang có thay đổi chưa commit** | `git status` → ` M android/app/build.gradle.kts` (theo baseline QA: Flutter tooling tự đổi `minSdk 23` → `flutter.minSdkVersion`). | PO cần quyết định giữ hay pin cứng 24 (khuyến nghị pin cứng). Không được revert tự động. |

### 6.3 Các mục cần Team Lead tra cứu (tôi không có Internet)

1. Danh sách behavior change đầy đủ của Android 16 (API 36) áp dụng cho app targetSdk 36.
2. Trạng thái cưỡng chế edge-to-edge ở API 36 và số phận của `windowOptOutEdgeToEdgeEnforcement`.
3. Predictive back ở API 36: bắt buộc hay opt-in; `enableOnBackInvokedCallback` còn cần khai báo không.
4. Mốc bắt buộc 16 KB page size của Google Play + AGP/NDK tối thiểu chính thức.
5. Yêu cầu JDK tối thiểu của AGP 8.7 khi compileSdk = 36.
6. `google_mobile_ads` 6.0.0: xác nhận export UMP giữ nguyên; và phiên bản mới nhất hiện hành có đáng nâng không (không nâng ở Gate 2).

---

## 7. `proguard-rules.pro` missing có làm release build fail không?

### 7.1 Cách AGP xử lý `proguardFiles()` — hai thời điểm khác nhau

- **Thời điểm cấu hình (Gradle configuration)**: `proguardFiles(...)` chỉ **ghi nhận đường dẫn** vào collection của build type (`BuildType.proguardFiles`, resolve tương đối theo thư mục module). AGP **không kiểm tra sự tồn tại** của file ở bước này. Hệ quả: `./gradlew tasks`, `flutter build apk --debug`, hay bất kỳ lệnh nào chỉ configure đều **không thể** phát hiện file thiếu. **Baseline QA cho thấy `flutter build apk --debug` pass (exit 0) — điều này KHÔNG chứng minh gì về vấn đề này**, vì debug không bật minify nên task R8 không hề chạy.
- **Thời điểm thực thi (task `minifyReleaseWithR8` / `shrinkReleaseRes`)**: danh sách file mới được tiêu thụ. Trong AGP, các file này được khai báo là input file collection của task; Gradle **bỏ qua** phần tử không tồn tại khi lập snapshot input (không fail). Nếu có fail thì phải đến từ chính R8 khi mở file để parse.

### 7.2 Bằng chứng quyết định từ chính Flutter SDK

`C:\src\flutter\packages\flutter_tools\gradle\src\main\kotlin\FlutterPlugin.kt:262-275` — Flutter Gradle Plugin **tự nó** đã cấu hình cho build type `release`:

```kotlin
if (FlutterPluginUtils.shouldShrinkResources(project)) {
    getByName("release") {
        isMinifyEnabled = true
        isShrinkResources = FlutterPluginUtils.isBuiltAsApp(project)
        // Fallback to `android/app/proguard-rules.pro`.
        // This way, custom Proguard rules can be configured as needed.
        proguardFiles(
            ...getDefaultProguardFile("proguard-android-optimize.txt"),
            flutterProguardRules,          // <flutter>/packages/flutter_tools/gradle/flutter_proguard_rules.pro
            "proguard-rules.pro"
        )
    }
}
```

Ba điều rút ra:

1. **Mọi app Flutter mặc định đều tham chiếu `proguard-rules.pro`**, trong khi template `flutter create` **không sinh ra** file này. Nếu file thiếu làm R8 fail, thì **không app Flutter nào build release được** — điều này hiển nhiên sai. → **Kết luận: file `proguard-rules.pro` thiếu KHÔNG làm release build fail.** Đây là bằng chứng từ mã nguồn SDK, không phải suy đoán.
2. `proguardFiles()` là **cộng dồn**, không thay thế. Khối `android { buildTypes { release { proguardFiles(...) } } }` trong `android/app/build.gradle.kts:59-62` chạy **sau** khi plugin Flutter đã áp cấu hình của nó (plugin được apply ở khối `plugins {}`, luôn trước phần thân script). Vì vậy danh sách cuối cùng **vẫn chứa `flutter_proguard_rules.pro`** — **không có nguy cơ mất keep rules của Flutter** dù file app tự khai báo lại và bỏ sót nó.
3. `isMinifyEnabled = true` / `isShrinkResources = true` ở `build.gradle.kts:57-58` là **thừa** — Flutter plugin đã bật sẵn (trừ khi build với `-Pshrink=false`).

### 7.3 Kết luận và mức độ tin cậy

| Câu hỏi | Kết luận | Độ tin cậy |
|---|---|---|
| Thiếu `proguard-rules.pro` có làm **release build fail** không? | **KHÔNG** | **Cao** — dựa trên mã nguồn Flutter SDK cài trên máy; cấu hình này là mặc định của mọi app Flutter |
| Thiếu file có làm **mất keep rules của Flutter** không? | **KHÔNG** | **Cao** — `proguardFiles` cộng dồn, `flutter_proguard_rules.pro` do plugin thêm vẫn còn |
| Release build có **chắc chắn** chạy đúng runtime không? | **CHƯA BIẾT** | Đây là rủi ro **khác**: R8 có thể strip class dùng qua reflection của `cloud_firestore`/`google_mobile_ads`. Không suy ra được tĩnh. |

**Bắt buộc ở Gate 3** (không được làm ở Gate 2 vì bị cấm build release):
1. Chạy `flutter build apk --release` thật → xác nhận exit 0.
2. Cài APK release lên thiết bị thật, smoke test: đọc Firestore/API config, load + show rewarded ad, cộng điểm, quay vòng.
3. Nếu có `ClassNotFoundException`/`NoSuchMethodError` → **lúc đó** mới tạo `android/app/proguard-rules.pro` với keep rules tối thiểu cho phần bị strip.

**Không tạo `proguard-rules.pro` "phòng hờ" khi chưa có bằng chứng lỗi** — thêm keep rules thừa làm tăng kích thước APK mà không giải quyết vấn đề nào.

---

## 8. Task graph đề xuất cho Gate 3 (chỉ đề xuất, chưa tạo task)

Gate 3 chưa được mở; các task dưới đây chỉ để Team Lead trình PO ở Gate 2.

| # | Task | Agent | File sở hữu | Phụ thuộc |
|---|---|---|---|---|
| G3-1 | `ConsentGateway` (UMP) + memoized future + error containment | backend-developer | `lib/core/ads/consent_gateway.dart` | — |
| G3-2 | `AdUnitResolver` + validate publisher/format + test-ID debug | backend-developer | `lib/core/ads/ad_unit_resolver.dart` | task #4 (model config) |
| G3-3 | `RewardedAdSession` one-load/one-show, xoá `AdsManager` | backend-developer | `lib/core/ads/rewarded_ad_session.dart` | G3-1, G3-2 |
| G3-4 | Sửa startup sequence `main.dart` theo §3.2 | backend-developer | `lib/main.dart` | G3-3 |
| G3-5 | UI: state nút (loading/unavailable/consumed), chống double-tap, SafeArea/scroll cho `PointScreen` | app-frontend-developer | `lib/widgets/button_ads_widget.dart`, `dialog_watch_ad_widget.dart`, `point_screen.dart` | G3-3 (chỉ cần API công khai) |
| G3-6 | Entry point "Privacy choices" theo `privacyOptionsRequirementStatus` | app-frontend-developer | `point_screen.dart` hoặc màn hình mới | G3-1 |
| G3-7 | `WillPopScope` → `PopScope` | app-frontend-developer | `lib/features/customize/screen/customize_spin_screen.dart` | — |
| G3-8 | Pin cứng `compileSdk=36`/`targetSdk=36`/`minSdk=24`; dọn khai báo AGP/google-services trùng; đánh giá gỡ Jetifier | backend-developer | `android/app/build.gradle.kts`, `android/build.gradle.kts`, `android/settings.gradle.kts`, `android/gradle.properties` | — |
| G3-9 | iOS: bổ sung `GADApplicationIdentifier` + `SKAdNetworkItems` | backend-developer | `ios/Runner/Info.plist` | — |
| G3-10 | Build release thật + smoke test R8 + kiểm 16KB alignment | qa-test-engineer | (chỉ đọc/chạy) | G3-1..G3-9 |

Không có file nào bị hai agent sở hữu đồng thời. `lib/main.dart` chỉ do backend-developer sửa.

---

## 9. Bảng rủi ro tổng hợp

| Mức | ID | Tóm tắt |
|---|---|---|
| **Critical** | P10 | Không có UMP consent trước khi request ads |
| **Critical** | P11 | Không gọi `MobileAds.instance.initialize()` |
| **Critical** | P12 | Debug build dùng production Ad Unit ID → nguy cơ invalid traffic / khoá tài khoản |
| **Critical** | §3.6 | iOS thiếu `GADApplicationIdentifier` → SDK ads không hoạt động trên iOS |
| **Major** | ADS-A5 | Retry vô hạn không trần, vi phạm `max_retry` |
| **Major** | ADS-A1 / P9 | Double-tap pop 2 lần, đóng nhầm bottom sheet |
| **Major** | ADS-A4 | `AdsManager.instance` null assertion → nguy cơ crash |
| **Major** | ADS-A2 | `await AdsManager.init()` chặn startup mà không đảm bảo gì |
| **Major** | ADS-A3 | `showDialog` không await, luồng chạy song song ngoài ý muốn |
| **Major** | A2 | `WillPopScope` deprecated, phá predictive back ở API 36 |
| **Major** | §6.1-2 | `compileSdk/targetSdk/minSdk` trôi theo Flutter SDK máy build → build không tái lập |
| **Major** | §6.1-1 | Đang chạy targetSdk 36 mà chưa rà soát behavior change nào |
| **Major** | A7 | Chưa kiểm chứng 16 KB page size |
| **Major** | P7 | Layout `PointScreen` có nguy cơ che nút đóng ở màn hình nhỏ/font lớn |
| **Major** | P8 | Nút ad "chết" im lặng → nguy cơ accidental click |
| **Minor** | ADS-A6..A9, P13, P14, A9, A10, A11, A12 | Nợ kỹ thuật, xem chi tiết ở mục tương ứng |
| **OWNER_ACTION** | P15/§2.6 | 1 ad/phiên ⇒ 1 lượt quay/phiên khi hết điểm — cần PO xác nhận |
| **OWNER_ACTION** | §3.3 | Preload ở startup hay lazy load khi bấm — cần PO chọn |
| **OWNER_ACTION** | P16/§5.3 | Xác nhận publisher `3671223354020315` và App ID `~4990318161` |

## 10. Giới hạn của báo cáo này

- Không chạy bất kỳ lệnh build/test nào. Mọi mục có chữ "cần Gate 3 xác minh" chưa được chứng minh bằng thực nghiệm.
- Không kiểm chứng được `google_mobile_ads` 6.0.0 (không có trong pub cache local); kết luận UMP dựa trên bản 5.3.1 có sẵn.
- Không có Internet: 6 mục ở §6.3 cần Team Lead tra cứu tài liệu chính thức trước khi đưa vào bản Gate 2 cuối cùng.
- Không đề xuất nâng bất kỳ dependency nào. Mọi thay đổi toolchain (NDK, JDK) chỉ được nêu như phương án cần PO duyệt.
