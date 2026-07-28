import 'package:url_launcher/url_launcher.dart';

/// `store_url` do server cấp: chỉ chấp nhận link store thật, không cho phép
/// server đẩy app mở scheme tuỳ ý (`file:`, `javascript:`, intent nội bộ...).
const Set<String> _allowedSchemes = {'https', 'market'};

bool isLaunchableStoreUrl(String? storeUrl) => _parseStoreUrl(storeUrl) != null;

/// Trả về `true` khi lệnh mở store thực sự được hệ thống chấp nhận.
Future<bool> launchStoreUrl(String? storeUrl) async {
  final uri = _parseStoreUrl(storeUrl);
  if (uri == null) return false;
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}

Uri? _parseStoreUrl(String? storeUrl) {
  if (storeUrl == null || storeUrl.trim().isEmpty) return null;
  final uri = Uri.tryParse(storeUrl.trim());
  if (uri == null || !uri.hasScheme) return null;
  if (!_allowedSchemes.contains(uri.scheme.toLowerCase())) return null;
  return uri;
}
