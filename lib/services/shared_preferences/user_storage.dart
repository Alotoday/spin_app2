// ignore_for_file: non_constant_identifier_names

import 'package:lucky_round/dtos/user_profile_dto.dart';
import 'package:lucky_round/main.dart';

class UserStorage {
  const UserStorage._privateConsrtructor();

  static final UserStorage _instance = UserStorage._privateConsrtructor();
  static UserStorage get instance => _instance;

  static final String USER_LOAD_INIT_DATA = 'USER_LOAD_INIT_DATA';
  static final String USER_POINT = 'USER_POINT';
  static final String USER_LANGUAGE = 'USER_LANGUAGE';
  static final String USER_THEME = 'USER_THEME';

  Future<void> initialUserStorage() async {
    await sharedPrefs.setBool(USER_LOAD_INIT_DATA, false);
    await sharedPrefs.setInt(USER_POINT, 0);
    await sharedPrefs.setString(USER_LANGUAGE, 'vi');
    await sharedPrefs.setString(USER_THEME, 'auto');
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

  Future<void> updateUserStorage(UserProfileDTO dto) async {
    if (!isValidBoolKey(USER_LOAD_INIT_DATA)) {
      await initialUserStorage();
    }
    await sharedPrefs.setBool(USER_LOAD_INIT_DATA, dto.userLoadInitData);
    await sharedPrefs.setInt(USER_POINT, dto.userPoint);
    await sharedPrefs.setString(USER_LANGUAGE, dto.userLanguage);
    await sharedPrefs.setString(USER_THEME, dto.theme);
  }

  Future<void> updateUserPoint(int point) async {
    if (!isValidIntKey(USER_POINT)) {
      await initialUserStorage();
    }
    await sharedPrefs.setInt(USER_POINT, point);
  }

  Future<void> updateUserLanguage(String lang) async {
    if (!isValidStringKey(USER_LANGUAGE)) {
      await initialUserStorage();
    }
    await sharedPrefs.setString(USER_LANGUAGE, lang);
  }

  Future<void> updateUserTheme(String theme) async {
    if (!isValidStringKey(USER_THEME)) {
      await initialUserStorage();
    }
    await sharedPrefs.setString(USER_THEME, theme);
  }

  bool isUserLoadInitData() {
    return sharedPrefs.getBool(USER_LOAD_INIT_DATA) ?? false;
  }

  int getUserPoint() {
    return sharedPrefs.getInt(USER_POINT) ?? 0;
  }

  String getUserLanguage() {
    return sharedPrefs.getString(USER_LANGUAGE) ?? '';
  }

  String getUserTheme() {
    return sharedPrefs.getString(USER_THEME) ?? 'auto';
  }
}
