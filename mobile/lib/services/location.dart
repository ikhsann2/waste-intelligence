import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/providers.dart';
import 'api.dart';
import 'outbox.dart';

/// Posisi sekali baca, dengan alasan penolakan yang jelas.
Future<Position> readLocation({bool ask = true}) async {
  if (!await Geolocator.isLocationServiceEnabled()) throw ApiException('GPS mati. Nyalakan lokasi di ponsel Anda');
  var p = await Geolocator.checkPermission();
  if (p == LocationPermission.denied && ask) p = await Geolocator.requestPermission();
  if (p == LocationPermission.deniedForever) throw ApiException('Izin lokasi ditolak. Aktifkan lewat pengaturan ponsel, atau pilih titik di peta');
  if (p == LocationPermission.denied) throw ApiException('Izin lokasi belum diberikan. Anda tetap bisa memilih titik di peta');
  try {
    return await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 20)));
  } catch (_) {
    final last = kIsWeb ? null : await Geolocator.getLastKnownPosition();
    if (last != null) return last;
    throw ApiException('Lokasi tidak ditemukan. Pindah ke tempat terbuka, atau pilih titik di peta');
  }
}

/// Koordinat yang masuk akal untuk dijadikan tujuan navigasi.
bool validPoint(num? lat, num? lng) => lat != null && lng != null && lat.isFinite && lng.isFinite && lat.abs() <= 90 && lng.abs() <= 180 && !(lat == 0 && lng == 0);
Uri navigationUri(double lat, double lng) => Uri.parse('google.navigation:q=$lat,$lng&mode=d');
Uri directionsUri(double lat, double lng) => Uri.https('www.google.com', '/maps/dir/', {'api': '1', 'destination': '$lat,$lng', 'travelmode': 'driving'});

/// Membuka navigasi dengan tujuan terisi. Google Maps dulu, lalu aplikasi peta atau browser yang ada.
Future<void> openNavigation(double lat, double lng) async {
  if (!validPoint(lat, lng)) throw ApiException('Titik tujuan tidak valid');
  if (!kIsWeb) {
    try {
      if (await launchUrl(navigationUri(lat, lng), mode: LaunchMode.externalApplication)) return;
    } catch (_) {
      // Google Maps tidak terpasang.
    }
  }
  if (!await launchUrl(directionsUri(lat, lng), mode: LaunchMode.externalApplication)) throw ApiException('Tidak ada aplikasi peta di ponsel ini');
}

/// Pelacakan petugas. Hanya hidup selama satu tugas berjalan, dan berhenti sendiri bila server menolak atau tugas selesai.
class Tracking extends Notifier<String?> {
  StreamSubscription<Position>? _sub;
  DateTime _last = DateTime(2000);

  @override
  String? build() {
    ref.onDispose(() => _sub?.cancel());
    ref.listen(sessionProvider, (_, s) { if (s.valueOrNull == null) stop(); });
    return null;
  }

  Future<void> start(String pickupId) async {
    if (state == pickupId) return;
    await stop();
    final first = await readLocation();
    state = pickupId;
    unawaited(_send(first));
    final settings = !kIsWeb && defaultTargetPlatform == TargetPlatform.android
        ? AndroidSettings(accuracy: LocationAccuracy.high, distanceFilter: 25, intervalDuration: const Duration(seconds: 20), foregroundNotificationConfig: const ForegroundNotificationConfig(notificationTitle: 'Tugas sedang berjalan', notificationText: 'Lokasi dibagikan ke pengelola sampai tugas ini selesai.', enableWakeLock: true))
        : const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 25);
    _sub = Geolocator.getPositionStream(locationSettings: settings).listen(_send, onError: (_) {});
  }

  Future<void> _send(Position p) async {
    final id = state;
    if (id == null || DateTime.now().difference(_last) < const Duration(seconds: 12)) return;
    _last = DateTime.now();
    try {
      await ref.read(apiProvider).post('/maps/location', {'pickupId': id, 'lat': p.latitude, 'lng': p.longitude, 'accuracy': p.accuracy.clamp(0, 10000)});
    } on ApiException catch (e) {
      // Ditolak karena tugas tidak berjalan. Bila langkahnya masih di antrean, server memang belum tahu, jadi jangan dihentikan.
      final queued = ref.read(outboxProvider).any((s) => s.pickupId == id);
      if (e.status == 403 || (e.status == 409 && !queued)) await stop();
    }
  }

  Future<void> stop() async {
    await _sub?.cancel();
    _sub = null;
    if (state != null) state = null;
  }
}

final trackingProvider = NotifierProvider<Tracking, String?>(Tracking.new);
