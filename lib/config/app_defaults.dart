import 'dart:ui';

/// Giá trị mặc định cục bộ, thay cho 4 field trước đây đọc từ Firestore
/// (`initPoint`, `primaryColor`, `defaultLanguage`, `theme`).
/// API remote config KHÔNG cung cấp các giá trị này.
class AppDefaults {
  const AppDefaults._();

  /// Điểm khởi tạo cho CÀI ĐẶT MỚI. Không bao giờ dùng để reset điểm hiện có.
  static const int initialUserPoint = 3;

  static const Color primaryColor = Color(0xFF1F72F3);

  static const String defaultTheme = 'auto';
  static const List<String> validThemes = ['auto', 'light', 'dark'];

  static const String fallbackLanguage = 'vi';
  static const List<String> supportedLanguages = ['vi', 'en'];

  /// Ngôn ngữ khởi tạo: ưu tiên lựa chọn đã lưu của người dùng, sau đó tới
  /// ngôn ngữ thiết bị, cuối cùng mới tới [fallbackLanguage].
  static String resolveLanguage({
    String? savedLanguage,
    String? deviceLanguageCode,
  }) {
    if (isSupportedLanguage(savedLanguage)) return savedLanguage!;
    if (isSupportedLanguage(deviceLanguageCode)) return deviceLanguageCode!;
    return fallbackLanguage;
  }

  static bool isSupportedLanguage(String? code) {
    return code != null && supportedLanguages.contains(code);
  }

  static String resolveTheme(String? savedTheme) {
    if (savedTheme != null && validThemes.contains(savedTheme)) {
      return savedTheme;
    }
    return defaultTheme;
  }
}
