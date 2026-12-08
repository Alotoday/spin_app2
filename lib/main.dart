import 'dart:async';
import 'dart:ui';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:lucky_round/app.dart';
import 'package:lucky_round/app_services.dart';
import 'package:lucky_round/config/release_config.dart';
import 'package:lucky_round/data/migration.dart';
import 'package:lucky_round/data/stores.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await EasyLocalization.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  await ReleaseConfig.load();

  var buildNumber = 0;
  var versionName = '';
  try {
    final info = await PackageInfo.fromPlatform();
    buildNumber = int.tryParse(info.buildNumber) ?? 0;
    versionName = info.version;
  } catch (_) {}

  final services = AppServices.I = AppServices.create(prefs, buildNumber: buildNumber, versionName: versionName);
  // Fresh install → initial points; update from the store version → keep points,
  // language and theme (SPEC-APP §11). Runs once.
  await Migration.run(prefs, initialPoints: services.rules.initialPoints);
  await services.counters.startSession();

  final lang = services.settings.language ?? SettingsStore.defaultLanguageFor(PlatformDispatcher.instance.locale.languageCode);

  runApp(EasyLocalization(
    supportedLocales: const [Locale('en'), Locale('vi')],
    path: 'lib/l10n',
    fallbackLocale: const Locale('en'),
    startLocale: Locale(lang),
    saveLocale: false,
    child: const LuckyRoundApp(),
  ));

  // Remote config never blocks startup (4 s timeout inside the client). Then
  // send telemetry queued by previous sessions.
  unawaited(services.config.refresh().whenComplete(services.sendTelemetry));
  String appLang() => services.settings.language ?? lang;
  AppLifecycleListener(
    onResume: () => unawaited(services.config.refresh()),
    onPause: () => unawaited(services
        .recordTelemetrySegment(lang: appLang(), countryCode: PlatformDispatcher.instance.locale.countryCode)
        .then((_) => services.sendTelemetry())),
  );
}
