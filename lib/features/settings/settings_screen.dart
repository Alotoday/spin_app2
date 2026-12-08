import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:in_app_review/in_app_review.dart';
import 'package:lucky_round/app_services.dart';
import 'package:lucky_round/config/app_config.dart';
import 'package:lucky_round/config/release_config.dart';
import 'package:lucky_round/core/launcher.dart';
import 'package:lucky_round/core/locale_util.dart';
import 'package:lucky_round/ui/widgets.dart';

/// Settings (SPEC-APP §3.8).
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppServices.I;
    final release = ReleaseConfig.current;
    final lang = currentLang(context);
    return Scaffold(
      appBar: AppBar(title: Text('nav.settings'.tr())),
      body: ListView(padding: const EdgeInsets.only(bottom: 24), children: [
        SectionTitle('settings.general'.tr()),
        ListTile(
          leading: const Icon(Icons.language_rounded),
          title: Text('settings.language'.tr()),
          trailing: SegmentedButton<String>(
            key: const Key('settings-language'),
            segments: const [ButtonSegment(value: 'vi', label: Text('VI')), ButtonSegment(value: 'en', label: Text('EN'))],
            selected: {lang},
            showSelectedIcon: false,
            onSelectionChanged: (v) async {
              await s.settings.setLanguage(v.first);
              if (context.mounted) await context.setLocale(Locale(v.first));
            },
          ),
        ),
        ValueListenableBuilder<ThemeMode>(
          valueListenable: s.settings.themeMode,
          builder: (_, mode, __) => ListTile(
            leading: const Icon(Icons.brightness_6_rounded),
            title: Text('settings.theme'.tr()),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: SegmentedButton<ThemeMode>(
                segments: [
                  ButtonSegment(value: ThemeMode.system, label: Text('settings.theme_system'.tr())),
                  ButtonSegment(value: ThemeMode.light, label: Text('settings.theme_light'.tr())),
                  ButtonSegment(value: ThemeMode.dark, label: Text('settings.theme_dark'.tr())),
                ],
                selected: {mode},
                showSelectedIcon: false,
                onSelectionChanged: (v) => s.settings.setThemeMode(v.first),
              ),
            ),
          ),
        ),
        ValueListenableBuilder<bool>(
          valueListenable: s.settings.soundOn,
          builder: (_, v, __) => SwitchListTile(secondary: const Icon(Icons.volume_up_rounded), title: Text('settings.sound'.tr()), value: v, onChanged: s.settings.setSound),
        ),
        ValueListenableBuilder<bool>(
          valueListenable: s.settings.hapticsOn,
          builder: (_, v, __) => SwitchListTile(secondary: const Icon(Icons.vibration_rounded), title: Text('settings.haptics'.tr()), value: v, onChanged: s.settings.setHaptics),
        ),
        SectionTitle('settings.privacy'.tr()),
        ValueListenableBuilder<bool>(
          valueListenable: s.ads.privacyOptionsRequired,
          builder: (_, required, __) => required
              ? ListTile(
                  leading: const Icon(Icons.privacy_tip_rounded),
                  title: Text('settings.privacy_options'.tr()),
                  onTap: s.ads.showPrivacyOptions,
                )
              : const SizedBox.shrink(),
        ),
        ListTile(
          leading: const Icon(Icons.policy_rounded),
          title: Text('settings.privacy_policy'.tr()),
          subtitle: release.hasPrivacyPolicy ? null : Text('settings.not_configured'.tr()),
          enabled: release.hasPrivacyPolicy,
          trailing: const Icon(Icons.open_in_new_rounded),
          onTap: () => launchWebUrl(release.privacyPolicyUrl),
        ),
        SectionTitle('settings.about'.tr()),
        ListTile(
          leading: const Icon(Icons.star_rate_rounded),
          title: Text('settings.rate'.tr()),
          onTap: () async {
            final review = InAppReview.instance;
            try {
              if (await review.isAvailable()) {
                await review.requestReview();
              } else {
                await launchStoreUrl(AppConfig.playStoreUrl);
              }
            } catch (_) {
              await launchStoreUrl(AppConfig.playStoreUrl);
            }
          },
        ),
        if (release.supportEmail.isNotEmpty)
          ListTile(
            leading: const Icon(Icons.mail_rounded),
            title: Text('settings.feedback'.tr()),
            onTap: () => launchEmail(release.supportEmail, subject: 'LuckyRound ${s.versionName} (${s.buildNumber})'),
          ),
        ListTile(
          leading: const Icon(Icons.info_outline_rounded),
          title: Text('settings.version'.tr()),
          subtitle: Text('${s.versionName} (${s.buildNumber})', key: const Key('settings-version')),
        ),
      ]),
    );
  }
}
