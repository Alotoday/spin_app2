import 'package:flutter/material.dart';
import 'package:lucky_round/features/user_point/repositories/user_point_repository.dart';
import 'package:lucky_round/features/user_point/screens/point_screen.dart';
import 'package:lucky_round/widgets/custom_container_widget.dart';
import 'package:lucky_round/widgets/liquid_glass/liquid_glass_setting.dart';

enum HeaderStyle { style1, style2, style3 }

class HeaderWidget extends StatelessWidget {
  final HeaderStyle style;
  final String? title;
  final VoidCallback? onPop;

  const HeaderWidget({Key? key, required this.style, this.title, this.onPop})
    : super(key: key);

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 80,
      // color: const Color(0xFFF2F1F6),
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Left widget (logo or back button)
          Positioned(
            left: 20,
            top: (style == HeaderStyle.style1) ? 5 : 10,
            child:
                style == HeaderStyle.style1
                    ? Image.asset('assets/images/logo-header.png', height: 60)
                    : (style == HeaderStyle.style2)
                    ? GestureDetector(
                      onTap: () {
                        if (onPop != null) {
                          onPop!();
                        } else {
                          Navigator.pop(context);
                        }
                      },
                      child: CustomContainerWidget(
                        width: 50,
                        height: 50,
                        borderRadius: 50,
                        child: const Icon(
                          Icons.arrow_back_ios_new_outlined,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                    )
                    : GestureDetector(
                      onTap: () => Navigator.pop(context),
                      child: CustomContainerWidget(
                        width: 100,
                        height: 50,
                        borderRadius: 50,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            SizedBox(
                              width: 20,
                              height: 20,
                              child: const Icon(
                                Icons.arrow_back_ios_new_outlined,
                                color: Colors.white,
                                size: 20,
                              ),
                            ),
                            Image.asset(
                              'assets/images/ic-spinwheel.png',
                              width: 28,
                              height: 28,
                            ),
                          ],
                        ),
                      ),
                    ),
          ),

          // Title (always centered if available)
          if (style == HeaderStyle.style2 && title != null)
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Text(
                title!,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                  letterSpacing: -0.224,
                  color: Colors.black,
                ),
              ),
            ),

          // Right widget (points)
          Positioned(
            right: 20,
            top: 10,
            child: GestureDetector(
              onTap: () => showPointBottomSheet(context), // GỌI HÀM TẠI ĐÂY
              child: CustomContainerWidget(
                width: 120,
                height: 50,
                borderRadius: 50,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Image.asset(
                      'assets/images/ic-point.png',
                      width: 28,
                      height: 28,
                      fit: BoxFit.contain,
                    ),
                    const SizedBox(width: 5),
                    ValueListenableBuilder<int>(
                      valueListenable:
                          UserPointRepository.instance.pointNotifier,
                      builder: (context, point, _) {
                        return Text(
                          '$point',
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            letterSpacing: -0.224,
                            color: Colors.white,
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
