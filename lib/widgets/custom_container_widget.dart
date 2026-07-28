import 'package:flutter/material.dart';

class CustomContainerWidget extends StatelessWidget {
  final double width;
  final double? height;
  final double borderRadius;
  final Widget? child;
  final Color? background;

  const CustomContainerWidget({
    Key? key,
    required this.width,
    required this.height,
    required this.borderRadius,
    this.child,
    this.background,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: (height != null) ? height : null,
      decoration: BoxDecoration(
        color: (background != null)
            ? background
            : Colors.white.withOpacity(0.4),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.1),
            offset: const Offset(1, 1),
            blurRadius: 2,
          ),
        ],
        borderRadius: BorderRadius.circular(borderRadius),
      ),
      child: child,
    );
  }
}
