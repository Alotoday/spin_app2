// Walks through every screen of the real app on a device/emulator and saves a
// screenshot of each. Run (fresh app data):
//   adb -s <device> shell pm clear com.alotoday.luckyround
//   flutter drive --driver=test_driver/integration_test.dart \
//     --target=integration_test/screens_test.dart -d <device> \
//     --dart-define USE_NEXT_GEN_SDK=true --dart-define API_BASE_URL=...
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:lucky_round/app.dart';
import 'package:lucky_round/app_services.dart';
import 'package:lucky_round/economy/economy_store.dart';
import 'package:lucky_round/features/update/app_gate.dart';
import 'package:lucky_round/main.dart' as app;
import 'package:lucky_round/remote/remote_config.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  var n = 0;

  Future<void> shot(WidgetTester tester, String name) async {
    await tester.pump(const Duration(milliseconds: 300));
    n++;
    await binding.takeScreenshot('${n.toString().padLeft(2, '0')}_$name');
  }

  Future<void> settle(WidgetTester tester, [int seconds = 2]) async {
    for (var i = 0; i < seconds * 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.tap(find.text(text).first);
    await settle(tester, 1);
  }

  Future<void> back(WidgetTester tester) async {
    await navigatorKey.currentState!.maybePop();
    await settle(tester, 1);
  }

  Future<void> closeResult(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('result-close')));
    await settle(tester, 2);
  }

  testWidgets('every screen', (tester) async {
    await binding.convertFlutterSurfaceToImage();
    app.main();
    await tester.pump(const Duration(milliseconds: 600));
    await shot(tester, 'splash');
    await settle(tester, 4);
    final s = AppServices.I;
    expect(s.economy.points.value, s.rules.initialPoints, reason: 'fresh install gets initial points');
    // The headless emulator crashes in its audio path; sounds are covered elsewhere.
    await s.settings.setSound(false);

    // Onboarding (VI).
    await tapText(tester, 'Tiếng Việt');
    await shot(tester, 'onboarding_1_language');
    await tester.tap(find.byKey(const Key('onboarding-next')));
    await settle(tester, 1);
    await shot(tester, 'onboarding_2_themes');
    await tester.tap(find.byKey(const Key('onboarding-next')));
    await settle(tester, 1);
    await shot(tester, 'onboarding_3_points');
    await tester.tap(find.byKey(const Key('onboarding-next')));
    await settle(tester, 2);
    await shot(tester, 'home');

    // Daily free points (value comes from AdHub settings when published).
    await tester.tap(find.byKey(const Key('home-claim')));
    await settle(tester, 1);
    await shot(tester, 'home_after_daily_claim');

    // Spin a ready-made wheel.
    await tapText(tester, 'Ăn gì?');
    await shot(tester, 'spin_screen');
    await tester.tap(find.byKey(const Key('spin-button')));
    await settle(tester, 2);
    await shot(tester, 'spinning');
    await settle(tester, 8);
    await shot(tester, 'result_popup');
    await closeResult(tester);

    // Modes.
    await tester.tap(find.byKey(const Key('mode-elimination')));
    await settle(tester, 1);
    await shot(tester, 'mode_elimination');
    await tester.tap(find.byKey(const Key('mode-multi')));
    await settle(tester, 1);
    await tester.tap(find.byKey(const Key('spin-button')));
    await settle(tester, 10);
    await shot(tester, 'result_pick_several');
    await closeResult(tester);
    await tester.tap(find.byKey(const Key('mode-teams')));
    await settle(tester, 1);
    await tester.tap(find.byKey(const Key('spin-button')));
    await settle(tester, 10);
    await shot(tester, 'result_teams');
    await closeResult(tester);
    await back(tester);

    // Truth or Dare picker, Yes/No.
    await tapText(tester, 'Thật hay Thách');
    await shot(tester, 'truth_or_dare_picker');
    await tapText(tester, 'Thách');
    await shot(tester, 'dare_wheel');
    await back(tester);

    // Earn points (test ads in debug).
    await tester.tap(find.byKey(const Key('points-value')).first);
    await settle(tester, 4);
    await shot(tester, 'earn_points');
    await back(tester);

    // Create a wheel.
    await tester.tap(find.byKey(const Key('fab-create')));
    await settle(tester, 1);
    await tester.enterText(find.byKey(const Key('editor-name')), 'Ai rửa bát?');
    await tester.enterText(find.byKey(const Key('editor-item-0')), 'Bố');
    await tester.enterText(find.byKey(const Key('editor-item-1')), 'Mẹ');
    await tester.tap(find.byKey(const Key('editor-add')));
    await settle(tester, 1);
    await tester.enterText(find.byKey(const Key('editor-item-2')), 'Con');
    FocusManager.instance.primaryFocus?.unfocus();
    await settle(tester, 1);
    await shot(tester, 'editor');
    await tester.scrollUntilVisible(find.byKey(const Key('skin-neon')), 200, scrollable: find.byType(Scrollable).first);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -300)); // clear the bottom Save bar
    await settle(tester, 1);
    await tester.tap(find.byKey(const Key('skin-neon')));
    await settle(tester, 1);
    await settle(tester, 2);
    await shot(tester, 'unlock_skin_dialog');
    await tapText(tester, 'Huỷ');
    await tester.tap(find.byKey(const Key('editor-save')));
    await settle(tester, 2);
    await shot(tester, 'home_with_my_wheel');

    // Out of points (daily already claimed): dialog.
    await s.economy.setPoints(0);
    await s.prefs.remove(EconomyStore.kLastDailyClaim); // dialog offers today's gift
    await settle(tester, 5); // let the "Saved" toast disappear
    await tester.scrollUntilVisible(find.text('Ai rửa bát?'), 200, scrollable: find.byType(Scrollable).first);
    await tapText(tester, 'Ai rửa bát?');
    await tester.tap(find.byKey(const Key('spin-button')));
    await settle(tester, 3);
    await shot(tester, 'out_of_points_dialog');
    await navigatorKey.currentState!.maybePop(); // close the dialog
    await settle(tester, 1);
    await back(tester);
    await s.economy.setPoints(20);

    // History + stats.
    await tapText(tester, 'Lịch sử');
    await shot(tester, 'history');
    await tester.tap(find.byKey(const Key('history-filter')));
    await settle(tester, 1);
    await tester.tap(find.text('Ăn gì?').last);
    await settle(tester, 1);
    await shot(tester, 'history_stats');

    // Settings, then English.
    await tapText(tester, 'Cài đặt');
    await shot(tester, 'settings');
    await tapText(tester, 'EN');
    await settle(tester, 5); // translations load asynchronously
    expect(find.text('Settings'), findsWidgets);
    await tester.tap(find.byIcon(Icons.home_outlined));
    await settle(tester, 2);
    expect(find.text('What to eat?'), findsWidgets, reason: 'English theme content (tile + recent)');
    await shot(tester, 'home_english');

    // Blocking screens rendered from config values (the real-server path is
    // exercised separately against AdHub).
    final cfg = s.config.current;
    final real = cfg.value;
    cfg.value = const RemoteConfig(maintenance: MaintenanceConfig(enabled: true, message: {'en': 'Back at 10:00', 'vi': 'Quay lại lúc 10:00'}));
    await settle(tester, 1);
    expect(find.byType(MaintenanceScreen), findsOneWidget);
    await shot(tester, 'maintenance');
    cfg.value = RemoteConfig(update: UpdateConfig(latestVersionCode: s.buildNumber + 2, minVersionCode: s.buildNumber + 1, latestVersionName: '2.1.0', notes: const {'en': 'Important fixes', 'vi': 'Sửa lỗi quan trọng'}));
    await settle(tester, 1);
    expect(find.byType(ForceUpdateScreen), findsOneWidget);
    await shot(tester, 'force_update');
    cfg.value = real;
    await settle(tester, 1);
    expect(find.byType(LuckyRoundApp), findsOneWidget);
  });
}
