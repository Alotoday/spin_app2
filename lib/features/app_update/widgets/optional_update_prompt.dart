import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:lucky_round/config/app_defaults.dart';
import 'package:lucky_round/features/app_update/store_launcher.dart';
import 'package:lucky_round/services/remote_config/remote_config_models.dart';

/// Dialog nhắc cập nhật tuỳ chọn. Được dựng trực tiếp trong cây widget (không
/// qua `showDialog`) vì gate nằm trên `MaterialApp.builder`, phía trên
/// `Navigator` — không có route nào để push dialog vào.
class OptionalUpdatePrompt extends StatefulWidget {
  final AppUpdateConfig config;
  final VoidCallback onDismiss;

  const OptionalUpdatePrompt({
    super.key,
    required this.config,
    required this.onDismiss,
  });

  @override
  State<OptionalUpdatePrompt> createState() => _OptionalUpdatePromptState();
}

class _OptionalUpdatePromptState extends State<OptionalUpdatePrompt> {
  bool _launching = false;

  Future<void> _openStore() async {
    if (_launching) return;
    setState(() => _launching = true);
    await launchStoreUrl(widget.config.storeUrl);
    if (!mounted) return;
    widget.onDismiss();
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black.withValues(alpha: 0.5),
      child: GestureDetector(
        onTap: widget.onDismiss,
        child: Center(
          child: GestureDetector(
            onTap: () {},
            child: Container(
              width: 320,
              margin: const EdgeInsets.symmetric(horizontal: 24),
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    widget.config.messageTitle ?? 'update_title'.tr(),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    widget.config.messageBody ?? 'update_body_optional'.tr(),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 14, height: 1.5),
                  ),
                  const SizedBox(height: 24),
                  ElevatedButton(
                    onPressed: _launching ? null : _openStore,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppDefaults.primaryColor,
                      disabledBackgroundColor: AppDefaults.primaryColor,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
                    ),
                    child: Text(
                      'update_action_update'.tr(),
                      style: const TextStyle(color: Colors.white),
                    ),
                  ),
                  const SizedBox(height: 4),
                  TextButton(
                    onPressed: _launching ? null : widget.onDismiss,
                    style: TextButton.styleFrom(
                      foregroundColor: AppDefaults.primaryColor,
                    ),
                    child: Text('update_action_later'.tr()),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
