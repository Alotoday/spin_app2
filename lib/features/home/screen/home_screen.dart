import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucky_round/features/activity/screen/activity_spin_screen.dart';
import 'package:lucky_round/features/film/screen/film_spin_screen.dart';
import 'package:lucky_round/food/screen/food_spin_screen.dart';
import 'package:lucky_round/services/shared_preferences/user_storage.dart';
import 'package:lucky_round/widgets/custom_container_widget.dart';
import 'package:lucky_round/widgets/header_widget.dart';
import 'package:flutter_native_splash/flutter_native_splash.dart';
import 'dart:ui' as ui;

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String _langCode = UserStorage.instance.getUserLanguage();
  String _themeCode = UserStorage.instance.getUserTheme();
  String? _menuShown; // 'lang', 'theme', or null

  @override
  void initState() {
    super.initState();
    _initLogic();
  }

  Future<void> _initLogic() async {
    await Future.delayed(Duration(seconds: 2));

    // Xong thì remove splash
    FlutterNativeSplash.remove();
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
      body: GestureDetector(
        onTap: () => setState(() => _menuShown = null),
        child: Container(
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
                const HeaderWidget(style: HeaderStyle.style1),
                // Expanded(
                //   child: Center(
                //     child: SingleChildScrollView(
                //       padding: const EdgeInsets.symmetric(
                //         horizontal: 20,
                //         vertical: 60,
                //       ),
                //       child: Container(
                //         decoration: BoxDecoration(
                //           borderRadius: BorderRadius.circular(24),
                //           // color: Colors.white.withOpacity(0.15),
                //         ),
                //         child: CustomContainerWidget(
                //           height: null,
                //           width: MediaQuery.of(context).size.width - 40,
                //           borderRadius: 24,
                //           child: Column(
                //             mainAxisSize: MainAxisSize.min,
                //             children: [
                //               const SizedBox(height: 20),
                //               _buildGlassButton(
                //                 context: context,
                //                 text: 'film_series'.tr(),
                //                 imageAsset: 'assets/images/ic-yesno.png',
                //                 onTap:
                //                     () => Navigator.push(
                //                       context,
                //                       MaterialPageRoute(
                //                         builder:
                //                             (_) => const FilmSpinWheelScreen(),
                //                       ),
                //                     ),
                //               ),
                //               Padding(
                //                 padding: EdgeInsetsGeometry.symmetric(
                //                   horizontal: 20,
                //                   vertical: 10,
                //                 ),
                //                 child: Divider(
                //                   color: Colors.white54,
                //                   height: 1,
                //                 ),
                //               ),
                //               _buildGlassButton(
                //                 context: context,
                //                 text: 'music'.tr(),
                //                 imageAsset: 'assets/images/ic-food.png',
                //                 onTap:
                //                     () => Navigator.push(
                //                       context,
                //                       MaterialPageRoute(
                //                         builder:
                //                             (_) => const FoodSpinWheelScreen(),
                //                       ),
                //                     ),
                //               ),
                //               Padding(
                //                 padding: EdgeInsetsGeometry.symmetric(
                //                   horizontal: 20,
                //                   vertical: 10,
                //                 ),
                //                 child: Divider(
                //                   color: Colors.white54,
                //                   height: 0.5,
                //                 ),
                //               ),
                //               _buildGlassButton(
                //                 context: context,
                //                 text: 'game_party'.tr(),
                //                 imageAsset: 'assets/images/ic-activity.png',
                //                 onTap:
                //                     () => Navigator.push(
                //                       context,
                //                       MaterialPageRoute(
                //                         builder:
                //                             (_) =>
                //                                 const ActivitySpinWheelScreen(),
                //                       ),
                //                     ),
                //               ),
                //               const SizedBox(height: 20),
                //             ],
                //           ),
                //         ),
                //       ),
                //     ),
                //   ),
                // ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final w = constraints.maxWidth;
                      final h = constraints.maxHeight;
                      final base = w < h ? w : h;

                      // Kích thước lớn hơn, nhưng vẫn responsive
                      final size1 = (base * 0.48).clamp(
                        160.0,
                        220.0,
                      ); // Film & Series (trên trái)
                      final size2 = (base * 0.42).clamp(
                        150.0,
                        210.0,
                      ); // Music (giữa phải)
                      final size3 = (base * 0.46).clamp(
                        160.0,
                        220.0,
                      ); // Game Party (dưới trái)

                      return Stack(
                        clipBehavior: Clip.none,
                        children: [
                          // Trên - Trái
                          Positioned(
                            left: 20,
                            top: 8,
                            child: _buildCircleFeatureLarge(
                              context: context,
                              text: 'film_series'.tr(),
                              imageAsset: 'assets/images/ic-film.png',
                              size: size1,
                              onTap:
                                  () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder:
                                          (_) => const FilmSpinWheelScreen(),
                                    ),
                                  ),
                            ),
                          ),

                          // Giữa - Phải (lệch xuống)
                          Positioned(
                            right: 0,
                            top: size1 * 0.90,
                            child: _buildCircleFeatureLarge(
                              context: context,
                              text: 'music'.tr(),
                              // đổi sang ic-music.png nếu bạn có; mình giữ path cũ để tránh lỗi asset
                              imageAsset: 'assets/images/ic-music.png',
                              size: size2,
                              onTap:
                                  () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder:
                                          (_) => const FoodSpinWheelScreen(),
                                    ),
                                  ),
                            ),
                          ),

                          // Dưới - Trái (nhô lên một chút)
                          Positioned(
                            left: 28,
                            bottom: 0,
                            child: _buildCircleFeatureLarge(
                              context: context,
                              text: 'game_party'.tr(),
                              imageAsset: 'assets/images/ic-game.png',
                              size: size3,
                              onTap:
                                  () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder:
                                          (_) =>
                                              const ActivitySpinWheelScreen(),
                                    ),
                                  ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),

                SizedBox(height: 180, child: _buildBottomMenu()),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBottomMenu() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20, right: 20),
      child: Align(
        alignment: Alignment.bottomRight,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeInOut,
          width: (_menuShown == null) ? 180 : 140,
          height:
              (_menuShown == null)
                  ? 60
                  : (_menuShown == 'lang')
                  ? 100
                  : 140,
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(50)),
          child: CustomContainerWidget(
            width: 220,
            height: double.infinity,
            borderRadius: _menuShown == null ? 50 : 24,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              switchInCurve: Curves.easeInOut,
              switchOutCurve: Curves.easeInOut,
              transitionBuilder:
                  (child, animation) => SizeTransition(
                    sizeFactor: animation,
                    axis: Axis.vertical,
                    child: child,
                  ),
              child:
                  _menuShown == 'lang'
                      ? _buildLangMenu()
                      : _menuShown == 'theme'
                      ? _buildThemeMenu()
                      : _buildCollapsedMenu(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCollapsedMenu() {
    return Row(
      key: const ValueKey('collapsedMenu'),
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        Expanded(
          child: InkWell(
            onTap: () => setState(() => _menuShown = 'theme'),
            child: _buildIconWithArrow(
              iconPath:
                  _themeCode == 'auto'
                      ? 'assets/images/bg-auto.png'
                      : _themeCode == 'light'
                      ? 'assets/images/bg-light.png'
                      : 'assets/images/bg-dark.png',
            ),
          ),
        ),
        Container(width: 1, height: 40, color: Colors.white24),
        Expanded(
          child: InkWell(
            onTap: () => setState(() => _menuShown = 'lang'),
            child: _buildIconWithArrow(
              iconPath:
                  _langCode == 'vi'
                      ? 'assets/images/VN.png'
                      : 'assets/images/ENG.png',
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLangMenu() {
    return Column(
      key: const ValueKey('langMenu'),
      mainAxisSize: MainAxisSize.min,
      children:
          ['vi', 'en'].map((code) {
            return InkWell(
              onTap: () {
                context.setLocale(Locale(code));
                setState(() {
                  _langCode = code;
                  _menuShown = null;
                });
                UserStorage.instance.updateUserLanguage(code);
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: 6,
                  horizontal: 10,
                ),
                child: Row(
                  children: [
                    ClipOval(
                      child: Image.asset(
                        code == 'vi'
                            ? 'assets/images/VN.png'
                            : 'assets/images/ENG.png',
                        width: 24,
                        height: 24,
                        fit: BoxFit.cover,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      code == 'vi' ? 'vietnamese'.tr() : 'english'.tr(),
                      style: const TextStyle(fontSize: 16, color: Colors.white),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
    );
  }

  Widget _buildThemeMenu() {
    final themes = {
      'auto': 'assets/images/bg-auto.png',
      'light': 'assets/images/bg-light.png',
      'dark': 'assets/images/bg-dark.png',
    };

    return Column(
      key: const ValueKey('themeMenu'),
      mainAxisSize: MainAxisSize.min,
      children:
          themes.entries.map((entry) {
            return InkWell(
              onTap: () {
                setState(() {
                  _themeCode = entry.key;
                  _menuShown = null;
                });
                UserStorage.instance.updateUserTheme(entry.key);
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: 6,
                  horizontal: 10,
                ),
                child: Row(
                  children: [
                    ClipOval(
                      child: Image.asset(
                        entry.value,
                        width: 24,
                        height: 24,
                        fit: BoxFit.cover,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      entry.key == 'auto'
                          ? 'auto'.tr()
                          : entry.key == 'light'
                          ? 'light'.tr()
                          : 'dark'.tr(),
                      style: const TextStyle(fontSize: 16, color: Colors.white),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
    );
  }

  Widget _buildIconWithArrow({required String iconPath}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          ClipOval(
            child: Image.asset(
              iconPath,
              width: 24,
              height: 24,
              fit: BoxFit.cover,
            ),
          ),
          const SizedBox(width: 4),
          const Icon(
            Icons.arrow_drop_down_rounded,
            color: Colors.white,
            size: 22,
          ),
        ],
      ),
    );
  }

  Widget _buildCircleFeatureLarge({
    required BuildContext context,
    required String text,
    required String imageAsset,
    required VoidCallback onTap,
    double size = 180,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Vòng tròn “glass”
          Stack(
            alignment: Alignment.center,
            children: [
              // Aura mờ bên ngoài cho cảm giác nổi
              Container(
                width: size + 18,
                height: size + 18,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withOpacity(0.05),
                ),
              ),
              ClipOval(
                child: BackdropFilter(
                  filter: ui.ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                  child: Container(
                    width: size,
                    height: size,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withOpacity(0.18),
                      border: Border.all(color: Colors.white30, width: 2),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.10),
                          blurRadius: 10,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    alignment: Alignment.center,
                    padding: EdgeInsets.all(size * 0.18),
                    child: Image.asset(imageAsset, fit: BoxFit.contain),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            text,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
