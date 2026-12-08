import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucky_round/features/update/app_gate.dart';
import 'package:lucky_round/features/update/update_policy.dart';
import 'package:lucky_round/remote/remote_config.dart';
import 'package:lucky_round/remote/remote_config_client.dart';
import 'package:lucky_round/remote/remote_config_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _CountingService extends RemoteConfigService {
  int refreshes = 0;
  _CountingService(SharedPreferences prefs) : super(prefs: prefs, client: RemoteConfigClient(), url: 'http://127.0.0.1:1/x', appCode: 'luckyround', platform: 'android');
  @override
  Future<void> refresh({bool force = false}) async => refreshes++;
}

RemoteConfig cfg({int latest = 0, int min = 0, bool maintenance = false}) => RemoteConfig(
      update: UpdateConfig(latestVersionCode: latest, latestVersionName: '2.1.0', minVersionCode: min, notes: const {'en': 'Bug fixes', 'vi': 'Sửa lỗi'}),
      maintenance: MaintenanceConfig(enabled: maintenance, message: const {'en': 'Back at 10:00', 'vi': 'Quay lại lúc 10:00'}),
    );

void main() {
  late SharedPreferences prefs;
  late _CountingService service;
  final navKey = GlobalKey<NavigatorState>();
  var now = DateTime(2026, 12, 20, 9);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    service = _CountingService(prefs);
    now = DateTime(2026, 12, 20, 9);
  });

  Future<void> pump(WidgetTester tester, RemoteConfig c, {int build = 10}) async {
    service.current.value = c;
    await tester.pumpWidget(MaterialApp(
      navigatorKey: navKey,
      builder: (context, child) => AppGate(config: service, prefs: prefs, buildNumber: build, navigatorKey: navKey, now: () => now, child: child!),
      home: const Scaffold(body: Text('HOME')),
    ));
    await tester.pumpAndSettle();
  }

  group('UpdatePolicy', () {
    test('build < min → force, build < latest → optional', () {
      expect(UpdatePolicy.evaluate(buildNumber: 10, config: const UpdateConfig()), UpdateRequirement.none);
      expect(UpdatePolicy.evaluate(buildNumber: 10, config: const UpdateConfig(latestVersionCode: 10, minVersionCode: 10)), UpdateRequirement.none);
      expect(UpdatePolicy.evaluate(buildNumber: 10, config: const UpdateConfig(latestVersionCode: 11)), UpdateRequirement.optional);
      expect(UpdatePolicy.evaluate(buildNumber: 10, config: const UpdateConfig(latestVersionCode: 12, minVersionCode: 11)), UpdateRequirement.force);
    });

    test('snooze lasts 3 days and resets for a newer version', () async {
      const u = UpdateConfig(latestVersionCode: 11);
      await UpdatePolicy.snoozeNow(prefs, u, now);
      expect(UpdatePolicy.isSnoozed(prefs, u, now.add(const Duration(days: 2))), isTrue);
      expect(UpdatePolicy.isSnoozed(prefs, u, now.add(const Duration(days: 3, minutes: 1))), isFalse);
      expect(UpdatePolicy.isSnoozed(prefs, const UpdateConfig(latestVersionCode: 12), now), isFalse);
    });

    test('localized falls back to English then any language', () {
      expect(UpdatePolicy.localized({'en': 'A', 'vi': 'B'}, 'vi'), 'B');
      expect(UpdatePolicy.localized({'en': 'A', 'vi': ''}, 'vi'), 'A');
      expect(UpdatePolicy.localized({'vi': 'B'}, 'en'), 'B');
      expect(UpdatePolicy.localized({}, 'en'), '');
    });
  });

  testWidgets('no requirement shows the app', (tester) async {
    await pump(tester, cfg());
    expect(find.text('HOME'), findsOneWidget);
  });

  testWidgets('forced update replaces the app and back does not escape', (tester) async {
    await pump(tester, cfg(latest: 12, min: 11));
    expect(find.byType(ForceUpdateScreen), findsOneWidget);
    expect(find.text('HOME'), findsNothing);
    expect(find.textContaining('Bug fixes'), findsOneWidget);
    final popped = await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(ForceUpdateScreen), findsOneWidget);
    expect(popped, isTrue, reason: 'route stack handled the back press without leaving');
  });

  testWidgets('maintenance screen shows the message and retries', (tester) async {
    await pump(tester, cfg(maintenance: true));
    expect(find.byType(MaintenanceScreen), findsOneWidget);
    expect(find.text('Back at 10:00'), findsOneWidget);
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(service.refreshes, 1);
    // Turning maintenance off brings the app back.
    service.current.value = cfg();
    await tester.pumpAndSettle();
    expect(find.text('HOME'), findsOneWidget);
  });

  testWidgets('optional update: dialog once per session, Later snoozes', (tester) async {
    AppGateTestHooks.reset();
    await pump(tester, cfg(latest: 11));
    expect(find.byType(OptionalUpdateDialog), findsOneWidget);
    await tester.tap(find.text('update.later'));
    await tester.pumpAndSettle();
    expect(find.byType(OptionalUpdateDialog), findsNothing);
    expect(UpdatePolicy.isSnoozed(prefs, const UpdateConfig(latestVersionCode: 11), now), isTrue);
    // Config change in the same session does not show it again.
    service.current.value = cfg(latest: 11);
    await tester.pumpAndSettle();
    expect(find.byType(OptionalUpdateDialog), findsNothing);
  });

  testWidgets('optional update is not shown while snoozed', (tester) async {
    AppGateTestHooks.reset();
    await UpdatePolicy.snoozeNow(prefs, const UpdateConfig(latestVersionCode: 11), now);
    await pump(tester, cfg(latest: 11));
    expect(find.byType(OptionalUpdateDialog), findsNothing);
  });
}
