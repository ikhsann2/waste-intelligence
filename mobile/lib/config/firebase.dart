import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../services/api.dart';

/// Push notification. Nilai berikut bukan rahasia dan diisi saat build lewat --dart-define.
/// Tanpa nilai ini, Firebase tidak dijalankan dan notifikasi tampil selama aplikasi terbuka.
class PushSetup {
  static const _app = String.fromEnvironment('FIREBASE_APP_ID'), _key = String.fromEnvironment('FIREBASE_API_KEY'), _sender = String.fromEnvironment('FIREBASE_SENDER_ID'), _project = String.fromEnvironment('FIREBASE_PROJECT_ID');
  static bool get configured => !kIsWeb && _app.isNotEmpty && _key.isNotEmpty && _sender.isNotEmpty && _project.isNotEmpty;
  static String? _token;

  static Future<void> register(Api api) async {
    if (!configured) return;
    try {
      if (Firebase.apps.isEmpty) await Firebase.initializeApp(options: const FirebaseOptions(apiKey: _key, appId: _app, messagingSenderId: _sender, projectId: _project));
      final m = FirebaseMessaging.instance;
      if ((await m.requestPermission()).authorizationStatus == AuthorizationStatus.denied) return;
      final t = await m.getToken();
      if (t == null || t == _token) return;
      await api.post('/notifications/devices', {'token': t, 'platform': 'android'});
      _token = t;
    } catch (e) {
      debugPrint('Push belum aktif: $e');
    }
  }
}
