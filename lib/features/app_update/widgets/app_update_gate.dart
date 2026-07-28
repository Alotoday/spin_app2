import 'package:flutter/material.dart';
import 'package:lucky_round/features/app_update/widgets/force_update_screen.dart';
import 'package:lucky_round/features/app_update/widgets/optional_update_prompt.dart';
import 'package:lucky_round/services/remote_config/remote_config_models.dart';
import 'package:lucky_round/services/remote_config/remote_config_repository.dart';

/// Đặt tại `MaterialApp.builder` để bao trọn cây app.
///
/// Client không tự so sánh version — chỉ đọc `app_update.decision` do server
/// quyết định. `off`/`none` không dựng UI nào.
class AppUpdateGate extends StatefulWidget {
  final Widget child;

  const AppUpdateGate({super.key, required this.child});

  @override
  State<AppUpdateGate> createState() => _AppUpdateGateState();
}

class _AppUpdateGateState extends State<AppUpdateGate> {
  /// Chỉ nằm trong RAM, cố ý không persist: nhắc tối đa một lần cho mỗi lần mở
  /// app, và cold start là một phiên mới.
  static bool _optionalPromptShownThisSession = false;

  final ValueNotifier<RemoteConfigSnapshot> _snapshot =
      RemoteConfigRepository.instance.snapshot;

  AppUpdateConfig? _config;
  bool _showOptionalPrompt = false;

  @override
  void initState() {
    super.initState();
    _snapshot.addListener(_onSnapshotChanged);
    _syncFromSnapshot();
  }

  @override
  void dispose() {
    _snapshot.removeListener(_onSnapshotChanged);
    super.dispose();
  }

  void _onSnapshotChanged() {
    if (mounted) setState(_syncFromSnapshot);
  }

  void _syncFromSnapshot() {
    final config = _snapshot.value.config?.appUpdate;
    _config = config;
    if (config?.decision == AppUpdateDecision.optional &&
        !_optionalPromptShownThisSession) {
      _optionalPromptShownThisSession = true;
      _showOptionalPrompt = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final config = _config;
    if (config == null) return widget.child;

    // Thay thế hẳn cây app thay vì phủ lên trên: không route nào còn sống để
    // quay lại và không widget quảng cáo nào được dựng khi đang bị chặn.
    if (config.decision == AppUpdateDecision.force) {
      return ForceUpdateScreen(config: config);
    }

    if (_showOptionalPrompt && config.decision == AppUpdateDecision.optional) {
      return Stack(
        children: [
          widget.child,
          OptionalUpdatePrompt(
            config: config,
            onDismiss: () => setState(() => _showOptionalPrompt = false),
          ),
        ],
      );
    }

    return widget.child;
  }
}
