import 'package:lucky_round/main.dart';
import 'package:uuid/uuid.dart';

/// UUID v4 ổn định theo lượt cài đặt, dùng cho `installation_id` của API.
class InstallationIdService {
  const InstallationIdService._privateConstructor();

  static const InstallationIdService _instance =
      InstallationIdService._privateConstructor();
  static InstallationIdService get instance => _instance;

  static const String installationIdKey = 'REMOTE_CONFIG_INSTALLATION_ID';

  static const Uuid _uuid = Uuid();

  Future<String> getOrCreate() async {
    final existing = sharedPrefs.getString(installationIdKey);
    if (existing != null && existing.isNotEmpty) return existing;

    final created = _uuid.v4();
    await sharedPrefs.setString(installationIdKey, created);
    return created;
  }
}
