import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:lucky_round/services/shared_preferences/system_config_storage.dart';
import 'package:lucky_round/utils/color_util.dart';

class DialogWatchAdWidget extends StatelessWidget {
  final VoidCallback onWatchAd;

  const DialogWatchAdWidget({Key? key, required this.onWatchAd})
    : super(key: key);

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
                    onPressed: onWatchAd,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: ColorUtil.fromHex(
                        SystemConfigStorage.instance
                            .getSystemConfigFromStorage()
                            .primaryColor,
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
                    ),
                    child: Text(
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
                    onPressed: () => Navigator.of(context).pop(),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
                    ),
                    child: Text(
                      'close'.tr(),
                      style: TextStyle(
                        color: ColorUtil.fromHex(
                          SystemConfigStorage.instance
                              .getSystemConfigFromStorage()
                              .primaryColor,
                        ),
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
