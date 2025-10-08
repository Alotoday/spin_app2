import 'dart:math';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_fortune_wheel/flutter_fortune_wheel.dart';
import 'package:rxdart/rxdart.dart';
import 'package:lucky_round/features/user_point/repositories/user_point_repository.dart';
import 'package:lucky_round/services/shared_preferences/user_storage.dart';
import 'package:lucky_round/widgets/header_widget.dart';
import 'package:lucky_round/widgets/liquid_glass/liquid_glass_setting.dart';

class YesNoSpinWheelScreen extends StatefulWidget {
  const YesNoSpinWheelScreen({super.key});

  @override
  State<YesNoSpinWheelScreen> createState() => _YesNoSpinWheelScreenState();
}

class _YesNoSpinWheelScreenState extends State<YesNoSpinWheelScreen>
    with SingleTickerProviderStateMixin {
  final BehaviorSubject<int?> _selected = BehaviorSubject<int?>();
  final ValueNotifier<bool> _isSpinning = ValueNotifier(false);
  final ValueNotifier<int> _yesCount = ValueNotifier<int>(0);
  final ValueNotifier<int> _noCount = ValueNotifier<int>(0);
  final ValueNotifier<String> _result = ValueNotifier<String>("");

  late AnimationController _resultController;
  late Animation<double> _scaleAnimation;

  int _currentIndex = 0;
  String _themeCode = UserStorage.instance.getUserTheme();

  List<String> get _choices =>
      List.generate(10, (index) => index.isEven ? "yes".tr() : "no".tr());

  @override
  void initState() {
    super.initState();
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
    _isSpinning.dispose();
    _yesCount.dispose();
    _noCount.dispose();
    _result.dispose();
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
        child: OCLiquidGlassGroup(
          settings: const OCLiquidGlassSettings(
            refractStrength: 0.1,
            lightbandStrength: 1,
            blurRadiusPx: 12.0,
            specStrength: 0.05,
            lightbandColor: Colors.white,
          ),
          child: SafeArea(
            child: Column(
              children: [
                const HeaderWidget(style: HeaderStyle.style2),
                _buildAnimatedResult(),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 20,
                    ),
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
                              selected:
                                  _selected.stream
                                      .where((event) => event != null)
                                      .cast<int>(),
                              items:
                                  _choices.map((e) {
                                    return FortuneItem(
                                      child: Text(
                                        e,
                                        style: const TextStyle(
                                          fontSize: 18,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      style: FortuneItemStyle(
                                        color:
                                            e == "yes".tr()
                                                ? const Color(0XFF0DFF00)
                                                : const Color(0XFFFF3131),
                                        borderColor: Colors.white,
                                        textStyle: const TextStyle(
                                          fontFamily: 'SF_Pro_Rounded',
                                          fontSize: 20,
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
                                _isSpinning.value = false;
                                final resultText = _choices[_currentIndex];
                                _result.value = resultText;

                                if (resultText == "yes".tr()) {
                                  _yesCount.value++;
                                } else {
                                  _noCount.value++;
                                }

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
                  ),
                ),
                // const SizedBox(height: 10),
                ValueListenableBuilder<bool>(
                  valueListenable: _isSpinning,
                  builder: (context, spinning, _) {
                    return _buildSpinButton(spinning);
                  },
                ),
                _buildStats(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAnimatedResult() {
    return ValueListenableBuilder<String>(
      valueListenable: _result,
      builder: (context, value, _) {
        if (value.isEmpty) return const SizedBox(height: 50);

        return ScaleTransition(
          scale: _scaleAnimation,
          child: Container(
            height: 50,
            decoration: BoxDecoration(
              color:
                  value == "yes".tr()
                      ? const Color(0XFF0DFF00).withOpacity(0.5)
                      : const Color(0XFFFF3131).withOpacity(0.5),
              borderRadius: BorderRadius.circular(30),
            ),
            child: OCLiquidGlass(
              height: 50,
              borderRadius: 30,
              width: MediaQuery.of(context).size.width - 40,
              child: Center(
                child: Text(
                  value,
                  maxLines: 1,
                  style: const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                    overflow: TextOverflow.ellipsis,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildSpinButton(bool spinning) {
    return ValueListenableBuilder<int>(
      valueListenable: UserPointRepository.instance.pointNotifier,
      builder: (context, point, _) {
        final isOutOfPoint = point <= 0;
        return GestureDetector(
          onTap: (spinning || isOutOfPoint) ? null : _triggerSpin,
          child: Opacity(
            opacity: (spinning || isOutOfPoint) ? 0.4 : 1,
            child: Container(
              width: 200,
              height: 70,
              decoration: const BoxDecoration(
                image: DecorationImage(
                  image: AssetImage('assets/images/bg-spin.png'),
                  fit: BoxFit.contain,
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
  }

  Widget _buildStats() {
    return ValueListenableBuilder<int>(
      valueListenable: _yesCount,
      builder: (context, yes, _) {
        return ValueListenableBuilder<int>(
          valueListenable: _noCount,
          builder: (context, no, __) {
            final total = yes + no;
            final yesPercent = total == 0 ? 0 : (yes / total * 100).round();
            final noPercent = total == 0 ? 0 : (no / total * 100).round();

            return Container(
              padding: const EdgeInsets.all(12),
              child: OCLiquidGlass(
                borderRadius: 24,
                child: Container(
                  height: 100,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 10,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _buildStatBar(
                        "yes".tr(),
                        const Color(0XFF0DFF00),
                        yes,
                        yesPercent,
                      ),
                      const SizedBox(height: 10),
                      _buildStatBar(
                        "no".tr(),
                        const Color(0XFFFF3131),
                        no,
                        noPercent,
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildStatBar(String label, Color color, int count, int percent) {
    return Row(
      children: [
        SizedBox(
          width: 100,
          child: Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 16,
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
          width: 60,
          child: Text(
            "$percent%",
            textAlign: TextAlign.end,
            maxLines: 1,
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

  Future<void> _triggerSpin() async {
    final currentPoint = UserPointRepository.instance.pointNotifier.value;
    final isOutOfPoint = currentPoint <= 0;
    if (_isSpinning.value || isOutOfPoint) return;

    _isSpinning.value = true;
    _result.value = "";

    _currentIndex = Random().nextInt(_choices.length);
    _selected.add(_currentIndex);

    await UserPointRepository.instance.subtractPoint(1);
  }
}
