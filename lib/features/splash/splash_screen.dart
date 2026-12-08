import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucky_round/app_services.dart';
import 'package:lucky_round/features/onboarding/onboarding_screen.dart';
import 'package:lucky_round/features/shell/home_shell.dart';
import 'package:lucky_round/ui/palette.dart';

/// Splash + consent (SPEC-APP §3.1): logo for at most ~2 s while UMP consent
/// runs; ads are initialized only after consent. Never waits for the network.
class SplashScreen extends StatefulWidget {
  final Duration maxWait;
  const SplashScreen({super.key, this.maxWait = const Duration(seconds: 2)});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  Future<void> _start() async {
    final s = AppServices.I;
    // Consent and ads start once the config refresh settles (≤ 4 s timeout in the
    // client), so a remote "ads off" also applies on a fresh install. The user
    // never waits for this: navigation happens after at most [maxWait].
    final adsReady = s.config.refresh().catchError((_) {}).then((_) => s.ads.init()).catchError((_) {});
    await Future.any([adsReady, Future<void>.delayed(widget.maxWait)]);
    if (!mounted) return;
    final done = AppServices.I.settings.onboardingDone;
    final next = PageRouteBuilder<void>(
      pageBuilder: (_, __, ___) => done ? const HomeShell() : const OnboardingScreen(),
      transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
    );
    final nav = Navigator.of(context);
    final self = ModalRoute.of(context)!;
    if (self.isCurrent) {
      nav.pushReplacement(next);
    } else {
      // A dialog (e.g. the optional-update prompt, shown as soon as the config
      // arrives) sits on top: pushReplacement would replace the dialog and
      // leave Splash underneath. Swap only this route, keep the dialog.
      nav.replace(oldRoute: self, newRoute: next);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Palette.brand,
      body: Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ClipRRect(borderRadius: BorderRadius.circular(28), child: Image.asset('assets/images/logo.png', width: 120, height: 120)),
          const SizedBox(height: 18),
          const Text('LuckyRound', style: TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w900)),
          const SizedBox(height: 28),
          const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 3)),
        ]),
      ),
    );
  }
}
