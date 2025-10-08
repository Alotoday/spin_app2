import 'dart:math';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_fortune_wheel/flutter_fortune_wheel.dart';
import 'package:lucky_round/widgets/custom_container_widget.dart';
import 'package:rxdart/rxdart.dart';
import 'package:lucky_round/dtos/spin_wheel_item_dto.dart';
import 'package:lucky_round/features/customize/screen/customize_spin_screen.dart';
import 'package:lucky_round/features/stats/screen/stats_screen.dart';
import 'package:lucky_round/features/user_point/repositories/user_point_repository.dart';
import 'package:lucky_round/services/shared_preferences/user_storage.dart';
import 'package:lucky_round/widgets/header_widget.dart';
import 'package:lucky_round/widgets/liquid_glass/liquid_glass_setting.dart';

class ActivitySpinWheelScreen extends StatefulWidget {
  const ActivitySpinWheelScreen({super.key});

  @override
  State<ActivitySpinWheelScreen> createState() =>
      _ActivitySpinWheelScreenState();
}

class _ActivitySpinWheelScreenState extends State<ActivitySpinWheelScreen>
    with SingleTickerProviderStateMixin {
  final BehaviorSubject<int?> _selected = BehaviorSubject<int?>();

  late AnimationController _resultController;
  late Animation<double> _scaleAnimation;

  int _currentIndex = 0;
  final ValueNotifier<String> _resultNotifier = ValueNotifier("");
  final ValueNotifier<bool> _isSpinningNotifier = ValueNotifier(false);
  String _themeCode = UserStorage.instance.getUserTheme();

  final List<String> _activityChoices = [
    "Volleyball".tr(),
    "Darts".tr(),
    "Kite_Flying".tr(),
    "Yo_Yo".tr(),
    "Board_Game".tr(),
    "Table_Tennis".tr(),
    "Tug_of_War".tr(),
    "Relay_Race".tr(),
    "Pinata".tr(),
    "Bowling".tr(),
  ];

  late final List<Color> _defaultColors;
  final List<SpinWheelItemDTO> _statistics = [];
  int _totalSpins = 0;

  @override
  void initState() {
    super.initState();

    _defaultColors = [
      const Color(0xFF00FF00),
      const Color(0xFFFF0000),
      const Color(0xFFFFCC00),
      const Color(0xFF0066FF),
      const Color(0xFF9900FF),
      const Color(0xFFFF33CC),
      const Color(0xFFFF6600),
      const Color(0xFFFFFF33),
      const Color(0xFF00CCFF),
      const Color(0xFF444444),
      const Color(0xFF006600),
    ];

    for (int i = 0; i < _activityChoices.length; i++) {
      _statistics.add(
        SpinWheelItemDTO(
          name: _activityChoices[i],
          color: _defaultColors[i % _defaultColors.length],
          count: 0,
          percent: 0,
        ),
      );
    }

    _resultController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _scaleAnimation = CurvedAnimation(
      parent: _resultController,
      curve: Curves.elasticOut,
    );
  }

  @override
  void dispose() {
    _selected.close();
    _resultController.dispose();
    _isSpinningNotifier.dispose();
    _resultNotifier.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final brightness = MediaQuery.of(context).platformBrightness;

    SystemChrome.setSystemUIOverlayStyle(
      brightness == Brightness.dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
    );

    final backgroundImage =
        _themeCode == 'light'
            ? 'assets/images/bg-light.png'
            : _themeCode == 'dark'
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
              const HeaderWidget(style: HeaderStyle.style2),
              _buildAnimatedResult(),
              Expanded(child: _buildWheel()),
              _buildSpinButton(),
              const Padding(padding: EdgeInsetsGeometry.only(top: 20)),
              _buildBottomMenu(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWheel() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
      child: GestureDetector(
        onPanEnd: (_) => _triggerSpin(),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: MediaQuery.of(context).size.width,
              height: MediaQuery.of(context).size.width,
              margin: const EdgeInsets.symmetric(horizontal: 32),
              child: FortuneWheel(
                animateFirst: false,
                selected: _selected.stream.where((e) => e != null).cast<int>(),
                items:
                    _statistics.map((item) {
                      return FortuneItem(
                        child: Text(
                          item.name,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        style: FortuneItemStyle(
                          color: item.color,
                          borderColor: Colors.white,
                          textStyle: const TextStyle(
                            fontFamily: 'SF_Pro_Rounded',
                            fontSize: 18,
                          ),
                        ),
                      );
                    }).toList(),
                indicators: const [
                  FortuneIndicator(
                    alignment: Alignment.topCenter,
                    child: SizedBox.shrink(),
                  ),
                ],
                onAnimationEnd: () {
                  _isSpinningNotifier.value = false;
                  final item = _statistics[_currentIndex];
                  item.count += 1;
                  _totalSpins++;

                  for (final s in _statistics) {
                    s.percent =
                        _totalSpins == 0
                            ? 0
                            : ((s.count / _totalSpins) * 100).round();
                  }

                  _resultNotifier.value = item.name;
                  _resultController.forward(from: 0);
                },
              ),
            ),
            OverflowBox(
              maxWidth: double.infinity,
              maxHeight: double.infinity,
              child: Image.asset(
                'assets/images/spin-border.png',
                width: MediaQuery.of(context).size.width - 20,
                height: MediaQuery.of(context).size.width - 20,
                fit: BoxFit.cover,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSpinButton() {
    return ValueListenableBuilder<int>(
      valueListenable: UserPointRepository.instance.pointNotifier,
      builder: (context, point, _) {
        return ValueListenableBuilder<bool>(
          valueListenable: _isSpinningNotifier,
          builder: (context, isSpinning, __) {
            final isOutOfPoint = point <= 0;
            return GestureDetector(
              onTap: (isSpinning || isOutOfPoint) ? null : _triggerSpin,
              child: Opacity(
                opacity: (isSpinning || isOutOfPoint) ? 0.4 : 1,
                child: Container(
                  width: 200,
                  height: 70,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(35),
                    image: DecorationImage(
                      image: AssetImage('assets/images/bg-spin.png'),
                      fit: BoxFit.cover,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    'spin'.tr(),
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildAnimatedResult() {
    return ValueListenableBuilder<String>(
      valueListenable: _resultNotifier,
      builder: (context, result, _) {
        if (result.isEmpty) return const SizedBox(height: 50);

        final matchedItem = _statistics.firstWhere(
          (item) => item.name == result,
          orElse:
              () => SpinWheelItemDTO(
                name: result,
                color: Colors.white,
                count: 0,
                percent: 0,
              ),
        );

        final backgroundColor = matchedItem.color.withOpacity(0.5);

        return ScaleTransition(
          scale: _scaleAnimation,
          child: Container(
            height: 50,
            decoration: BoxDecoration(
              color: backgroundColor,
              borderRadius: BorderRadius.circular(30),
            ),
            child: CustomContainerWidget(
              height: 50,
              width: MediaQuery.of(context).size.width - 40,
              borderRadius: 30,
              child: Center(
                child: Text(
                  result,
                  style: const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                    overflow: TextOverflow.ellipsis,
                  ),
                  maxLines: 1,
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
        );
      },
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
          width: 180,
          height: 60,
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(50)),
          child: CustomContainerWidget(
            width: 180,
            height: 60,
            borderRadius: 60,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                IconButton(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder:
                            (_) => SpinStatisticsScreen(
                              statistics: _statistics,
                              totalSpins: _totalSpins,
                            ),
                      ),
                    );
                  },
                  icon: const Icon(
                    Icons.bar_chart_rounded,
                    color: Colors.white,
                    size: 28,
                  ),
                  tooltip: 'Stats'.tr(),
                ),
                Container(width: 1, height: 40, color: Colors.white24),
                IconButton(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder:
                            (_) => CustomizeScreen(
                              statistics: _statistics,
                              onUpdate: (updatedList) {
                                setState(() {
                                  _statistics.clear();
                                  _statistics.addAll(
                                    updatedList.where(
                                      (item) => item.name.trim().isNotEmpty,
                                    ),
                                  );
                                });
                              },
                            ),
                      ),
                    );
                  },
                  icon: const Icon(
                    Icons.settings_rounded,
                    color: Colors.white,
                    size: 28,
                  ),
                  tooltip: 'Customize'.tr(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _triggerSpin() async {
    final currentPoint = UserPointRepository.instance.pointNotifier.value;
    final isOutOfPoint = currentPoint <= 0;
    if (_isSpinningNotifier.value || isOutOfPoint) return;

    _isSpinningNotifier.value = true;
    _resultNotifier.value = "";

    _currentIndex = Random().nextInt(_statistics.length);
    _selected.add(_currentIndex);
    await UserPointRepository.instance.subtractPoint(1);
  }
}
