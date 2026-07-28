/// Định danh ứng dụng và endpoint do Product Owner chốt ở Gate 2.
class AppConfig {
  const AppConfig._();

  static const String appCode = 'luckyround';
  static const String baseUrl = 'https://api.huongnguyenads.com';
  static const String configPath = '/api/v1/config';
  static const String eventsPath = '/api/v1/events/batch';

  /// Chỉ dùng để đối chiếu; giá trị gửi lên API luôn lấy runtime từ PackageInfo.
  static const String androidApplicationIdentifier = 'com.alotoday.luckyround';

  /// Publisher AdMob hợp lệ duy nhất cho Android (16 chữ số, không có tiền tố).
  /// Publisher iOS không được dùng làm fallback.
  static const String expectedAdMobPublisherId = '8286460050735630';

  static const Duration connectTimeout = Duration(seconds: 10);
  static const Duration sendTimeout = Duration(seconds: 10);
  static const Duration receiveTimeout = Duration(seconds: 15);
}
