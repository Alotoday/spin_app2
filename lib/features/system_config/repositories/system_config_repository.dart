import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:lucky_round/dtos/system_config_dto.dart';
import 'package:lucky_round/dtos/user_profile_dto.dart';
import 'package:lucky_round/services/shared_preferences/system_config_storage.dart';
import 'package:lucky_round/services/shared_preferences/user_storage.dart';

class SystemConfigRepository {
  const SystemConfigRepository._privateConsrtructor();

  static final SystemConfigRepository _instance =
      SystemConfigRepository._privateConsrtructor();
  static SystemConfigRepository get instance => _instance;

  Future<void> processSystemConfig() async {
    try {
      // 1: Get data from Firestore
      final doc =
          await FirebaseFirestore.instance
              .collection('ad_config')
              .doc('1')
              .get();

      if (!doc.exists) return;

      final data = doc.data();
      if (data == null) return;

      final systemConfig = SystemConfigDTO(
        adIdAndroid: data['adIdAndroid'] ?? '',
        adIdIos: data['adIdIos'] ?? '',
        adInterval: data['adInterval'] ?? 0,
        adWaitingTime: data['adWaitingTime'] ?? 10,
        initPoint: data['initPoint'] ?? 0,
        primaryColor: '0xFF${(data['primaryColor'] ?? '1F72F3')}',
        defaultLanguage: data['defaultLanguage'] ?? 'vi',
        theme: data['theme'] ?? 'auto',
      );

      // 2.1: Update System Config
      await SystemConfigStorage.instance.updateSystemConfigStorage(
        systemConfig,
      );

      // 2.2: Nếu USER_POINT_PROCESSED = false, cập nhật user point = initPoint
      if (!UserStorage.instance.isUserLoadInitData()) {
        final dto = UserProfileDTO(
          userLoadInitData: true,
          userPoint: systemConfig.initPoint,
          userLanguage: systemConfig.defaultLanguage,
          theme: systemConfig.theme,
        );
        await UserStorage.instance.updateUserStorage(dto);
      }
    } catch (e) {
      print("processSystemConfig error: $e");
    }
  }
}
