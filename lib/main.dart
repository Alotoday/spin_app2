import 'dart:async';
import 'dart:ui';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lucky_round/config/app_defaults.dart';
import 'package:lucky_round/config/release_config.dart';
import 'package:lucky_round/features/update/app_gate.dart';
import 'package:lucky_round/remote/remote_config_service.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:lucky_round/features/home/screen/home_screen.dart';
import 'package:lucky_round/features/system_config/repositories/system_config_repository.dart';
import 'package:lucky_round/app_services.dart';
import 'package:lucky_round/services/shared_preferences/user_storage.dart';
import 'package:flutter_native_splash/flutter_native_splash.dart';

late SharedPreferences sharedPrefs;
late RemoteConfigService remoteConfig;
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Giữ splash lại
  FlutterNativeSplash.preserve(
    widgetsBinding: WidgetsFlutterBinding.ensureInitialized(),
  );

  await EasyLocalization.ensureInitialized();
  sharedPrefs = await SharedPreferences.getInstance();
  await _initialStorageService();
  await SystemConfigRepository.instance.seedInitialUserData();
  await ReleaseConfig.load();
  var buildNumber = 0;
  var versionName = '';
  try {
    final info = await PackageInfo.fromPlatform();
    buildNumber = int.tryParse(info.buildNumber) ?? 0;
    versionName = info.version;
  } catch (_) {}
  AppServices.I = AppServices.create(sharedPrefs, buildNumber: buildNumber, versionName: versionName);
  remoteConfig = AppServices.I.config;
  await AppServices.I.counters.startSession();

  // Không await network trước runApp: app luôn mở và quay được kể cả khi
  // API lỗi hoặc thiết bị offline.
  runApp(
    EasyLocalization(
      supportedLocales: const [Locale('en'), Locale('vi')],
      path: 'lib/l10n',
      fallbackLocale: const Locale(AppDefaults.fallbackLanguage),
      startLocale: Locale(
        AppDefaults.resolveLanguage(
          savedLanguage: UserStorage.instance.getUserLanguage(),
          deviceLanguageCode: PlatformDispatcher.instance.locale.languageCode,
        ),
      ),
      child: const MyApp(),
    ),
  );

  unawaited(_bootstrapRemoteServices());
  // Refresh on resume when the cached config is older than ttl_sec.
  AppLifecycleListener(onResume: () => unawaited(remoteConfig.refresh()));
}

Future<void> _initialStorageService() async {
  if (!UserStorage.instance.isValidBoolKey(UserStorage.USER_LOAD_INIT_DATA)) {
    await UserStorage.instance.initialUserStorage();
  }
}

/// Chạy nền sau `runApp()`: nạp cache → fetch config → chuẩn bị quảng cáo
/// đúng một lần cho cả phiên. Ad được giữ lại, chỉ hiển thị khi người dùng bấm.
Future<void> _bootstrapRemoteServices() async {
  // Consent + ads do not wait for the network; the config refresh runs in parallel.
  unawaited(remoteConfig.refresh());
  await AppServices.I.ads.init();
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    // Lấy theme hiện tại (sáng/tối)
    final brightness = MediaQuery.of(context).platformBrightness;

    // Set status bar màu tương ứng (áp dụng toàn cục)
    SystemChrome.setSystemUIOverlayStyle(
      brightness == Brightness.dark
          ? SystemUiOverlayStyle
                .light // Trắng
          : SystemUiOverlayStyle.dark, // Đen
    );

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.system,
      theme: ThemeData(
        brightness: Brightness.light,
        scaffoldBackgroundColor: Colors.transparent,
        fontFamily: 'SF_Pro_Rounded',
        pageTransitionsTheme: const PageTransitionsTheme(
          builders: {
            TargetPlatform.android: NoTransitionsBuilder(),
            TargetPlatform.iOS: NoTransitionsBuilder(),
          },
        ),
      ),
      darkTheme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: Colors.transparent,
        fontFamily: 'SF_Pro_Rounded',
        pageTransitionsTheme: const PageTransitionsTheme(
          builders: {
            TargetPlatform.android: NoTransitionsBuilder(),
            TargetPlatform.iOS: NoTransitionsBuilder(),
          },
        ),
      ),
      locale: context.locale,
      supportedLocales: context.supportedLocales,
      localizationsDelegates: context.localizationDelegates,
      navigatorKey: navigatorKey,
      builder: (context, child) => AppGate(
        config: remoteConfig,
        prefs: sharedPrefs,
        buildNumber: AppServices.I.buildNumber,
        navigatorKey: navigatorKey,
        child: child ?? const SizedBox.shrink(),
      ),
      home: const HomeScreen(),
    );
  }
}

class NoTransitionsBuilder extends PageTransitionsBuilder {
  const NoTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return child; // Không có animation
  }
}
