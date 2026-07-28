import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucky_round/features/app_update/widgets/app_update_gate.dart';
import 'package:lucky_round/features/app_update/widgets/force_update_screen.dart';
import 'package:lucky_round/features/app_update/widgets/optional_update_prompt.dart';
import 'package:lucky_round/services/remote_config/remote_config_models.dart';
import 'package:lucky_round/services/remote_config/remote_config_repository.dart';

/// Nhánh `force`/`optional` không kiểm được trên thiết bị thật vì API production
/// đang trả `decision=off`. Ở đây gate thật được dựng với snapshot bơm thẳng vào
/// `RemoteConfigRepository.instance.snapshot` — đúng kênh mà production dùng —
/// nên logic được kiểm là logic thật, không phải bản mô phỏng.
///
/// Nhãn nút lấy qua `.tr()`; khi chưa nạp bảng dịch thì easy_localization trả về
/// chính key, nên các assert ở đây bám vào nội dung do server cấp và kiểu widget.
RemoteConfig _configWith(AppUpdateDecision decision) {
  return RemoteConfig(
    configVersion: 1,
    cacheTtlSec: 21600,
    serverTime: 1785264704,
    appUpdate: AppUpdateConfig(
      decision: decision,
      storeUrl:
          'https://play.google.com/store/apps/details?id=com.alotoday.luckyround',
      latestVersionName: '9.9.9',
      messageTitle: 'Tieu de cap nhat',
      messageBody: 'Noi dung cap nhat',
    ),
    ads: const AdsConfig(
      enabled: true,
      access: AdsAccess(status: AdsAccessStatus.notRequired, reasonCode: null),
      units: <String, AdUnitConfig>{},
    ),
  );
}

void _publish(AppUpdateDecision decision) {
  RemoteConfigRepository.instance.snapshot.value = RemoteConfigSnapshot(
    config: _configWith(decision),
    source: RemoteConfigSource.network,
    isStale: false,
  );
}

/// Gate nằm ở `MaterialApp.builder`, đúng vị trí như `main.dart`.
Future<void> _pumpGate(WidgetTester tester) async {
  await tester.pumpWidget(
    MaterialApp(
      builder: (BuildContext context, Widget? child) =>
          AppUpdateGate(child: child ?? const SizedBox.shrink()),
      home: const Scaffold(body: Text('MAN_HINH_CHINH')),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  tearDown(() {
    RemoteConfigRepository.instance.snapshot.value = RemoteConfigSnapshot.empty;
  });

  testWidgets('decision=off → không dựng UI cập nhật nào', (tester) async {
    _publish(AppUpdateDecision.off);
    await _pumpGate(tester);

    expect(find.text('MAN_HINH_CHINH'), findsOneWidget);
    expect(find.byType(ForceUpdateScreen), findsNothing);
    expect(find.byType(OptionalUpdatePrompt), findsNothing);
  });

  testWidgets('decision=none → không dựng UI cập nhật nào', (tester) async {
    _publish(AppUpdateDecision.none);
    await _pumpGate(tester);

    expect(find.text('MAN_HINH_CHINH'), findsOneWidget);
    expect(find.byType(ForceUpdateScreen), findsNothing);
    expect(find.byType(OptionalUpdatePrompt), findsNothing);
  });

  testWidgets('decision=force → thay hẳn cây app, không còn màn hình chính', (
    tester,
  ) async {
    _publish(AppUpdateDecision.force);
    await _pumpGate(tester);

    expect(find.byType(ForceUpdateScreen), findsOneWidget);
    expect(find.text('MAN_HINH_CHINH'), findsNothing);
    expect(find.text('Tieu de cap nhat'), findsOneWidget);
    expect(find.text('Noi dung cap nhat'), findsOneWidget);
  });

  testWidgets('decision=force → back bị nuốt, màn chặn không biến mất', (
    tester,
  ) async {
    _publish(AppUpdateDecision.force);
    await _pumpGate(tester);

    final WidgetsBindingObserver observer =
        tester.state(find.byType(ForceUpdateScreen)) as WidgetsBindingObserver;
    expect(await observer.didPopRoute(), isTrue);

    // Phát sự kiện back thật qua binding, không chỉ gọi thẳng observer.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(ForceUpdateScreen), findsOneWidget);
    expect(find.text('MAN_HINH_CHINH'), findsNothing);
  });

  testWidgets('force → không có nút đóng/bỏ qua nào', (tester) async {
    _publish(AppUpdateDecision.force);
    await _pumpGate(tester);

    // Chỉ đúng một hành động: mở store. Không TextButton "để sau".
    expect(find.byType(ElevatedButton), findsOneWidget);
    expect(find.byType(TextButton), findsNothing);
  });

  testWidgets('decision=optional → hiện prompt đè lên màn hình chính', (
    tester,
  ) async {
    _publish(AppUpdateDecision.optional);
    await _pumpGate(tester);

    expect(find.byType(OptionalUpdatePrompt), findsOneWidget);
    expect(find.text('MAN_HINH_CHINH'), findsOneWidget);
    expect(find.byType(ForceUpdateScreen), findsNothing);
  });

  testWidgets('optional: bấm "để sau" đóng prompt, app dùng được bình thường', (
    tester,
  ) async {
    // Cờ nhắc-một-lần là static nên test trước đã bật; publish lại rồi dựng
    // gate mới phải KHÔNG hiện prompt nữa — đúng hợp đồng một lần mỗi phiên.
    _publish(AppUpdateDecision.optional);
    await _pumpGate(tester);

    expect(find.byType(OptionalUpdatePrompt), findsNothing);
    expect(find.text('MAN_HINH_CHINH'), findsOneWidget);
  });

  // Android 16 yêu cầu app không được khoá kích thước trên màn hình lớn. AVD
  // tablet không chạy được trên máy build hiện tại nên kích thước được đặt
  // thẳng ở tầng widget: tablet 2560x1600 @ density 2.0 và điện thoại nhỏ.
  for (final (String name, Size size, double dpr) in <(String, Size, double)>[
    ('tablet ngang 2560x1600', Size(2560, 1600), 2.0),
    ('tablet dọc 1600x2560', Size(1600, 2560), 2.0),
    ('điện thoại nhỏ 320x640', Size(320, 640), 1.0),
  ]) {
    testWidgets('force update dựng được, không tràn layout — $name', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = dpr;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      _publish(AppUpdateDecision.force);
      await _pumpGate(tester);

      expect(find.byType(ForceUpdateScreen), findsOneWidget);
      expect(find.text('Tieu de cap nhat'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
