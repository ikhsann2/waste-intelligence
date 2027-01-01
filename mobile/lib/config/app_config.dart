import 'package:flutter/foundation.dart';

class AppConfig {
  /// Diisi saat build: --dart-define=API_URL=https://...
  static const _built = String.fromEnvironment('API_URL');

  static String get defaultServer => _built.isNotEmpty ? _built : (kIsWeb ? Uri.base.origin : '');

  /// Hanya HTTPS, kecuali server uji di perangkat yang sama.
  static String? normalizeServer(String input) {
    var text = input.trim();
    if (text.isEmpty) return null;
    if (!text.contains('://')) text = 'https://$text';
    final uri = Uri.tryParse(text);
    if (uri == null || uri.host.isEmpty) return null;
    final local = uri.host == 'localhost' || uri.host == '127.0.0.1' || uri.host == '10.0.2.2';
    if (uri.scheme != 'https' && !(uri.scheme == 'http' && local)) return null;
    return uri.origin;
  }
}
