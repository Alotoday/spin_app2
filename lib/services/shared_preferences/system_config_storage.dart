// ignore_for_file: non_constant_identifier_names

import 'package:lucky_round/dtos/system_config_dto.dart';
import 'package:lucky_round/main.dart';

class SystemConfigStorage {
  const SystemConfigStorage._privateConsrtructor();

  static final SystemConfigStorage _instance =
      SystemConfigStorage._privateConsrtructor();
  static SystemConfigStorage get instance => _instance;

  static final String AD_ID_ANDROID = 'AD_ID_ANDROID';
  static final String AD_ID_IOS = 'AD_ID_IOS';
  static final String AD_INTERVAL = 'AD_INTERVAL';
  static final String AD_WAITING_TIME = 'AD_WAITING_TIME';
  static final String INIT_POINT = 'INIT_POINT';
  static final String PRIMARY_COLOR = 'PRIMARY_COLOR';
  static final String DEFAULT_LANGUAGE = 'DEFAULT_LANGUAGE';
  static final String THEME = 'THEME';

  Future<void> initialSystemConfigStorage() async {
    await sharedPrefs.setString(AD_ID_ANDROID, '');
    await sharedPrefs.setString(AD_ID_IOS, '');
    await sharedPrefs.setInt(AD_INTERVAL, 0);
    await sharedPrefs.setInt(AD_WAITING_TIME, 10);
    await sharedPrefs.setInt(INIT_POINT, 0);
    await sharedPrefs.setString(PRIMARY_COLOR, '0xFF1F72F3');
    await sharedPrefs.setString(DEFAULT_LANGUAGE, 'vi');
    await sharedPrefs.setString(THEME, 'auto');
  }

  bool isValidStringKey(String key) {
    return (sharedPrefs.containsKey(key) && sharedPrefs.getString(key) != null);
  }

  bool isValidBoolKey(String key) {
    return sharedPrefs.containsKey(key) && sharedPrefs.getBool(key) != null;
  }

  bool isValidIntKey(String key) {
    return sharedPrefs.containsKey(key) && sharedPrefs.getInt(key) != null;
  }

  Future<void> updateSystemConfigStorage(SystemConfigDTO dto) async {
    if (!isValidStringKey(AD_ID_ANDROID) || !isValidStringKey(AD_ID_IOS)) {
      await initialSystemConfigStorage();
    }
    await sharedPrefs.setString(AD_ID_ANDROID, dto.adIdAndroid);
    await sharedPrefs.setString(AD_ID_IOS, dto.adIdIos);
    await sharedPrefs.setInt(AD_INTERVAL, dto.adInterval);
    await sharedPrefs.setInt(AD_WAITING_TIME, dto.adWaitingTime);
    await sharedPrefs.setInt(INIT_POINT, dto.initPoint);
    await sharedPrefs.setString(PRIMARY_COLOR, dto.primaryColor);
    await sharedPrefs.setString(DEFAULT_LANGUAGE, dto.defaultLanguage);
    await sharedPrefs.setString(THEME, dto.theme);
  }

  SystemConfigDTO getSystemConfigFromStorage() {
    String adIdAndroid = sharedPrefs.getString(AD_ID_ANDROID) ?? '';
    String adIdIos = sharedPrefs.getString(AD_ID_IOS) ?? '';
    int adInterval = sharedPrefs.getInt(AD_INTERVAL) ?? 0;
    int adWaitingTime = sharedPrefs.getInt(AD_WAITING_TIME) ?? 10;
    int initPoint = sharedPrefs.getInt(INIT_POINT) ?? 0;
    String primaryColor = sharedPrefs.getString(PRIMARY_COLOR) ?? '0xFF1F72F3';
    String defaultLanguage = sharedPrefs.getString(DEFAULT_LANGUAGE) ?? 'vi';
    String theme = sharedPrefs.getString(THEME) ?? 'auto';
    return SystemConfigDTO(
      adIdAndroid: adIdAndroid,
      adIdIos: adIdIos,
      adInterval: adInterval,
      adWaitingTime: adWaitingTime,
      initPoint: initPoint,
      primaryColor: primaryColor,
      defaultLanguage: defaultLanguage,
      theme: theme,
    );
  }
}
