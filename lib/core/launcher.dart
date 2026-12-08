import 'package:url_launcher/url_launcher.dart';

/// Opening external links. Server-provided URLs are restricted to safe schemes
/// so a compromised config cannot make the app open arbitrary intents.
const Set<String> _storeSchemes = {'https', 'market'};

Uri? _parse(String? url, Set<String> schemes) {
  if (url == null || url.trim().isEmpty) return null;
  final uri = Uri.tryParse(url.trim());
  if (uri == null || !uri.hasScheme) return null;
  if (!schemes.contains(uri.scheme.toLowerCase())) return null;
  return uri;
}

bool isLaunchableStoreUrl(String? url) => _parse(url, _storeSchemes) != null;

Future<bool> launchStoreUrl(String? url, {String? fallback}) async {
  final uri = _parse(url, _storeSchemes) ?? _parse(fallback, _storeSchemes);
  if (uri == null) return false;
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}

Future<bool> launchWebUrl(String? url) async {
  final uri = _parse(url, const {'https', 'http'});
  if (uri == null) return false;
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}

Future<bool> launchEmail(String address, {String subject = ''}) async {
  if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(address)) return false;
  final uri = Uri(scheme: 'mailto', path: address, queryParameters: subject.isEmpty ? null : {'subject': subject});
  try {
    return await launchUrl(uri);
  } catch (_) {
    return false;
  }
}
