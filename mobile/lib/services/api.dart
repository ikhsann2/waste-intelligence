import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/app_config.dart';

class ApiException implements Exception {
  ApiException(this.message, [this.status, this.offline = false]);
  final String message;
  final int? status;

  /// Server tidak terjangkau, jadi bukan penolakan.
  final bool offline;
  @override
  String toString() => message;
}

/// Data yang tetap bisa dibaca tanpa internet. Data pengelola tidak pernah disimpan di perangkat.
const _offlinePaths = ['/pickups', '/notifications', '/waste/categories', '/banks', '/employees/me/summary'];
const _open = ['/auth/login', '/auth/refresh', '/auth/register', '/auth/forgot-password', '/auth/reset-password', '/auth/invitation', '/regions', '/config', '/waste/categories'];

/// Klien API dengan pembaruan token otomatis. Token akses hanya ada di memori; token sesi disimpan terenkripsi (kunci di Android Keystore).
class Api {
  Api({FlutterSecureStorage? storage, Dio? dio}) : _storage = storage ?? const FlutterSecureStorage(), _dio = dio ?? Dio(BaseOptions(connectTimeout: const Duration(seconds: 25), sendTimeout: const Duration(seconds: 60), receiveTimeout: const Duration(seconds: 100)));
  final FlutterSecureStorage _storage;
  final Dio _dio;
  String server = '';
  String? _access, _refresh;
  Future<bool>? _refreshing;
  VoidCallback? onSignedOut;
  final offline = ValueNotifier(false);

  /// Identitas terakhir, supaya aplikasi terbuka tanpa internet.
  Map<String, dynamic>? cachedMe;
  Map<String, dynamic> _cache = {};
  String? get accessToken => _access;
  bool get _keeps => !kIsWeb && (cachedMe?['role'] == 'CITIZEN' || cachedMe?['role'] == 'WORKER');

  /// Alamat lengkap untuk foto bertanda tangan.
  String? media(dynamic path) => path == null ? null : '$server$path';

  Future<Map<String, dynamic>?> readJson(String key) async {
    try {
      final v = await _storage.read(key: key);
      return v == null ? null : Map<String, dynamic>.from(jsonDecode(v) as Map);
    } catch (_) {
      return null;
    }
  }

  Future<void> keepJson(String key, Object? value) async {
    try {
      value == null ? await _storage.delete(key: key) : await _storage.write(key: key, value: jsonEncode(value));
    } catch (e) {
      debugPrint('Tidak tersimpan: $e');
    }
  }

  Future<void> load() async {
    server = (await SharedPreferences.getInstance()).getString('server') ?? AppConfig.defaultServer;
    try {
      _refresh = await _storage.read(key: 'refresh');
    } catch (_) {
      _refresh = null;
    }
    if (_refresh == null || kIsWeb) return;
    cachedMe = await readJson('me');
    _cache = await readJson('cache') ?? {};
  }

  Future<void> setServer(String value) async {
    server = value;
    await (await SharedPreferences.getInstance()).setString('server', value);
  }

  bool get hasSession => _refresh != null && server.isNotEmpty;
  Future<void> _save(Map<String, dynamic> t) async {
    _access = t['accessToken'] as String;
    _refresh = t['refreshToken'] as String;
    await _storage.write(key: 'refresh', value: _refresh);
  }

  Future<void> clear() async {
    _access = _refresh = cachedMe = null;
    _cache = {};
    for (final k in ['refresh', 'me', 'cache', 'outbox']) {
      await keepJson(k, null);
    }
  }

  Future<Map<String, dynamic>> loadMe() async {
    final me = Map<String, dynamic>.from(await _send('GET', '/users/me') as Map);
    if (!kIsWeb) {
      cachedMe = me;
      await keepJson('me', me);
    }
    return me;
  }

  /// Masuk, mendaftar, atau menerima undangan: ketiganya langsung membuka sesi.
  Future<Map<String, dynamic>> openSession(String path, Map<String, dynamic> body) async {
    final r = Map<String, dynamic>.from((await _raw('POST', path, data: body)).data as Map);
    await _save(r);
    return r;
  }

  Future<void> logout() async {
    try {
      await _send('POST', '/auth/logout', data: () => const <String, dynamic>{});
    } on ApiException {
      // Tetap keluar di perangkat walau server tidak terjangkau.
    }
    await clear();
  }

  /// Beberapa permintaan bersamaan berbagi satu proses, karena tiap token hanya berlaku sekali.
  Future<bool> refresh() => _refreshing ??= _doRefresh().whenComplete(() => _refreshing = null);
  Future<bool> _doRefresh([bool again = true]) async {
    if (_refresh == null) return false;
    try {
      await _save(Map<String, dynamic>.from((await _raw('POST', '/auth/refresh', data: {'refreshToken': _refresh})).data as Map));
      return true;
    } on ApiException catch (e) {
      if (e.status == 409 && again) return _doRefresh(false);
      if (e.status != 401) rethrow;
      await clear();
      onSignedOut?.call();
      return false;
    }
  }

  Future<Response<dynamic>> _raw(String method, String path, {Object? data, ResponseType type = ResponseType.json}) async {
    if (server.isEmpty) throw ApiException('Alamat server belum diisi');
    try {
      final r = await _dio.request<dynamic>('$server/api$path', data: data, options: Options(method: method, responseType: type, headers: {'X-Device': kIsWeb ? 'Browser' : 'Android', if (_access != null && !_open.any(path.startsWith)) 'Authorization': 'Bearer $_access'}));
      offline.value = false;
      return r;
    } on DioException catch (e) {
      final status = e.response?.statusCode, body = e.response?.data, message = body is Map ? body['message'] : null;
      if (status == null || (status >= 502 && status <= 504 && message is! String)) {
        offline.value = true;
        throw ApiException('Tidak tersambung ke server. Periksa internet Anda', status, true);
      }
      offline.value = false;
      if (status == 429) throw ApiException('Terlalu banyak permintaan. Tunggu sebentar', status);
      throw ApiException(message is List ? message.join('\n') : message is String ? message : 'Terjadi kesalahan ($status)', status);
    }
  }

  /// [data] berupa fungsi, karena formulir berisi berkas tidak bisa dikirim dua kali.
  Future<dynamic> _send(String method, String path, {Object? Function()? data, ResponseType type = ResponseType.json}) async {
    if (_access == null && _refresh != null && !_open.any(path.startsWith)) await refresh();
    try {
      return (await _raw(method, path, data: data?.call(), type: type)).data;
    } on ApiException catch (e) {
      if (e.status != 401 || _open.any(path.startsWith) || !await refresh()) rethrow;
      return (await _raw(method, path, data: data?.call(), type: type)).data;
    }
  }

  Future<dynamic> get(String path) async {
    final keep = _keeps && _offlinePaths.any(path.startsWith);
    try {
      final data = await _send('GET', path);
      if (keep) {
        _cache.remove(path);
        _cache[path] = {'t': DateTime.now().toIso8601String(), 'd': data};
        while (_cache.length > 20) {
          _cache.remove(_cache.keys.first);
        }
        await keepJson('cache', _cache);
      }
      return data;
    } on ApiException catch (e) {
      final old = keep && e.offline ? _cache[path] as Map? : null;
      if (old == null) rethrow;
      return old['d'];
    }
  }

  /// Kapan data yang tampil saat offline diambil.
  DateTime? get cachedAt => _cache.values.map((v) => DateTime.tryParse((v as Map)['t'] as String? ?? '')).whereType<DateTime>().fold<DateTime?>(null, (a, b) => a == null || b.isAfter(a) ? b : a);

  Future<dynamic> post(String path, [Object body = const <String, dynamic>{}]) => _send('POST', path, data: () => body);
  Future<dynamic> put(String path, Object body) => _send('PUT', path, data: () => body);
  Future<dynamic> patch(String path, [Object body = const <String, dynamic>{}]) => _send('PATCH', path, data: () => body);
  Future<dynamic> delete(String path) => _send('DELETE', path);
  Future<Uint8List> download(String path) async => Uint8List.fromList(List<int>.from(await _send('GET', path, type: ResponseType.bytes) as List));
  Future<dynamic> upload(String path, Uint8List bytes) => _send('POST', path, data: () => FormData.fromMap({'file': MultipartFile.fromBytes(bytes, filename: 'foto.jpg')}));
}
