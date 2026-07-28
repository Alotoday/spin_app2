import 'dart:ui';

import 'package:lucky_round/config/app_defaults.dart';
import 'package:lucky_round/dtos/user_profile_dto.dart';
import 'package:lucky_round/services/shared_preferences/user_storage.dart';

/// Khởi tạo dữ liệu người dùng cho CÀI ĐẶT MỚI, lấy từ [AppDefaults].
/// Không còn nguồn cấu hình từ xa nào cho các giá trị này.
class SystemConfigRepository {
  const SystemConfigRepository._privateConsrtructor();

  static const SystemConfigRepository _instance =
      SystemConfigRepository._privateConsrtructor();
  static SystemConfigRepository get instance => _instance;

  /// Chạy đúng một lần cho mỗi lượt cài đặt (cờ `USER_LOAD_INIT_DATA`).
  /// Lần mở app sau đó không bao giờ ghi đè điểm/ngôn ngữ/theme của người dùng.
  Future<void> seedInitialUserData() async {
    if (UserStorage.instance.isUserLoadInitData()) return;

    final dto = UserProfileDTO(
      userLoadInitData: true,
      userPoint: AppDefaults.initialUserPoint,
      userLanguage: AppDefaults.resolveLanguage(
        savedLanguage: UserStorage.instance.getUserLanguage(),
        deviceLanguageCode: PlatformDispatcher.instance.locale.languageCode,
      ),
      theme: AppDefaults.resolveTheme(UserStorage.instance.getUserTheme()),
    );
    await UserStorage.instance.updateUserStorage(dto);
  }
}
