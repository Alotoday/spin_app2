import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucky_round/ads/consent_gateway.dart';
import 'package:lucky_round/app.dart';
import 'package:lucky_round/app_services.dart';
import 'package:lucky_round/features/spin/spin_feedback.dart';
import 'package:shared_preferences/shared_preferences.dart';

class NoConsent implements ConsentProvider {
  @override
  Future<ConsentResult> ensureReady() async => ConsentResult.blocked;
  @override
  Future<String?> showPrivacyOptionsForm() async => null;
}

/// Fresh services on mock SharedPreferences. Ads are not initialized (no
/// consent), so the app behaves like a device without ad consent.
Future<AppServices> setUpServices([Map<String, Object> values = const {}]) async {
  SharedPreferences.setMockInitialValues({'migrated_v2': true, 'pref_onboarding_done': true, ...values});
  await EasyLocalization.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  SpinFeedback.audioAvailable = false;
  return AppServices.I = AppServices.create(prefs, buildNumber: 10, versionName: '2.0.0', consent: NoConsent());
}

Future<void> pumpApp(WidgetTester tester, Widget home, {String lang = 'vi', bool settle = true}) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  // Translations and theme JSON are read from real assets: let that I/O finish
  // outside the fake-async zone.
  await tester.runAsync(() async {
    await tester.pumpWidget(EasyLocalization(
      supportedLocales: const [Locale('en'), Locale('vi')],
      path: 'lib/l10n',
      fallbackLocale: const Locale('en'),
      startLocale: Locale(lang),
      saveLocale: false,
      child: LuckyRoundApp(home: home),
    ));
    for (var i = 0; i < 20 && find.byType(MaterialApp).evaluate().isEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await tester.pump();
    }
    await Future<void>.delayed(const Duration(milliseconds: 100));
  });
  if (settle) await tester.pumpAndSettle();
}
