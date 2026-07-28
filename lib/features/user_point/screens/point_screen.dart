import 'dart:ui';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:lucky_round/features/user_point/repositories/user_point_repository.dart';
import 'package:lucky_round/config/app_defaults.dart';
import 'package:lucky_round/services/ads/consent_gateway.dart';
import 'package:lucky_round/widgets/button_ads_widget.dart';
import 'package:lucky_round/widgets/custom_container_widget.dart';

void showPointBottomSheet(BuildContext context) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.black.withOpacity(0.3),
    builder: (_) => const PointScreen(),
  );
}

class PointScreen extends StatelessWidget {
  const PointScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.9,
      minChildSize: 0.5,
      maxChildSize: 0.9,
      builder: (context, scrollController) {
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
          child: Container(
            color: Colors.white,
            child: Stack(
              children: [
                // Nền cam cam phía trên + blur + icon chìm
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: 240,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.asset(
                        'assets/images/bg-point.png',
                        fit: BoxFit.cover,
                      ),
                      Positioned(
                        top: 50,
                        left: 0,
                        right: 0,
                        child: Image.asset(
                          'assets/images/ic-point.png',
                          width: 60,
                          height: 60,
                          color: Colors.white.withOpacity(0.2),
                        ),
                      ),
                      BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                        child: Container(color: Colors.transparent),
                      ),
                    ],
                  ),
                ),

                // Nội dung
                Positioned.fill(
                  child: SafeArea(
                    top: false,
                    child: LayoutBuilder(
                      builder: (context, constraints) => SingleChildScrollView(
                        controller: scrollController,
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: constraints.maxHeight,
                          ),
                          // Giữ được `Spacer` khi còn chỗ trống, nhưng vẫn cuộn
                          // được khi màn hình thấp hoặc font scale lớn.
                          child: IntrinsicHeight(
                            child: Column(
                              children: [
                                const SizedBox(height: 24),
                                Align(
                                  alignment: Alignment.topRight,
                                  child: GestureDetector(
                                    onTap: () => Navigator.pop(context),
                                    child: CustomContainerWidget(
                                      width: 40,
                                      height: 40,
                                      borderRadius: 40,
                                      child: const Icon(
                                        Icons.close_rounded,
                                        size: 24,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 20),

                                // Box điểm thưởng hiện tại
                                CustomContainerWidget(
                                  width: 240,
                                  height: 80,
                                  borderRadius: 16,
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.center,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Image.asset(
                                        'assets/images/ic-point.png',
                                        width: 36,
                                        height: 36,
                                      ),
                                      const SizedBox(width: 10),
                                      Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'your_points'.tr(),
                                            style: TextStyle(
                                              fontFamily: 'SF Pro Text',
                                              fontSize: 14,
                                            ),
                                          ),
                                          // const SizedBox(height: 4),
                                          ValueListenableBuilder<int>(
                                            valueListenable: UserPointRepository
                                                .instance
                                                .pointNotifier,
                                            builder: (context, point, _) =>
                                                Text(
                                                  '$point',
                                                  style: const TextStyle(
                                                    fontSize: 24,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                const Spacer(),
                                // Tiêu đề & mô tả
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    'points'.tr(),
                                    style: TextStyle(
                                      fontFamily: 'SF Pro Text',
                                      fontSize: 20,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 12),
                                RichText(
                                  text: TextSpan(
                                    style: TextStyle(
                                      fontFamily: 'SF Pro Text',
                                      fontSize: 14,
                                      height: 1.5,
                                      color: Colors.black,
                                    ),
                                    children: [
                                      TextSpan(
                                        text:
                                            '${'point_description_part1'.tr()} ',
                                      ),
                                      TextSpan(
                                        text: 'point_minus_one'.tr(),
                                        style: TextStyle(
                                          fontFamily: 'SF Pro Text',
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      TextSpan(
                                        text:
                                            '.\n\n${'point_description_part2'.tr()} ',
                                      ),
                                      TextSpan(
                                        text: 'point_plus_one'.tr(),
                                        style: TextStyle(
                                          fontFamily: 'SF Pro Text',
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      TextSpan(
                                        text: ' ${'point_to_account'.tr()}.',
                                      ),
                                    ],
                                  ),
                                ),
                                const Spacer(flex: 2),
                                ButtonAdsWidget(
                                  padding: EdgeInsets.zero,
                                  onCaculate: () async {},
                                  isReward: true,
                                ),

                                const SizedBox(height: 12),

                                // Nút đóng
                                GestureDetector(
                                  onTap: () => Navigator.pop(context),
                                  child: CustomContainerWidget(
                                    height: 50,
                                    width: double.infinity,
                                    borderRadius: 50,
                                    child: Center(
                                      child: Text(
                                        'close'.tr(),
                                        style: TextStyle(
                                          fontFamily: 'SF Pro Text',
                                          fontSize: 14,
                                          color: AppDefaults.primaryColor,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 12),
                                const PrivacyOptionsEntry(),
                                const Spacer(flex: 1),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Entry point "Privacy choices" bắt buộc của UMP. Đặt tại `PointScreen` vì app
/// không có màn hình Settings, còn đây là nơi duy nhất người dùng tương tác với
/// quảng cáo và mở được từ header ở mọi màn hình.
class PrivacyOptionsEntry extends StatefulWidget {
  const PrivacyOptionsEntry({super.key});

  @override
  State<PrivacyOptionsEntry> createState() => _PrivacyOptionsEntryState();
}

class _PrivacyOptionsEntryState extends State<PrivacyOptionsEntry> {
  bool _opening = false;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<ConsentResult>(
      // `ensureReady` được memoize ở service: gọi từ đây không khởi động lại
      // luồng consent, chỉ đọc kết quả của phiên hiện tại.
      future: ConsentGateway.instance.ensureReady(),
      builder: (context, snapshot) {
        final result = snapshot.data;
        if (result == null || !result.privacyOptionsRequired) {
          return const SizedBox.shrink();
        }
        return TextButton(
          onPressed: _opening ? null : _openForm,
          child: Text(
            'privacy_options'.tr(),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'SF Pro Text',
              fontSize: 13,
              decoration: TextDecoration.underline,
              color: AppDefaults.primaryColor,
            ),
          ),
        );
      },
    );
  }

  /// Lỗi form được nuốt có chủ đích: không hiển thị mã lỗi kỹ thuật cho người dùng.
  Future<void> _openForm() async {
    setState(() => _opening = true);
    await ConsentGateway.instance.showPrivacyOptionsForm();
    if (mounted) setState(() => _opening = false);
  }
}
