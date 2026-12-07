# Gate 3 — Task 3E (Frontend): App Update UI + PopScope migration

Agent: app-frontend-developer · Token profile: `balanced` · Ngày: 2026-07-28

## 1. File đã thay đổi

| File | Trạng thái |
|---|---|
| `lib/features/app_update/store_launcher.dart` | mới |
| `lib/features/app_update/widgets/app_update_gate.dart` | mới |
| `lib/features/app_update/widgets/force_update_screen.dart` | mới |
| `lib/features/app_update/widgets/optional_update_prompt.dart` | mới |
| `lib/l10n/vi.json`, `lib/l10n/en.json` | +8 khoá |
| `lib/features/customize/screen/customize_spin_screen.dart` | `WillPopScope` → `PopScope` |

## 2. `AppUpdateGate`

Đọc `AppUpdateConfig.decision` qua `ValueNotifier<RemoteConfigSnapshot>` của `RemoteConfigRepository`. Client **không** tự so sánh version.

- `off` / `none` / chưa có config → trả thẳng `child`, không dựng UI nào.
- `optional` → `Stack(child + OptionalUpdatePrompt)`. Cờ `static bool _optionalPromptShownThisSession` **chỉ nằm trong RAM**, cố ý không persist → tối đa 1 lần nhắc mỗi lần mở app; cold start là phiên mới. Ads hoạt động bình thường.
- `force` → **thay thế hẳn** cây app (kể cả `Navigator`) bằng `ForceUpdateScreen`.

Chọn "thay thế" thay vì "phủ lên": không route nào còn sống để quay lại, và không widget quảng cáo nào được dựng trong lúc bị chặn — mạnh hơn `AbsorbPointer` phủ lên trên.

Nội dung ưu tiên `message.title`/`message.body` từ server, fallback chuỗi i18n cục bộ khi `null`.

## 3. DEVIATION quan trọng: `PopScope(canPop:false)` không dùng được ở cấp `MaterialApp.builder`

Task mô tả force overlay dùng `PopScope(canPop: false)`. Tôi đã **xác minh trực tiếp trong source Flutter 3.38.9 trên máy** (không suy đoán) rằng cách đó sẽ là code chết ở vị trí này:

- `packages/flutter/lib/src/widgets/pop_scope.dart:196` — `PopScope` chỉ đăng ký qua `ModalRoute.of(context)?.registerPopEntry(this)`. `MaterialApp.builder` chạy **phía trên** `Navigator`, không có `ModalRoute` tổ tiên → `null` → không đăng ký gì → **no-op**.

Giải pháp thay thế đã dùng, cũng dựa trên source đã đọc:

- `packages/flutter/lib/src/widgets/app.dart:1611-1614` — `WidgetsApp.didPopRoute()` trả `false` khi `_navigator?.currentState == null`. Vì `ForceUpdateScreen` thay thế cây app, `Navigator` không được dựng → điều kiện này đúng.
- `packages/flutter/lib/src/widgets/binding.dart:943-945` — `handlePopRoute()` duyệt observer theo thứ tự đăng ký **cho tới khi** một observer trả `true`.

Nên `_ForceUpdateScreenState` đăng ký `WidgetsBindingObserver` và override `didPopRoute() async => true` (API này **không** deprecated ở 3.38.9, đã kiểm tra). Kết quả: nút back bị nuốt hoàn toàn, không đóng app, không lộ app bên dưới. Đây là cách duy nhất chặn back ở trên `Navigator`; xin Team Lead/Reviewer xác nhận deviation này thay cho `PopScope`.

## 4. Mở store an toàn (`store_launcher.dart`)

`store_url` là dữ liệu do **server** cấp. `_parseStoreUrl` chỉ chấp nhận scheme `https` hoặc `market`, ngoài whitelist thì coi như không mở được — chặn khả năng server đẩy app mở `file:`, `javascript:` hay intent nội bộ. `launchUrl(mode: LaunchMode.externalApplication)`, mọi exception bị bắt và quy về `false`.

Khi `launchUrl` fail hoặc `store_url` rỗng/không hợp lệ: **giữ nguyên màn chặn**, hiện `update_store_error`, nút chính đổi nhãn thành "Thử lại", thêm nút "Sao chép liên kết" (`Clipboard.setData`, chỉ hiện khi URL hợp lệ để không copy chuỗi rác). Không có nhánh code nào bỏ chặn.

## 5. `WillPopScope` → `PopScope` (`customize_spin_screen.dart:158`)

Đã đọc logic cũ trước khi thay. Thực tế **không hề có** xác nhận "thay đổi chưa lưu" như mô tả trong task: `onWillPop` luôn `return true`, chỉ dùng để chạy side effect `_removeEmptyItemsBeforeExit()` (lọc item rỗng rồi `widget.onUpdate`).

Thay bằng:

```dart
PopScope(
  canPop: true,
  onPopInvokedWithResult: (didPop, result) {
    if (!didPop) return;
    _removeEmptyItemsBeforeExit();
  },
  ...
)
```

`canPop: true` là bắt buộc để predictive back của Android 16 hoạt động — `canPop: false` sẽ tắt animation hệ thống, đúng thứ ta đang muốn sửa. Khác biệt duy nhất: side effect chạy ngay **sau** khi pop được phát thay vì trước; `widget.onUpdate` vẫn tới parent trong cùng frame, hành vi người dùng thấy không đổi.

## 6. i18n — 8 khoá, đủ cả `vi` và `en`

`update_title`, `update_body_optional`, `update_body_force`, `update_action_update`, `update_action_later`, `update_store_error`, `update_copy_link`, và **`update_action_retry`** (khoá thứ 8, ngoài 7 khoá task liệt kê — bắt buộc vì task yêu cầu nút "Thử lại" nhưng không cấp khoá cho nó).

## 7. Lệnh đã chạy

| Lệnh | Kết quả |
|---|---|
| `dart format` | pass (0 file changed ở lần chạy cuối) |
| JSON parse `vi.json`/`en.json` | pass |
| `flutter analyze` | **42 issue**, 0 error |
| `flutter test` | KHÔNG chạy — dự án không có `test/` |
| `flutter build apk --debug` | **KHÔNG chạy** — build đang FAIL từ trước do AGP 8.7.0 (task #8) |

42 = 43 (sau task #9) − 1: cảnh báo `WillPopScope` deprecated tại `customize_spin_screen.dart:158` **đã biến mất**. **0 issue** phát sinh từ 4 file mới.

## 8. BLOCKER — App Update UI hiện là code chết

`AppUpdateGate` **chưa được đấu nối** vì `lib/main.dart` thuộc phạm vi backend và tôi bị cấm sửa. Cho tới khi được mount, `off`/`optional`/`force` đều không có tác dụng gì.

Team Lead đã xác nhận: tôi **không** sửa `main.dart`, việc đấu nối giao cho backend-gate3 sau khi xong task #8. Snippet chính xác cần chèn (2 thay đổi, dòng tham chiếu theo `lib/main.dart` tại thời điểm viết báo cáo):

**(1) Import** — chèn vào khối import `package:lucky_round/...` (giữ thứ tự alphabet, tức là ngay **trước** dòng 9 `features/home/screen/home_screen.dart`):

```dart
import 'package:lucky_round/features/app_update/widgets/app_update_gate.dart';
```

**(2) Tham số `builder`** của `MaterialApp` trong `class MyApp` — chèn ngay **trước** dòng 110 `home: const HomeScreen(),`, tức là sau `localizationsDelegates: context.localizationDelegates,` (dòng 109):

```dart
      builder: (context, child) =>
          AppUpdateGate(child: child ?? const SizedBox.shrink()),
```

Kết quả mong đợi phần cuối `MaterialApp`:

```dart
      locale: context.locale,
      supportedLocales: context.supportedLocales,
      localizationsDelegates: context.localizationDelegates,
      builder: (context, child) =>
          AppUpdateGate(child: child ?? const SizedBox.shrink()),
      home: const HomeScreen(),
    );
```

Ràng buộc bắt buộc khi đấu nối:

- **Phải** dùng `builder:`, **không** được bọc quanh `home:` hay bọc ngoài `MaterialApp`. Khi `decision == force`, `AppUpdateGate` thay thế cả `Navigator` — đặt trong `home:` thì `Navigator` vẫn sống và cơ chế chặn back ở mục 3 không còn đúng.
- `child` của `builder` có thể `null` theo signature của Flutter, nên phải giữ `?? const SizedBox.shrink()`; không dùng `child!`.
- Không thêm `navigatorKey`, không đổi `home:`, không đụng phần `_bootstrapRemoteServices()`.

Theo dõi tại task #12.

## 9. Giới hạn / rủi ro còn lại

- **Chưa chạy được app** (build fail do AGP): chưa xác minh bằng mắt cả 3 nhánh `off`/`optional`/`force`, chưa xác minh nút back thật sự bị nuốt trên thiết bị Android 16 với predictive back, chưa xác minh predictive back của `CustomizeScreen` sau migration. Đây là kiểm tra thủ công bắt buộc.
- Thứ tự đăng ký `WidgetsBindingObserver` là chi tiết nội bộ của framework; luận cứ ở mục 3 đọc từ source 3.38.9 và sẽ đúng chừng nào `WidgetsApp.didPopRoute` còn trả `false` khi không có navigator. Nếu nâng Flutter, cần kiểm tra lại điểm này.
- Nếu `decision` chuyển từ `force` về `none` giữa phiên (hiếm), cây app được dựng lại mới và state màn hình hiện tại bị mất. Chấp nhận được: khi đang bị force block, người dùng vốn không có state nào để giữ.

## 10. Cần kiểm tra thủ công (sau khi task #8 sửa xong build và gate được đấu nối)

1. `decision=force` → không vào được app, back không thoát khối chặn, không có nút đóng, không có quảng cáo nào được load.
2. `decision=force` + `store_url` rỗng → hiện lỗi + "Thử lại"; nút "Sao chép liên kết" **không** hiện (không có gì để copy); màn chặn vẫn nguyên.
3. `decision=optional` → nhắc đúng 1 lần; bấm "Để sau" rồi vào ra màn khác → không nhắc lại; kill app mở lại → nhắc lại 1 lần.
4. `decision=off`/`none` → không thấy UI cập nhật nào.
5. `CustomizeScreen`: nhập item rỗng rồi back bằng cử chỉ predictive → item rỗng bị loại đúng như trước, animation predictive back chạy.
