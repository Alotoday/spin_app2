import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:lucky_round/config/app_config.dart';
import 'package:lucky_round/config/release_config.dart';
import 'package:lucky_round/core/launcher.dart';
import 'package:lucky_round/core/locale_util.dart';
import 'package:lucky_round/features/update/update_policy.dart';
import 'package:lucky_round/remote/remote_config.dart';
import 'package:lucky_round/remote/remote_config_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Wraps the whole app (MaterialApp.builder). Replaces the app with a blocking
/// screen for a forced update or maintenance, and shows the optional update
/// dialog at most once per session (and not while snoozed).
class AppGate extends StatefulWidget {
  final RemoteConfigService config;
  final SharedPreferences prefs;
  final int buildNumber;
  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;
  final DateTime Function() now;

  const AppGate({
    super.key,
    required this.config,
    required this.prefs,
    required this.buildNumber,
    required this.navigatorKey,
    required this.child,
    this.now = DateTime.now,
  });

  @override
  State<AppGate> createState() => _AppGateState();
}

class _AppGateState extends State<AppGate> with WidgetsBindingObserver {
  static bool _optionalShownThisSession = false;

  @override
  void initState() {
    super.initState();
    widget.config.current.addListener(_onConfig);
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeShowOptional());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.config.current.removeListener(_onConfig);
    super.dispose();
  }

  bool get _blocking {
    final cfg = widget.config.value;
    return cfg.maintenance.enabled ||
        UpdatePolicy.evaluate(buildNumber: widget.buildNumber, config: cfg.update) == UpdateRequirement.force;
  }

  /// The blocking screens sit above the Navigator, so a PopScope there cannot
  /// stop Android back from closing the app. Swallow it here instead.
  @override
  Future<bool> didPopRoute() async => _blocking;

  void _onConfig() {
    if (!mounted) return;
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeShowOptional());
  }

  void _maybeShowOptional() {
    if (!mounted || _optionalShownThisSession) return;
    final cfg = widget.config.value;
    if (cfg.maintenance.enabled) return;
    final req = UpdatePolicy.evaluate(buildNumber: widget.buildNumber, config: cfg.update);
    if (req != UpdateRequirement.optional) return;
    if (UpdatePolicy.isSnoozed(widget.prefs, cfg.update, widget.now())) return;
    final nav = widget.navigatorKey.currentState;
    final ctx = widget.navigatorKey.currentContext;
    if (nav == null || ctx == null) return;
    _optionalShownThisSession = true;
    unawaited(showDialog<void>(
      context: ctx,
      barrierDismissible: false,
      builder: (dialogCtx) => OptionalUpdateDialog(
        update: cfg.update,
        onLater: () async {
          await UpdatePolicy.snoozeNow(widget.prefs, cfg.update, widget.now());
          if (dialogCtx.mounted) Navigator.of(dialogCtx).pop();
        },
        onUpdate: () async {
          await launchStoreUrl(cfg.update.storeUrl, fallback: AppConfig.playStoreUrl);
          if (dialogCtx.mounted) Navigator.of(dialogCtx).pop();
        },
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final cfg = widget.config.value;
    final req = UpdatePolicy.evaluate(buildNumber: widget.buildNumber, config: cfg.update);
    if (req == UpdateRequirement.force) {
      return ForceUpdateScreen(update: cfg.update);
    }
    if (cfg.maintenance.enabled) {
      return MaintenanceScreen(
        maintenance: cfg.maintenance,
        onRetry: () => widget.config.refresh(force: true),
      );
    }
    return widget.child;
  }
}

/// Test hook: a new process starts with the optional prompt not yet shown.
class AppGateTestHooks {
  @visibleForTesting
  static void reset() => _AppGateState._optionalShownThisSession = false;
}

class OptionalUpdateDialog extends StatelessWidget {
  final UpdateConfig update;
  final VoidCallback onLater;
  final VoidCallback onUpdate;

  const OptionalUpdateDialog({super.key, required this.update, required this.onLater, required this.onUpdate});

  @override
  Widget build(BuildContext context) {
    final notes = UpdatePolicy.localized(update.notes, currentLang(context));
    return AlertDialog(
      icon: const Icon(Icons.system_update_rounded),
      title: Text('update.optional_title'.tr()),
      content: Text(notes.isEmpty
          ? 'update.optional_body'.tr(args: [update.latestVersionName])
          : '${'update.optional_body'.tr(args: [update.latestVersionName])}\n\n$notes'),
      actions: [
        TextButton(onPressed: onLater, child: Text('update.later'.tr())),
        FilledButton(onPressed: onUpdate, child: Text('update.update'.tr())),
      ],
    );
  }
}

/// Full-screen, cannot be dismissed (back is swallowed): only "Update".
class ForceUpdateScreen extends StatelessWidget {
  final UpdateConfig update;
  const ForceUpdateScreen({super.key, required this.update});

  @override
  Widget build(BuildContext context) {
    final notes = UpdatePolicy.localized(update.notes, currentLang(context));
    return PopScope(
      canPop: false,
      child: _BlockingScaffold(
        icon: Icons.system_update_rounded,
        title: 'update.force_title'.tr(),
        body: notes.isEmpty ? 'update.force_body'.tr() : '${'update.force_body'.tr()}\n\n$notes',
        primaryLabel: 'update.update'.tr(),
        onPrimary: () => launchStoreUrl(update.storeUrl, fallback: AppConfig.playStoreUrl),
      ),
    );
  }
}

class MaintenanceScreen extends StatefulWidget {
  final MaintenanceConfig maintenance;
  final Future<void> Function() onRetry;
  const MaintenanceScreen({super.key, required this.maintenance, required this.onRetry});

  @override
  State<MaintenanceScreen> createState() => _MaintenanceScreenState();
}

class _MaintenanceScreenState extends State<MaintenanceScreen> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final msg = UpdatePolicy.localized(widget.maintenance.message, currentLang(context));
    final privacy = ReleaseConfig.current;
    return PopScope(
      canPop: false,
      child: _BlockingScaffold(
        icon: Icons.construction_rounded,
        title: 'maintenance.title'.tr(),
        body: msg.isEmpty ? 'maintenance.body'.tr() : msg,
        primaryLabel: 'maintenance.retry'.tr(),
        busy: _busy,
        onPrimary: () async {
          setState(() => _busy = true);
          await widget.onRetry();
          if (mounted) setState(() => _busy = false);
        },
        secondaryLabel: privacy.hasPrivacyPolicy ? 'settings.privacy_policy'.tr() : null,
        onSecondary: privacy.hasPrivacyPolicy ? () => launchWebUrl(privacy.privacyPolicyUrl) : null,
      ),
    );
  }
}

class _BlockingScaffold extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;
  final String primaryLabel;
  final VoidCallback onPrimary;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;
  final bool busy;

  const _BlockingScaffold({
    required this.icon,
    required this.title,
    required this.body,
    required this.primaryLabel,
    required this.onPrimary,
    this.secondaryLabel,
    this.onSecondary,
    this.busy = false,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircleAvatar(radius: 44, backgroundColor: scheme.primaryContainer, child: Icon(icon, size: 44, color: scheme.onPrimaryContainer)),
                const SizedBox(height: 24),
                Text(title, textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 12),
                Text(body, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge),
                const SizedBox(height: 28),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: busy ? null : onPrimary,
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                    child: busy ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5)) : Text(primaryLabel),
                  ),
                ),
                if (secondaryLabel != null) ...[
                  const SizedBox(height: 8),
                  TextButton(onPressed: onSecondary, child: Text(secondaryLabel!)),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
