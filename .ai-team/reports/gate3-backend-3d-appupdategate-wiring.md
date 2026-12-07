# Gate 3 — Task #12: Đấu nối `AppUpdateGate` vào `MaterialApp.builder`

- Task: #12 `[gate:3]` — backend-developer (sở hữu `lib/main.dart`)
- Ngày: 2026-07-29

## Thay đổi

Chỉ `lib/main.dart`, 2 chỗ:

```dart
import 'package:lucky_round/features/app_update/widgets/app_update_gate.dart';
```

```dart
      localizationsDelegates: context.localizationDelegates,
      builder: (context, child) =>
          AppUpdateGate(child: child ?? const SizedBox.shrink()),
      home: const HomeScreen(),
```

API `AppUpdateGate({super.key, required Widget child})` được xác minh bằng cách đọc trực tiếp `lib/features/app_update/widgets/app_update_gate.dart`, không suy đoán từ mô tả task.

Đặt tại `MaterialApp.builder` (không phải bọc quanh `home:`) để gate bao trọn cây app kể cả `Navigator` — đúng thiết kế của frontend: nhánh `force` **thay thế hẳn** cây app nên không route con nào sống sót, và không widget quảng cáo nào được dựng khi đang bị chặn.

## Kiểm tra đã chạy

| Lệnh | Kết quả |
|---|---|
| `dart format lib/main.dart` | pass (0 changed) |
| `flutter analyze` | **42 issue, 0 error** — không phát sinh issue mới |
| `flutter build apk --debug --dart-define USE_NEXT_GEN_SDK=true` | **pass (exit 0)**, 33,7s |

Đây cũng là **lần build đầu tiên xác minh code của task 3D/3E thực sự compile được** — hai task frontend đó hoàn thành khi build còn đang FAIL vì AGP 8.7.0 và không chạy được bước này.

## Ghi chú cho reviewer

`AppUpdateGate` đọc `RemoteConfigRepository.instance.snapshot` — cùng notifier mà `_bootstrapRemoteServices()` cập nhật sau `runApp()`. Vì gate đăng ký listener trong `initState` và `snapshot` là `ValueNotifier` singleton, config về sau khi fetch xong vẫn kích hoạt gate đúng, không có race giữa thời điểm mount và thời điểm có config.
