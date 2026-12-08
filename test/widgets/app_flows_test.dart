import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucky_round/core/clock.dart';
import 'package:lucky_round/data/models.dart';
import 'package:lucky_round/economy/economy_store.dart';
import 'package:lucky_round/features/earn/earn_screen.dart';
import 'package:lucky_round/features/onboarding/onboarding_screen.dart';
import 'package:lucky_round/features/settings/settings_screen.dart';
import 'package:lucky_round/features/shell/home_shell.dart';
import 'package:lucky_round/features/spin/spin_screen.dart';
import 'package:lucky_round/features/splash/splash_screen.dart';
import 'package:lucky_round/features/update/app_gate.dart';
import 'package:lucky_round/remote/remote_config.dart';

import '../support/app_harness.dart';

String today() => dayKey(DateTime.now());

Future<void> spinAndWait(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('spin-button')));
  await tester.pump();
  await tester.pump(const Duration(seconds: 11));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('home shows the 5 ready-made themes (VI) and the points balance', (tester) async {
    await setUpServices({'USER_POINT': 10});
    await pumpApp(tester, const HomeShell());
    for (final t in ['Ăn gì?', 'Xem gì?', 'Chơi gì?', 'Thật hay Thách', 'Có/Không']) {
      expect(find.text(t), findsOneWidget, reason: t);
    }
    expect(find.byKey(const Key('points-value')), findsOneWidget);
    expect(find.text('10'), findsWidgets);
    expect(find.text('Trang chủ'), findsOneWidget);
  });

  testWidgets('paid spin: points deducted, result popup, history saved, interstitial counter advanced', (tester) async {
    final s = await setUpServices({'USER_POINT': 3, EconomyStore.kLastDailyClaim: today()});
    await pumpApp(tester, const HomeShell());
    await tester.tap(find.text('Ăn gì?'));
    await tester.pumpAndSettle();
    expect(find.byType(SpinScreen), findsOneWidget);
    await spinAndWait(tester);
    expect(find.byKey(const Key('result-text')), findsOneWidget);
    expect(s.economy.points.value, 2);
    expect(s.history.records.value, hasLength(1));
    expect(s.history.records.value.first.wheelId, 'builtin:eat');
    expect(s.counters.actionsSinceInterstitial, 0, reason: 'counted only after the popup closes');
    await tester.tap(find.text('Đóng'));
    await tester.pumpAndSettle();
    expect(s.counters.actionsSinceInterstitial, 1);
    expect(s.wheels.recent.value.first, 'builtin:eat');
  });

  testWidgets('out of points without ads (no consent) → spin is free, never stuck', (tester) async {
    final s = await setUpServices({'USER_POINT': 0, EconomyStore.kLastDailyClaim: today()});
    await pumpApp(tester, const HomeShell());
    await tester.tap(find.text('Có/Không'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('mode-multi')), findsNothing, reason: 'Yes/No has only the normal mode');
    await spinAndWait(tester);
    expect(find.byKey(const Key('result-text')), findsOneWidget);
    expect(s.economy.points.value, 0);
    expect(s.history.records.value, hasLength(1));
  });

  testWidgets('out of points with the daily gift unclaimed → dialog → claim → paid spin', (tester) async {
    final s = await setUpServices({'USER_POINT': 0});
    await pumpApp(tester, const HomeShell());
    await tester.tap(find.text('Chơi gì?'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('spin-button')));
    await tester.pumpAndSettle();
    expect(find.text('Bạn đã hết điểm'), findsOneWidget);
    await tester.tap(find.byKey(const Key('oop-claim')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 11));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('result-text')), findsOneWidget);
    expect(s.economy.points.value, 4, reason: '+5 daily, -1 spin');
  });

  testWidgets('elimination mode removes picked items until one is left', (tester) async {
    final s = await setUpServices({'USER_POINT': 50, EconomyStore.kLastDailyClaim: today()});
    final wheel = Wheel(
      id: 'w1',
      name: 'Team',
      items: [for (final l in ['An', 'Bình', 'Chi']) WheelItem(id: l, label: l, color: 0xFFEF5350)],
      spinDurationSec: 2,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );
    await s.wheels.save(wheel);
    await pumpApp(tester, SpinScreen(wheel: wheel));
    await tester.tap(find.byKey(const Key('mode-elimination')));
    await tester.pumpAndSettle();
    await spinAndWait(tester);
    await tester.tap(find.text('Đóng'));
    await tester.pumpAndSettle();
    expect(find.text('Còn 2 mục'), findsOneWidget);
    await spinAndWait(tester);
    expect(find.text('Cuối cùng còn lại'), findsOneWidget);
    await tester.tap(find.text('Đóng'));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.byKey(const Key('spin-button'))).onPressed, isNull);
    await tester.tap(find.text('Làm lại'));
    await tester.pumpAndSettle();
    expect(find.text('Còn 3 mục'), findsOneWidget);
    expect(s.economy.points.value, 48);
  });

  testWidgets('create a wheel: validation, save, appears on home', (tester) async {
    final s = await setUpServices({'USER_POINT': 10});
    await pumpApp(tester, const HomeShell());
    await tester.tap(find.byKey(const Key('fab-create')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('editor-save')));
    await tester.pumpAndSettle();
    expect(find.text('Hãy đặt tên cho vòng quay\nCần ít nhất 2 mục'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('editor-name')), 'Ai rửa bát?');
    await tester.enterText(find.byKey(const Key('editor-item-0')), 'Bố');
    await tester.enterText(find.byKey(const Key('editor-item-1')), 'Mẹ');
    await tester.tap(find.byKey(const Key('editor-save')));
    await tester.pumpAndSettle();
    expect(s.wheels.wheels.value.single.name, 'Ai rửa bát?');
    expect(s.wheels.wheels.value.single.items.map((i) => i.label), ['Bố', 'Mẹ']);
    expect(find.text('Ai rửa bát?'), findsWidgets);
  });

  testWidgets('beyond 5 free wheels the user is offered a rewarded ad for a slot', (tester) async {
    final s = await setUpServices({'USER_POINT': 10});
    for (var i = 0; i < 5; i++) {
      await s.wheels.save(Wheel(id: 'w$i', name: 'W$i', items: const [WheelItem(id: 'a', label: 'A', color: 0), WheelItem(id: 'b', label: 'B', color: 0)], createdAt: DateTime(2026), updatedAt: DateTime(2026)));
    }
    await pumpApp(tester, const HomeShell());
    await tester.tap(find.byKey(const Key('fab-create')));
    await tester.pumpAndSettle();
    expect(find.text('Mở thêm 1 vòng quay'), findsOneWidget);
    await tester.tap(find.text('Huỷ'));
    await tester.pumpAndSettle();
    expect(s.wheels.wheels.value, hasLength(5));
  });

  testWidgets('onboarding: switch to English and start', (tester) async {
    final s = await setUpServices({'USER_POINT': 10, 'pref_onboarding_done': false});
    await pumpApp(tester, const OnboardingScreen());
    expect(find.text('Không biết chọn gì? Quay đi!'), findsOneWidget);
    await tester.runAsync(() async {
      await tester.tap(find.text('English'));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pumpAndSettle();
    expect(find.text("Can't decide? Spin it!"), findsOneWidget);
    await tester.tap(find.byKey(const Key('onboarding-next')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('onboarding-next')));
    await tester.pumpAndSettle();
    expect(find.text('Points are only used in the app and have no cash value.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('onboarding-next')));
    await tester.pumpAndSettle();
    expect(find.text('Ready-made wheels'), findsOneWidget);
    expect(find.text('What to eat?'), findsOneWidget, reason: 'English theme content');
    expect(s.settings.onboardingDone, isTrue);
    expect(s.settings.language, 'en');
  });

  testWidgets('earn screen: daily claim once, ads unavailable without consent', (tester) async {
    final s = await setUpServices({'USER_POINT': 1});
    await pumpApp(tester, const EarnScreen());
    await tester.tap(find.byKey(const Key('earn-claim')));
    await tester.pumpAndSettle();
    expect(s.economy.points.value, 6);
    expect(tester.widget<FilledButton>(find.byKey(const Key('earn-claim'))).onPressed, isNull);
    expect(tester.widget<FilledButton>(find.byKey(const Key('earn-watch'))).onPressed, isNull);
    expect(find.text('Điểm chỉ dùng để quay trong app, không quy đổi thành tiền hay quà.', skipOffstage: false), findsOneWidget);
  });

  testWidgets('history lists spins and can be cleared', (tester) async {
    final s = await setUpServices();
    await s.history.add(SpinRecord(id: '1', wheelId: 'builtin:eat', wheelName: 'Ăn gì?', mode: SpinMode.normal, results: const ['Phở'], at: DateTime(2026, 12, 20, 12)));
    await s.history.add(SpinRecord(id: '2', wheelId: 'builtin:eat', wheelName: 'Ăn gì?', mode: SpinMode.multi, results: const ['Phở', 'Xôi'], at: DateTime(2026, 12, 20, 13)));
    await pumpApp(tester, const HomeShell());
    await tester.tap(find.text('Lịch sử'));
    await tester.pumpAndSettle();
    expect(find.text('Phở'), findsOneWidget);
    expect(find.text('Phở, Xôi'), findsOneWidget);
    await tester.tap(find.byKey(const Key('history-clear')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xoá').last);
    await tester.pumpAndSettle();
    expect(s.history.records.value, isEmpty);
  });

  testWidgets('settings: version, theme and language', (tester) async {
    final s = await setUpServices();
    await pumpApp(tester, const SettingsScreen());
    expect(find.text('2.0.0 (10)'), findsOneWidget);
    await tester.tap(find.text('Tối'));
    await tester.pumpAndSettle();
    expect(s.settings.themeMode.value, ThemeMode.dark);
    await tester.runAsync(() async {
      await tester.tap(find.text('EN'));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsOneWidget);
    expect(s.settings.language, 'en');
  });

  testWidgets('optional update arriving during splash: prompt stays, Home replaces Splash (no back arrow)', (tester) async {
    final s = await setUpServices();
    AppGateTestHooks.reset();
    await pumpApp(tester, const SplashScreen(maxWait: Duration(milliseconds: 500)), settle: false);
    // Config with a newer optional version lands while Splash is showing.
    s.config.current.value = const RemoteConfig(update: UpdateConfig(latestVersionCode: 11, minVersionCode: 0, latestVersionName: '2.1.0'));
    await tester.pump();
    await tester.pump();
    expect(find.byType(OptionalUpdateDialog), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 600)); // Splash navigates
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(OptionalUpdateDialog), findsOneWidget, reason: 'the prompt must survive the Splash → Home swap');
    expect(find.byType(SplashScreen), findsNothing);
    expect(find.byType(HomeShell), findsOneWidget);
    expect(find.byType(BackButton), findsNothing);
    await tester.pump(const Duration(seconds: 6)); // let the network timeout timer expire
  });
}
