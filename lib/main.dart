// ignore_for_file: non_constant_identifier_names
import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lucky_round/features/home/screen/home_screen.dart';
import 'package:lucky_round/features/system_config/repositories/system_config_repository.dart';
import 'package:lucky_round/services/shared_preferences/system_config_storage.dart';
import 'package:lucky_round/services/shared_preferences/user_storage.dart';
import 'package:lucky_round/widgets/button_ads_widget.dart';
import 'package:flutter_native_splash/flutter_native_splash.dart';

late SharedPreferences sharedPrefs;

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Giữ splash lại
  FlutterNativeSplash.preserve(
    widgetsBinding: WidgetsFlutterBinding.ensureInitialized(),
  );

  await EasyLocalization.ensureInitialized();
  sharedPrefs = await SharedPreferences.getInstance();
  await Firebase.initializeApp();
  await _initialStorageService();
  await _processUserAndSystemConfigStorages();
  await AdsManager.init();
  runApp(
    EasyLocalization(
      supportedLocales: const [Locale('en'), Locale('vi')],
      path: 'lib/l10n',
      fallbackLocale: const Locale('vi'),
      startLocale: Locale(UserStorage.instance.getUserLanguage()),
      child: const MyApp(),
    ),
  );
}

Future<void> _initialStorageService() async {
  String AD_ID_ANDROID = 'AD_ID_ANDROID';
  String AD_ID_IOS = 'AD_ID_IOS';
  String USER_LOAD_INIT_DATA = 'USER_LOAD_INIT_DATA';

  if (!SystemConfigStorage.instance.isValidStringKey(AD_ID_ANDROID) ||
      !SystemConfigStorage.instance.isValidStringKey(AD_ID_IOS)) {
    await SystemConfigStorage.instance.initialSystemConfigStorage();
  }
  if (!UserStorage.instance.isValidBoolKey(USER_LOAD_INIT_DATA)) {
    await UserStorage.instance.initialUserStorage();
  }
}

Future<void> _processUserAndSystemConfigStorages() async {
  await SystemConfigRepository.instance.processSystemConfig();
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
