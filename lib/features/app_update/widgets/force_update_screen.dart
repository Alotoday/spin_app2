import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucky_round/config/app_defaults.dart';
import 'package:lucky_round/features/app_update/store_launcher.dart';
import 'package:lucky_round/services/remote_config/remote_config_models.dart';

/// Màn chặn cứng: thay thế toàn bộ cây app (kể cả `Navigator`) nên không còn
/// route nào để quay lại, không quảng cáo nào được dựng, và nút back bị nuốt
/// hẳn bởi observer bên dưới. Không có nút đóng, không có tap-ngoài-để-thoát.
class ForceUpdateScreen extends StatefulWidget {
  final AppUpdateConfig config;

  const ForceUpdateScreen({super.key, required this.config});

  @override
  State<ForceUpdateScreen> createState() => _ForceUpdateScreenState();
}

class _ForceUpdateScreenState extends State<ForceUpdateScreen>
    with WidgetsBindingObserver {
  bool _launching = false;
  bool _launchFailed = false;
  bool _linkCopied = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// `PopScope` không dùng được ở đây vì nó chỉ hoạt động khi có `ModalRoute`
  /// tổ tiên, mà màn này nằm trên `MaterialApp.builder` — phía trên `Navigator`.
  /// Cây app không được dựng nên `WidgetsApp.didPopRoute` trả về `false`, quyền
  /// xử lý back rơi xuống observer này và bị chặn tại đây.
  @override
  Future<bool> didPopRoute() async => true;

  Future<void> _openStore() async {
    setState(() {
      _launching = true;
      _linkCopied = false;
    });
    final launched = await launchStoreUrl(widget.config.storeUrl);
    if (!mounted) return;
    setState(() {
      _launching = false;
      _launchFailed = !launched;
    });
  }

  Future<void> _copyLink() async {
    final storeUrl = widget.config.storeUrl;
    if (storeUrl == null) return;
    await Clipboard.setData(ClipboardData(text: storeUrl));
    if (!mounted) return;
    setState(() => _linkCopied = true);
  }

  @override
  Widget build(BuildContext context) {
    final canCopyLink = isLaunchableStoreUrl(widget.config.storeUrl);
    return Material(
      color: Colors.white,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.asset(
                  'assets/images/ic-point.png',
                  width: 64,
                  height: 64,
                ),
                const SizedBox(height: 24),
                Text(
                  widget.config.messageTitle ?? 'update_title'.tr(),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  widget.config.messageBody ?? 'update_body_force'.tr(),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 14, height: 1.5),
                ),
                if (_launchFailed) ...[
                  const SizedBox(height: 12),
                  Text(
                    'update_store_error'.tr(),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 13, color: Colors.red),
                  ),
                ],
                const SizedBox(height: 28),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _launching ? null : _openStore,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppDefaults.primaryColor,
                      disabledBackgroundColor: AppDefaults.primaryColor,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
                    ),
                    child: _launching
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                Colors.white,
                              ),
                            ),
                          )
                        : Text(
                            _launchFailed
                                ? 'update_action_retry'.tr()
                                : 'update_action_update'.tr(),
                            style: const TextStyle(color: Colors.white),
                          ),
                  ),
                ),
                if (_launchFailed && canCopyLink) ...[
                  const SizedBox(height: 8),
                  TextButton.icon(
                    onPressed: _copyLink,
                    icon: Icon(
                      _linkCopied ? Icons.check_rounded : Icons.copy_rounded,
                      size: 18,
                    ),
                    label: Text('update_copy_link'.tr()),
                    style: TextButton.styleFrom(
                      foregroundColor: AppDefaults.primaryColor,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
