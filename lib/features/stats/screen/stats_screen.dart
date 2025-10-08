import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucky_round/dtos/spin_wheel_item_dto.dart';
import 'package:lucky_round/services/shared_preferences/user_storage.dart';
import 'package:lucky_round/widgets/custom_container_widget.dart';
import 'package:lucky_round/widgets/header_widget.dart';
import 'package:lucky_round/widgets/liquid_glass/liquid_glass_setting.dart';

class SpinStatisticsScreen extends StatefulWidget {
  final List<SpinWheelItemDTO> statistics;
  final int totalSpins;

  const SpinStatisticsScreen({
    super.key,
    required this.statistics,
    required this.totalSpins,
  });

  @override
  State<SpinStatisticsScreen> createState() => _SpinStatisticsScreenState();
}

class _SpinStatisticsScreenState extends State<SpinStatisticsScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );
    _scaleAnimation = CurvedAnimation(
      parent: _controller,
      curve: Curves.elasticOut,
    );

    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final themeCode = UserStorage.instance.getUserTheme();
    final brightness = MediaQuery.of(context).platformBrightness;

    SystemChrome.setSystemUIOverlayStyle(
      brightness == Brightness.dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
    );

    final backgroundImage =
        themeCode == 'light'
            ? 'assets/images/bg-light.png'
            : themeCode == 'dark'
            ? 'assets/images/bg-dark.png'
            : (brightness == Brightness.dark
                ? 'assets/images/bg-dark.png'
                : 'assets/images/bg-light.png');

    return Scaffold(
      extendBodyBehindAppBar: true,
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: BoxDecoration(
          image: DecorationImage(
            image: AssetImage(backgroundImage),
            fit: BoxFit.cover,
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              const HeaderWidget(style: HeaderStyle.style3),
              const SizedBox(height: 20),
              Expanded(
                child: ScaleTransition(
                  scale: _scaleAnimation,
                  child: Container(
                    width: MediaQuery.of(context).size.width - 40,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: CustomContainerWidget(
                      height: null,
                      width: MediaQuery.of(context).size.width,
                      borderRadius: 24,
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 40,
                        ),
                        child: ListView.separated(
                          itemCount: widget.statistics.length,
                          separatorBuilder:
                              (_, __) => const SizedBox(height: 20),
                          itemBuilder: (context, index) {
                            final item = widget.statistics[index];
                            return _buildStatBar(
                              item.name,
                              item.color,
                              item.count,
                              item.percent,
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 50),
              _buildBottomMenu(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatBar(String label, Color color, int count, int percent) {
    return Row(
      children: [
        SizedBox(
          width: 120,
          child: Text(
            label.toUpperCase(),
            maxLines: 1,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 16,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
        Expanded(
          child: Stack(
            children: [
              Container(
                height: 24,
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.3),
                  borderRadius: BorderRadius.circular(24),
                ),
              ),
              FractionallySizedBox(
                widthFactor: percent / 100,
                child: Container(
                  height: 24,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(24),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Text(
          "$count",
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 50,
          child: Text(
            "$percent%",
            textAlign: TextAlign.end,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 16,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBottomMenu() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20, right: 10),
      child: Align(
        alignment: Alignment.bottomRight,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeInOut,
          width: 60,
          height: 60,
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(50)),
          child: CustomContainerWidget(
            width: 60,
            height: 60,
            borderRadius: 60,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                IconButton(
                  onPressed: () {
                    Navigator.of(context).popUntil((route) => route.isFirst);
                  },
                  icon: const Icon(
                    Icons.home_rounded,
                    color: Colors.white,
                    size: 28,
                  ),
                  tooltip: 'Trang chủ',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
