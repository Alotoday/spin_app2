import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:lucky_round/app_services.dart';
import 'package:lucky_round/features/splash/splash_screen.dart';
import 'package:lucky_round/features/update/app_gate.dart';
import 'package:lucky_round/ui/theme.dart';

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

class LuckyRoundApp extends StatelessWidget {
  final Widget home;
  const LuckyRoundApp({super.key, this.home = const SplashScreen()});

  @override
  Widget build(BuildContext context) {
    final s = AppServices.I;
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: s.settings.themeMode,
      builder: (context, mode, _) => MaterialApp(
        title: 'LuckyRound',
        debugShowCheckedModeBanner: false,
        navigatorKey: navigatorKey,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: mode,
        locale: context.locale,
        supportedLocales: context.supportedLocales,
        localizationsDelegates: context.localizationDelegates,
        builder: (context, child) => AppGate(
          config: s.config,
          prefs: s.prefs,
          buildNumber: s.buildNumber,
          navigatorKey: navigatorKey,
          child: child ?? const SizedBox.shrink(),
        ),
        home: home,
      ),
    );
  }
}
