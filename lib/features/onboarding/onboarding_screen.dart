import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:lucky_round/app_services.dart';
import 'package:lucky_round/core/locale_util.dart';
import 'package:lucky_round/features/shell/home_shell.dart';
import 'package:lucky_round/ui/palette.dart';

/// First-run introduction (SPEC-APP §3.2). Users updating from the old app skip it.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _pages = PageController();
  int _page = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    final s = AppServices.I.settings;
    await s.setLanguage(currentLang(context));
    await s.setOnboardingDone();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const HomeShell()));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lang = currentLang(context);
    final pages = [
      _Page(
        icon: Icons.casino_rounded,
        color: Palette.brand,
        title: 'onboarding.p1_title'.tr(),
        body: 'onboarding.p1_body'.tr(),
        extra: Column(children: [
          Text('onboarding.p1_lang'.tr(), style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            key: const Key('onboarding-language'),
            segments: [ButtonSegment(value: 'vi', label: Text('lang.vi'.tr())), ButtonSegment(value: 'en', label: Text('lang.en'.tr()))],
            selected: {lang},
            onSelectionChanged: (v) => context.setLocale(Locale(v.first)),
          ),
        ]),
      ),
      _Page(icon: Icons.dashboard_customize_rounded, color: const Color(0xFF26A69A), title: 'onboarding.p2_title'.tr(), body: 'onboarding.p2_body'.tr()),
      _Page(
        icon: Icons.stars_rounded,
        color: Palette.pointGold,
        title: 'onboarding.p3_title'.tr(),
        body: 'onboarding.p3_body'.tr(),
        extra: Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              const Icon(Icons.info_outline_rounded),
              const SizedBox(width: 10),
              Expanded(child: Text('onboarding.p3_note'.tr(), style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600))),
            ]),
          ),
        ),
      ),
    ];
    final last = _page == pages.length - 1;
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Align(
            alignment: Alignment.topRight,
            child: TextButton(key: const Key('onboarding-skip'), onPressed: _finish, child: Text('onboarding.skip'.tr())),
          ),
          Expanded(
            child: PageView(controller: _pages, onPageChanged: (i) => setState(() => _page = i), children: pages),
          ),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < pages.length; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.all(4),
                width: i == _page ? 22 : 8,
                height: 8,
                decoration: BoxDecoration(color: i == _page ? Palette.brand : theme.colorScheme.outlineVariant, borderRadius: BorderRadius.circular(4)),
              ),
          ]),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const Key('onboarding-next'),
                onPressed: last ? _finish : () => _pages.nextPage(duration: const Duration(milliseconds: 300), curve: Curves.easeOut),
                child: Text((last ? 'onboarding.start' : 'onboarding.next').tr()),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

class _Page extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String body;
  final Widget? extra;
  const _Page({required this.icon, required this.color, required this.title, required this.body, this.extra});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 12),
      child: Column(children: [
        const SizedBox(height: 24),
        CircleAvatar(radius: 72, backgroundColor: color.withValues(alpha: 0.15), child: Icon(icon, size: 80, color: color)),
        const SizedBox(height: 28),
        Text(title, textAlign: TextAlign.center, style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900)),
        const SizedBox(height: 12),
        Text(body, textAlign: TextAlign.center, style: theme.textTheme.bodyLarge),
        if (extra != null) ...[const SizedBox(height: 24), extra!],
      ]),
    );
  }
}
