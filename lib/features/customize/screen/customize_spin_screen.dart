// Refactored version of CustomizeScreen using ValueNotifier instead of setState

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucky_round/dtos/spin_wheel_item_dto.dart';
import 'package:lucky_round/services/shared_preferences/system_config_storage.dart';
import 'package:lucky_round/services/shared_preferences/user_storage.dart';
import 'package:lucky_round/utils/color_util.dart';
import 'package:lucky_round/widgets/custom_container_widget.dart';
import 'package:lucky_round/widgets/header_widget.dart';
import 'package:lucky_round/widgets/liquid_glass/liquid_glass_setting.dart';

class CustomizeScreen extends StatefulWidget {
  final List<SpinWheelItemDTO> statistics;
  final Function(List<SpinWheelItemDTO>) onUpdate;

  const CustomizeScreen({
    super.key,
    required this.statistics,
    required this.onUpdate,
  });

  @override
  State<CustomizeScreen> createState() => _CustomizeScreenState();
}

class _CustomizeScreenState extends State<CustomizeScreen>
    with SingleTickerProviderStateMixin {
  late ValueNotifier<List<SpinWheelItemDTO>> _itemsNotifier;
  late List<Color> _defaultColors;
  late List<TextEditingController> _controllers;
  late ValueNotifier<int?> _expandedColorPickerIndex;

  late final AnimationController _controller;
  late final Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controllers =
        widget.statistics
            .map((e) => TextEditingController(text: e.name))
            .toList();
    _itemsNotifier = ValueNotifier(List.from(widget.statistics));
    _expandedColorPickerIndex = ValueNotifier(null);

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
    ];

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
    for (final controller in _controllers) {
      controller.dispose();
    }
    _controller.dispose();
    _itemsNotifier.dispose();
    _expandedColorPickerIndex.dispose();
    super.dispose();
  }

  void _updateItem(int index, SpinWheelItemDTO updatedItem) {
    final items = [..._itemsNotifier.value];
    items[index] = updatedItem;
    _itemsNotifier.value = items;
    widget.onUpdate(items);
  }

  void _removeItem(int index) {
    if (_itemsNotifier.value.length <= 2) return;
    final items = [..._itemsNotifier.value]..removeAt(index);
    _controllers.removeAt(index);

    final expandedIndex = _expandedColorPickerIndex.value;
    if (expandedIndex == index) {
      _expandedColorPickerIndex.value = null;
    } else if (expandedIndex != null && expandedIndex > index) {
      _expandedColorPickerIndex.value = expandedIndex - 1;
    }

    _itemsNotifier.value = items;
    widget.onUpdate(items);
  }

  void _toggleColorPicker(int index) {
    _expandedColorPickerIndex.value =
        _expandedColorPickerIndex.value == index ? null : index;
  }

  void _addNewItem() {
    if (_itemsNotifier.value.length >= 10) return;
    final items = [..._itemsNotifier.value];
    final newItem = SpinWheelItemDTO(
      name: '',
      color: _defaultColors.first,
      count: 0,
      percent: 0,
    );
    items.add(newItem);
    _controllers.add(TextEditingController(text: ''));
    _itemsNotifier.value = items;
    widget.onUpdate(items);
  }

  void _removeEmptyItemsBeforeExit() {
    final filtered = <SpinWheelItemDTO>[];
    for (var i = 0; i < _controllers.length; i++) {
      if (_controllers[i].text.trim().isNotEmpty) {
        filtered.add(_itemsNotifier.value[i]);
      }
    }
    _controllers =
        filtered.map((e) => TextEditingController(text: e.name)).toList();
    _itemsNotifier.value = filtered;
    widget.onUpdate(filtered);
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

    return WillPopScope(
      onWillPop: () async {
        _removeEmptyItemsBeforeExit();
        return true;
      },
      child: Scaffold(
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
                HeaderWidget(
                  style: HeaderStyle.style3,
                  onPop: () {
                    _removeEmptyItemsBeforeExit();
                    Navigator.pop(context);
                  },
                ),
                const SizedBox(height: 20),
                Expanded(
                  child: ScaleTransition(
                    scale: _scaleAnimation,
                    child: CustomContainerWidget(
                      height: null,
                      width: MediaQuery.of(context).size.width - 40,
                      borderRadius: 20,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 16,
                        ),
                        child: Column(
                          children: [
                            Expanded(
                              child: ValueListenableBuilder<
                                List<SpinWheelItemDTO>
                              >(
                                valueListenable: _itemsNotifier,
                                builder: (context, items, _) {
                                  return ListView.builder(
                                    itemCount: items.length,
                                    itemBuilder: (context, index) {
                                      final item = items[index];
                                      final controller = _controllers[index];

                                      return Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 8,
                                        ),
                                        child: Column(
                                          children: [
                                            Row(
                                              children: [
                                                Expanded(
                                                  flex: 1,
                                                  child: GestureDetector(
                                                    onTap:
                                                        () =>
                                                            _toggleColorPicker(
                                                              index,
                                                            ),
                                                    child: Container(
                                                      decoration: BoxDecoration(
                                                        color: Colors.white
                                                            .withOpacity(0.8),
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              30,
                                                            ),
                                                      ),
                                                      padding:
                                                          const EdgeInsets.symmetric(
                                                            vertical: 8,
                                                            horizontal: 12,
                                                          ),
                                                      child: Row(
                                                        children: [
                                                          Container(
                                                            width: 28,
                                                            height: 28,
                                                            decoration: BoxDecoration(
                                                              color: item.color,
                                                              shape:
                                                                  BoxShape
                                                                      .circle,
                                                              border: Border.all(
                                                                color:
                                                                    Colors
                                                                        .white,
                                                                width: 1,
                                                              ),
                                                            ),
                                                          ),
                                                          const SizedBox(
                                                            width: 4,
                                                          ),
                                                          ValueListenableBuilder<
                                                            int?
                                                          >(
                                                            valueListenable:
                                                                _expandedColorPickerIndex,
                                                            builder:
                                                                (
                                                                  context,
                                                                  expandedIndex,
                                                                  _,
                                                                ) => Icon(
                                                                  expandedIndex ==
                                                                          index
                                                                      ? Icons
                                                                          .keyboard_arrow_up_rounded
                                                                      : Icons
                                                                          .keyboard_arrow_down_rounded,
                                                                  color:
                                                                      Colors
                                                                          .black,
                                                                ),
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                Expanded(
                                                  flex: 3,
                                                  child: Container(
                                                    decoration: BoxDecoration(
                                                      color: Colors.white
                                                          .withOpacity(0.8),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            30,
                                                          ),
                                                    ),
                                                    child: Row(
                                                      children: [
                                                        const SizedBox(
                                                          width: 10,
                                                        ),
                                                        Expanded(
                                                          child: TextField(
                                                            controller:
                                                                controller,
                                                            onChanged:
                                                                (
                                                                  value,
                                                                ) => _updateItem(
                                                                  index,
                                                                  item.copyWith(
                                                                    name: value,
                                                                  ),
                                                                ),
                                                            decoration: InputDecoration(
                                                              hintText:
                                                                  'Enter_description'
                                                                      .tr(),
                                                              border:
                                                                  InputBorder
                                                                      .none,
                                                              contentPadding:
                                                                  EdgeInsets.symmetric(
                                                                    horizontal:
                                                                        8,
                                                                  ),
                                                            ),
                                                          ),
                                                        ),
                                                        GestureDetector(
                                                          onTap:
                                                              items.length <= 2
                                                                  ? null
                                                                  : () =>
                                                                      _removeItem(
                                                                        index,
                                                                      ),
                                                          child: Container(
                                                            margin:
                                                                const EdgeInsets.only(
                                                                  right: 8,
                                                                ),
                                                            width: 28,
                                                            height: 28,
                                                            decoration: BoxDecoration(
                                                              color:
                                                                  items.length <=
                                                                          2
                                                                      ? Colors
                                                                          .grey
                                                                      : Colors
                                                                          .red,
                                                              shape:
                                                                  BoxShape
                                                                      .circle,
                                                            ),
                                                            child: const Center(
                                                              child: Icon(
                                                                Icons.close,
                                                                color:
                                                                    Colors
                                                                        .white,
                                                                size: 16,
                                                              ),
                                                            ),
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                            ValueListenableBuilder<int?>(
                                              valueListenable:
                                                  _expandedColorPickerIndex,
                                              builder: (
                                                context,
                                                expandedIndex,
                                                _,
                                              ) {
                                                if (expandedIndex != index)
                                                  return const SizedBox.shrink();
                                                return Container(
                                                  margin: const EdgeInsets.only(
                                                    top: 10,
                                                  ),
                                                  padding: const EdgeInsets.all(
                                                    10,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: Colors.white
                                                        .withOpacity(0.8),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          16,
                                                        ),
                                                  ),
                                                  child: Wrap(
                                                    spacing: 10,
                                                    runSpacing: 10,
                                                    children:
                                                        _defaultColors.map((
                                                          color,
                                                        ) {
                                                          return GestureDetector(
                                                            onTap: () {
                                                              _updateItem(
                                                                index,
                                                                item.copyWith(
                                                                  color: color,
                                                                ),
                                                              );
                                                              _toggleColorPicker(
                                                                index,
                                                              );
                                                            },
                                                            child: Container(
                                                              width: 30,
                                                              height: 30,
                                                              decoration: BoxDecoration(
                                                                color: color,
                                                                shape:
                                                                    BoxShape
                                                                        .circle,
                                                                border: Border.all(
                                                                  color:
                                                                      Colors
                                                                          .white,
                                                                ),
                                                              ),
                                                            ),
                                                          );
                                                        }).toList(),
                                                  ),
                                                );
                                              },
                                            ),
                                          ],
                                        ),
                                      );
                                    },
                                  );
                                },
                              ),
                            ),
                            const SizedBox(height: 10),
                            ValueListenableBuilder<List<SpinWheelItemDTO>>(
                              valueListenable: _itemsNotifier,
                              builder: (context, items, _) {
                                final isMaxReached = items.length >= 10;

                                return ElevatedButton(
                                  onPressed: isMaxReached ? null : _addNewItem,
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor:
                                        isMaxReached
                                            ? Colors.white
                                            : ColorUtil.fromHex(
                                              SystemConfigStorage.instance
                                                  .getSystemConfigFromStorage()
                                                  .primaryColor,
                                            ).withOpacity(0.9),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(40),
                                    ),
                                  ),
                                  child: Container(
                                    width: MediaQuery.of(context).size.width,
                                    height: 50,
                                    alignment: Alignment.center,
                                    child: Text(
                                      'Add_new'.tr(),
                                      style: const TextStyle(
                                        fontSize: 20,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.white,
                                      ),
                                      textAlign: TextAlign.center,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Padding(
                  padding: const EdgeInsets.only(bottom: 20, right: 10),
                  child: Align(
                    alignment: Alignment.bottomRight,
                    child: CustomContainerWidget(
                      width: 60,
                      height: 60,
                      borderRadius: 60,
                      child: IconButton(
                        onPressed: () {
                          _removeEmptyItemsBeforeExit();
                          Navigator.of(
                            context,
                          ).popUntil((route) => route.isFirst);
                        },
                        icon: const Icon(
                          Icons.home_rounded,
                          color: Colors.white,
                          size: 28,
                        ),
                        tooltip: 'Home'.tr(),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
