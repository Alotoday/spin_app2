# Gate 3 — Task 3D (Frontend): UI vòng quảng cáo

Agent: app-frontend-developer · Token profile: `balanced` · Ngày: 2026-07-28

## 1. Mục tiêu

Đấu nối UI với `RewardedAdSession` mới (thay `AdsManager` đã bị backend xoá ở task #7), sửa P8 (nút ad chết im lặng), ADS-A1 (double-tap pop 2 route), P7 (PointScreen không SafeArea/scroll), và bổ sung entry point "Privacy choices" của UMP.

## 2. File đã thay đổi

| File | Nội dung |
|---|---|
| `lib/widgets/button_ads_widget.dart` | Đấu nối `ValueListenableBuilder<RewardedPhase>`, 3 nhãn trạng thái, guard `_handlingTap`, dialog trả về `bool` |
| `lib/widgets/dialog_watch_ad_widget.dart` | `StatelessWidget` → `StatefulWidget`, guard `_closing` chống double-tap, spinner |
| `lib/features/user_point/screens/point_screen.dart` | `SafeArea` + scroll thật, widget `PrivacyOptionsEntry` |
| `lib/l10n/vi.json`, `lib/l10n/en.json` | 3 khoá mới: `ad_loading`, `ad_unavailable`, `privacy_options` |

Không đụng `lib/services/**`, `lib/main.dart`, `android/**`.

## 3. Thay đổi chính

### 3.1 Trạng thái nút (sửa P8)

`_titleButton(phase, isOutOfPoint)` ánh xạ trực tiếp `RewardedPhase`:

- `idle`/`preparing`/`loading`/`showing` → `ad_loading` + `CircularProgressIndicator`, nút disabled.
- `ready` → `watch_ad_to_earn_points`, nút enabled.
- `consumed`/`unavailable` → `ad_unavailable`, nút disabled.

Điều kiện enable dùng đúng `RewardedAdSession.instance.canShow` (đã bao gồm `phase == ready && !_showAttemptedThisSession`), không tự suy luận lại state machine ở UI. `GestureDetector.onTap` được set `null` khi disabled thay vì chỉ giảm `Opacity` — không còn no-op im lặng. Thêm `Semantics(button:, enabled:, label:)`.

Không có mã lỗi kỹ thuật nào (`BLOCKED_CONFIG`, `AdBlockReason`, `FormError`) lọt ra UI — `blockReason` không được đọc ở tầng widget.

### 3.2 Chống double-tap (sửa ADS-A1)

Nguyên nhân gốc: `onWatchAd` cũ tự gọi `Navigator.of(context).pop()`; chạm nhanh 2 lần gọi callback 2 lần → pop dialog **và** pop luôn bottom sheet bên dưới.

Sửa theo 2 lớp:

1. `DialogWatchAdWidget` thành stateful; `_close(bool)` kiểm tra `_closing` và gán `true` **đồng bộ trước** `Navigator.pop`, đúng nguyên tắc "gán cờ trước await/side-effect đầu tiên" của Gate 2. `onPressed` cũng thành `null` khi `_closing`. Dialog trả kết quả qua `Navigator.pop(bool)` thay vì tự gọi callback nghiệp vụ — chỉ còn đúng một chủ thể pop.
2. `ButtonAdsWidget._onTap` có `_handlingTap` chặn mở 2 dialog chồng nhau; `finally` chỉ reset khi `mounted`.

Quảng cáo được show **sau khi** dialog đã đóng (`await showDialog<bool>` trả về), không show chồng lên route đang pop.

### 3.3 Cộng thưởng đúng 1 lần

`UserPointRepository.addPoint` chỉ được gọi tại **một** vị trí trong toàn `lib/` (đã verify bằng grep: `button_ads_widget.dart:150`), nằm trong `onReward` của `RewardedAdSession.showOnce` — tức là chỉ chạy trong `onUserEarnedReward` và đã được cờ `_rewardGranted` ở tầng service chống trùng. UI không cộng điểm ở `onAdDismissed`, không cộng khi show fail, không cộng khi rebuild.

### 3.4 PointScreen SafeArea + scroll (sửa P7)

`Positioned.fill` → `SafeArea(top: false)` → `LayoutBuilder` → `SingleChildScrollView(controller: scrollController)` → `ConstrainedBox(minHeight: constraints.maxHeight)` → `IntrinsicHeight` → `Column`.

Mẫu này giữ nguyên thiết kế gốc (các `Spacer` vẫn dàn đều khi màn hình đủ cao) nhưng cho phép cuộn khi màn hình thấp hoặc font scale lớn — `Spacer` co về 0 và nội dung tràn được cuộn thay vì overflow. Tiện thể sửa luôn một lỗi có sẵn: `scrollController` do `DraggableScrollableSheet` cấp trước đây **không được gắn vào scrollable nào**, nên kéo để cuộn/thu sheet không hoạt động; nay đã gắn đúng.

`top: false` vì sheet giới hạn `maxChildSize: 0.9`, không bao giờ chạm status bar; phần cần chèn là inset dưới (gesture nav, quan trọng với edge-to-edge bắt buộc của Android 16).

### 3.5 Entry point "Privacy choices"

Đặt tại `PointScreen` (widget `PrivacyOptionsEntry`, ngay dưới nút "Đóng"). Lý do chọn vị trí này: app không có màn hình Settings; `PointScreen` là màn duy nhất người dùng tương tác với quảng cáo, lại mở được từ `HeaderWidget` ở mọi màn hình nên không tăng độ sâu điều hướng.

Dùng `FutureBuilder<ConsentResult>` trên `ConsentGateway.instance.ensureReady()`. `ensureReady` được memoize ở service (`_readyFuture ??= _run()`) nên gọi từ UI **không** khởi động lại luồng UMP — chỉ đọc kết quả của phiên hiện tại. Chỉ render khi `privacyOptionsRequired == true`, ngược lại `SizedBox.shrink()`. Bấm → `ConsentGateway.showPrivacyOptionsForm()`; chuỗi lỗi trả về bị bỏ qua có chủ đích để không hiện mã lỗi kỹ thuật.

## 4. Lệnh đã chạy

| Lệnh | Kết quả |
|---|---|
| `dart format` (3 file) | pass, 1 file changed |
| `flutter analyze` | **43 issue**, 0 error |
| `flutter test` | KHÔNG chạy — dự án không có thư mục `test/` |
| `flutter build apk --debug` | **KHÔNG chạy** — xem mục 5 |

Analyze giảm từ 44 (baseline backend báo sau task #7) xuống 43: chênh lệch đúng 1 issue `use_super_parameters` tại `dialog_watch_ad_widget.dart:8` cũ, biến mất vì widget được viết lại với `super.key`. **0 issue mới** phát sinh từ code vừa viết.

## 5. Giới hạn đã biết — chưa xác minh được trên thiết bị thật

- `flutter build apk --debug` đang **FAIL từ trước** khi tôi bắt đầu (`:app:checkDebugAarMetadata`, AGP 8.7.0 < 8.9.1 mà `androidx.core/browser 1.17.0` yêu cầu) — backend task #8 đang xử lý. Vì vậy **không** chạy được app, **không** kiểm tra được UI thật: chưa xác nhận bằng mắt hành vi SafeArea/scroll trên màn hình nhỏ, chưa xác nhận nhãn nút đổi đúng theo phase thật, chưa xác nhận consent form hiện lên. Đây là kiểm tra thủ công bắt buộc sau khi task #8 xong.
- 4 cảnh báo `withOpacity` deprecated còn lại trong file tôi sở hữu nằm ở **các dòng có sẵn** tôi không sửa; toàn repo có ~20 chỗ tương tự. Sửa lẻ 4 chỗ sẽ tạo diff không nhất quán — đề xuất xử lý thành một task cleanup riêng nếu Team Lead muốn.

## 6. Rủi ro còn lại

- **Minor**: `DialogWatchAdWidget` vẫn dùng `Container(height: 320)` cố định với `Spacer` bên trong — ở font scale rất lớn có thể overflow. Ngoài phạm vi acceptance criteria của task này (task chỉ yêu cầu P7 cho `PointScreen`), chưa sửa để giữ diff tối thiểu.
- **Nhắc lại R3 (Major, OWNER_ACTION_REQUIRED, chưa được giải quyết ở tầng UI)**: khi phase là `unavailable`/`consumed` và điểm = 0, nút hiện đúng "Quảng cáo không khả dụng" nhưng người dùng vẫn bế tắc — không quay được, không kiếm được điểm cho tới khi cold start. UI nay nói rõ tình trạng thay vì im lặng, nhưng đường ra vẫn cần quyết định nghiệp vụ của Product Owner.

## 7. Cần kiểm tra thủ công (sau khi task #8 sửa xong build)

1. Mở app offline → nút hiện "Quảng cáo không khả dụng", bấm không có gì xảy ra, không crash.
2. Chạm nhanh 2 lần vào "Xem quảng cáo" trong dialog → chỉ dialog đóng, bottom sheet điểm **vẫn còn**.
3. Xem hết rewarded → điểm +1 đúng một lần; đóng sớm giữa chừng → không cộng điểm.
4. Bật font scale lớn nhất + màn hình nhỏ → cuộn được, nút "Đóng" tới được.
5. Khu vực EEA/test consent → mục "Tuỳ chọn quyền riêng tư" xuất hiện và mở được form.
