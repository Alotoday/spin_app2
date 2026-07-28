import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:lucky_round/config/app_defaults.dart';

/// Trả về `true` qua `Navigator.pop` khi người dùng xác nhận xem quảng cáo.
/// Dialog tự đóng đúng một lần; caller chịu trách nhiệm show quảng cáo.
class DialogWatchAdWidget extends StatefulWidget {
  const DialogWatchAdWidget({super.key});

  @override
  State<DialogWatchAdWidget> createState() => _DialogWatchAdWidgetState();
}

class _DialogWatchAdWidgetState extends State<DialogWatchAdWidget> {
  bool _closing = false;

  /// Cờ được gán đồng bộ trước `Navigator.pop`: chạm nhanh hai lần không thể
  /// pop hai route (lần thứ hai sẽ đóng luôn bottom sheet bên dưới).
  void _close(bool watchAd) {
    if (_closing) return;
    setState(() => _closing = true);
    Navigator.of(context).pop(watchAd);
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: Container(
        width: 320,
        height: 320,
        padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 20.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Icon
            Container(
              // padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.6),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Image.asset(
                'assets/images/ic-point.png',
                width: 40,
                height: 40,
              ),
            ),
            const SizedBox(height: 20),

            // Title
            Text(
              'watch_ad'.tr(),
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),

            // Description
            Text.rich(
              TextSpan(
                text: '${'confirm_watch_ad_1'.tr()} ',
                children: [
                  TextSpan(
                    text: 'confirm_watch_ad_2'.tr(),
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  TextSpan(text: ' ${'confirm_watch_ad_3'.tr()}'),
                ],
              ),
              textAlign: TextAlign.left,
              style: TextStyle(fontSize: 14),
            ),
            const Spacer(),
            // Buttons
            Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    onPressed: _closing ? null : () => _close(true),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppDefaults.primaryColor,
                      disabledBackgroundColor: AppDefaults.primaryColor,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
                    ),
                    child: _closing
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
                            'watch_ad'.tr(),
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.normal,
                            ),
                          ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    onPressed: _closing ? null : () => _close(false),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                      disabledBackgroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
                    ),
                    child: Text(
                      'close'.tr(),
                      style: TextStyle(
                        color: AppDefaults.primaryColor,
                        fontWeight: FontWeight.normal,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
