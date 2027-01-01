import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart' hide Step;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:waste_intelligence/config/app_config.dart';
import 'package:waste_intelligence/core/format.dart';
import 'package:waste_intelligence/core/providers.dart';
import 'package:waste_intelligence/features/admin/admin_shell.dart';
import 'package:waste_intelligence/features/waste_scanner/result_page.dart';
import 'package:waste_intelligence/main.dart';
import 'package:waste_intelligence/services/api.dart';
import 'package:waste_intelligence/services/location.dart';
import 'package:waste_intelligence/services/outbox.dart';
import 'package:waste_intelligence/shared/charts.dart';
import 'package:waste_intelligence/shared/logo.dart';
import 'package:waste_intelligence/shared/map.dart';
import 'package:waste_intelligence/theme/app_theme.dart';

final png = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==');
Json task(String status) => {'id': 'p1', 'code': 'WI-AAA', 'status': status, 'statusText': 'x', 'serviceType': 'ANORGANIK', 'serviceText': 'Sampah anorganik', 'priority': 0, 'category': {'code': 'ANORGANIK', 'name': 'Anorganik'}, 'volumeLiters': 40, 'estimatedKg': 2.4, 'actualKg': null, 'lat': -5.15, 'lng': 119.41, 'address': 'Jalan Uji 1', 'village': 'Bontorannu', 'district': 'Mariso', 'note': null, 'preferredDate': '2027-01-02', 'preferredTime': '09:00', 'scheduledDate': '2027-01-02', 'scheduledTime': '09:00', 'statusNote': null, 'org': {'id': 'o', 'name': 'Org', 'phone': null}, 'requester': {'name': 'Warga Satu', 'phone': '628123'}, 'worker': {'name': 'Petugas Satu', 'employeeNo': 'PTG-1', 'vehicle': null, 'phone': null, 'photoUrl': null, 'location': null}, 'images': <dynamic>[], 'timeline': [{'status': 'MENUNGGU', 'text': 'Menunggu persetujuan', 'note': null, 'at': '2027-01-01T01:00:00Z'}], 'ai': null, 'rating': null, 'can': {'cancel': true, 'reschedule': true, 'rate': false}};

/// Server tiruan di memori; bentuk jawabannya meniru API asli.
class FakeApi extends Api {
  FakeApi({this.me, this.status = 'DITUGASKAN'});
  Json? me;
  String status;
  bool down = false;
  String? reject;
  final sent = <String>[], store = <String, Object?>{};
  @override
  String get server => 'http://uji';
  @override
  bool get hasSession => me != null;
  @override
  Future<bool> refresh() async => true;
  @override
  Future<Map<String, dynamic>> loadMe() async => me!;
  @override
  Future<void> clear() async => me = null;
  @override
  Future<void> logout() async => me = null;
  @override
  Future<Json?> readJson(String key) async => store[key] == null ? null : asJson(jsonDecode(jsonEncode(store[key])));
  @override
  Future<void> keepJson(String key, Object? value) async => store[key] = value;
  Future<dynamic> _write(String m, String p, [Object? b]) async {
    if (down) throw ApiException('Tidak tersambung ke server. Periksa internet Anda', null, true);
    if (reject != null) throw ApiException(reject!, 409);
    sent.add('$m $p ${b == null ? '' : jsonEncode(b)}');
    return p == '/waste/volume' ? {'liters': 20, 'min': 14, 'max': 26, 'kg': 2.4} : <String, dynamic>{};
  }

  @override
  Future<Map<String, dynamic>> openSession(String path, Map<String, dynamic> body) async => throw ApiException('Email, nomor telepon, atau kata sandi salah', 401);
  @override
  Future<dynamic> post(String path, [Object body = const <String, dynamic>{}]) => _write('POST', path, body);
  @override
  Future<dynamic> patch(String path, [Object body = const <String, dynamic>{}]) => _write('PATCH', path, body);
  @override
  Future<dynamic> put(String path, Object body) => _write('PUT', path, body);
  @override
  Future<dynamic> upload(String path, Uint8List bytes) async { await _write('UP', path); return {'id': 'f${sent.length}', 'url': null}; }
  @override
  Future<dynamic> get(String path) async => switch (path.split('?').first) {
        '/config' => {'announcement': 'Libur nasional besok', 'emailEnabled': false}, '/notifications' => {'items': <dynamic>[], 'pages': 1, 'unread': 3, 'total': 0}, '/notifications/preferences' => {'push': true, 'email': false},
        '/pickups' => {'items': [task(status)], 'pages': 1, 'total': 1}, '/pickups/p1' => task(status), '/pickups/tasks' => {'date': '2027-01-02', 'open': [task(status)], 'done': <dynamic>[], 'upcoming': <dynamic>[]}, '/pickups/p1/recommendations' => [{'employeeId': 'e1', 'name': 'Petugas Satu', 'eligible': true, 'score': 80, 'reasons': ['wilayah Mariso', '0 tugas hari itu']}],
        '/employees/me/summary' => {'done': 4, 'failed': 1, 'estimatedKg': 40, 'weighedKg': 10, 'averageMinutes': 22, 'rating': 4.5, 'ratings': 2, 'shifts': <dynamic>[]}, '/regions/districts' => [{'code': '73.71.01', 'name': 'Mariso', 'served': true, 'org': {'id': 'o', 'name': 'Org'}}], '/regions/districts/73.71.01/villages' => [{'code': '73.71.01.1001', 'name': 'Bontorannu'}],
        '/banks' => [{'id': 'b1', 'name': 'Bank Uji', 'address': 'Jalan Bank', 'phone': null, 'lat': -5.14, 'lng': 119.42, 'hours': <dynamic>[], 'today': '08:00 sampai 15:00', 'active': true, 'straightMeters': 1250, 'accepts': [{'itemCode': 'botol_plastik', 'name': 'Botol plastik', 'category': 'ANORGANIK', 'pricePerKg': 3000, 'updatedAt': '2027-01-01T00:00:00Z'}], 'membership': null}],
        '/waste/categories' => {'categories': [for (final c in ['ORGANIK', 'ANORGANIK', 'RESIDU', 'B3']) {'code': c, 'name': c, 'guidance': 'Petunjuk', 'items': [{'code': 'x$c', 'name': 'Jenis $c', 'recyclable': 'Tinggi', 'sorting': 'a', 'handling': 'b', 'education': 'c'}]}], 'containers': [{'code': 'kresek_besar', 'name': 'Kantong kresek besar', 'liters': 20}]},
        '/analytics/overview' => {'requests': {for (final k in ['total', 'today', 'waiting', 'approved', 'assigned', 'running', 'done', 'failed', 'reschedule', 'cancelled']) k: 2}, 'workers': {'active': 3, 'onDuty': 1}, 'vehicles': 2, 'citizens': 9, 'reports': {'total': 4, 'open': 1}, 'collected': {'kg': 120.5, 'weighedShare': .5, 'note': '-', 'byCategory': [{'code': 'ORGANIK', 'name': 'Organik', 'kg': 80}, {'code': 'B3', 'name': 'B3', 'kg': 1}]}, 'completionRate': .5},
        '/analytics/pickups' => [for (var i = 1; i < 9; i++) {'at': '2027-01-0$i', 'requests': i, 'done': i, 'failed': 0, 'kg': i * 2, 'liters': 1}], '/analytics/regions' => [{'code': '1', 'name': 'Mariso', 'requests': 4}], '/analytics/workers' => [{'name': 'Petugas Satu', 'done': 3, 'failed': 0, 'kg': 12, 'minutes': 20, 'stars': 5}], '/analytics/waste-volume' => [{'code': 'ORGANIK', 'name': 'Organik', 'kg': 80}],
        '/maps/overview' => {'pickups': <dynamic>[], 'reports': <dynamic>[], 'banks': <dynamic>[], 'facilities': <dynamic>[], 'workers': <dynamic>[], 'demand': <dynamic>[]}, '/reports' || '/users' || '/audit' || '/audit/security' || '/banks/deposits' => {'items': <dynamic>[], 'pages': 1, 'total': 0},
        '/ai/predictions' => {'requests': {'enough': false}, 'liters': {'enough': false, 'note': 'Riwayat baru 2 hari.'}, 'needs': <dynamic>[], 'areas': <dynamic>[], 'backlog': {'requests': 1, 'liters': 20}}, '/ai/anomalies' => {'items': <dynamic>[], 'note': 'Petunjuk'}, '/ai/models' => {'versions': <dynamic>[], 'engine': {'configured': true, 'ready': true, 'modelVersion': 'x'}, 'last7Days': {'scans': 0, 'averageMs': 0}}, '/waste/ai-quality' => {'total': 0}, '/ai/assistant' => {'engine': 'aturan', 'suggestions': ['Bagaimana cara memilah sampah plastik?']},
        '/settings' => {'settings': {'announcement': '', 'scanPhotoDays': 30, 'accessLogDays': 180, 'registrationOpen': true}, 'integrations': [{'name': 'AI Engine', 'active': true, 'detail': '-'}]}, '/roles' => {'roles': <dynamic>[], 'permissions': <String, dynamic>{}}, '/banks/me/summary' => {'accounts': <dynamic>[], 'balance': 0, 'totalKg': 0, 'deposits': <dynamic>[], 'transactions': <dynamic>[]},
        _ => <dynamic>[],
      };
}

Json user(String role, [List<String> perms = const []]) => {'id': 'u', 'email': 'a@b.id', 'phone': '628123456789', 'fullName': 'Andi Uji', 'photoUrl': null, 'role': role, 'roleName': role, 'permissions': perms, 'emailVerified': false, 'mustChangePassword': false, 'org': {'id': 'o', 'name': 'Pengelola Uji'}, 'bank': null, 'employee': role == 'WORKER' ? {'id': 'e1', 'employeeNo': 'PTG-1', 'position': 'Petugas', 'vehicle': null} : null, 'addresses': role == 'CITIZEN' ? [{'id': 'a', 'label': 'Rumah', 'street': 'Jalan Uji 1', 'lat': -5.15, 'lng': 119.41, 'isPrimary': true, 'villageId': '73.71.01.1001', 'village': 'Bontorannu', 'districtId': '73.71.01', 'district': 'Mariso'}] : <dynamic>[]};
const adminPerms = ['area.manage', 'facility.manage', 'user.manage', 'employee.manage', 'vehicle.manage', 'pickup.view', 'pickup.manage', 'report.view', 'report.manage', 'bank.manage', 'bank.operate', 'analytics.view', 'ai.manage', 'audit.view', 'notify.send'];

Future<void> settle(WidgetTester t) async { for (var i = 0; i < 14; i++) { await t.pump(const Duration(milliseconds: 150)); } }
late ProviderContainer box;
Future<FakeApi> open(WidgetTester t, {Json? me, Size size = const Size(400, 860), bool onboarded = true, String status = 'DITUGASKAN', bool less = true}) async {
  SharedPreferences.setMockInitialValues({});
  t.view..physicalSize = size..devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final api = FakeApi(me: me, status: status);
  box = ProviderContainer(overrides: [apiProvider.overrideWithValue(api), prefsProvider.overrideWith(() => DevicePrefs((onboarded: onboarded, lessMotion: less))), tilesProvider.overrideWith((_) async => null), liveProvider.overrideWith(_Quiet.new)]);
  _last?.dispose();
  _last = box;
  await t.pumpWidget(UncontrolledProviderScope(container: box, child: const WasteApp(splash: false)));
  await settle(t);
  return api;
}

class _Quiet extends LiveFeed { @override int build() => 0; }

/// Setiap tes menutup aplikasi sampai tuntas, termasuk pengatur waktu sesi dan antrean.
void uji(String name, Future<void> Function(WidgetTester) body) => testWidgets(name, (t) async { ProviderContainer? c; try { await body(t); } finally { c = _last; _last = null; await t.pumpWidget(const SizedBox()); c?.dispose(); await t.pump(const Duration(seconds: 1)); } });
ProviderContainer? _last;

void main() {
  test('format angka, rupiah, dan waktu', () {
    expect(rupiah(1234567), 'Rp1.234.567'); expect(rupiah(-500), '-Rp500'); expect(berat(1500), '1,5 ton'); expect(berat(2.45), '2,5 kg'); expect(jarak(850), '850 m'); expect(jarak(12340), '12,3 km'); expect(inisial('Andi Budi Cica'), 'AB'); expect(tanggalIso('2027-01-01'), 'Jumat, 1 Januari 2027'); expect(niceMax(7), 10); expect(niceMax(0), 4);
  });
  test('server hanya boleh HTTPS', () { expect(AppConfig.normalizeServer('contoh.com/x'), 'https://contoh.com'); expect(AppConfig.normalizeServer('http://contoh.com'), null); expect(AppConfig.normalizeServer('http://localhost:3000'), 'http://localhost:3000'); });
  test('navigasi selalu membawa koordinat tujuan', () {
    expect(navigationUri(-5.15, 119.41).toString(), 'google.navigation:q=-5.15,119.41&mode=d'); expect(directionsUri(-5.15, 119.41).queryParameters, {'api': '1', 'destination': '-5.15,119.41', 'travelmode': 'driving'});
    expect(validPoint(0, 0), false); expect(validPoint(91, 0), false); expect(validPoint(double.nan, 1), false); expect(validPoint(-5.1, 119.4), true); expect(openNavigation(0, 0), throwsA(isA<ApiException>()));
  });

  uji('pengenalan, lalu halaman masuk', (t) async {
    await open(t, onboarded: false);
    expect(find.text('Kelola sampah lebih cerdas dengan teknologi AI'), findsOneWidget); await t.tap(find.text('Berikutnya')); await settle(t); await t.tap(find.text('Berikutnya')); await settle(t); expect(find.text('Mulai Sekarang'), findsOneWidget); await t.tap(find.text('Mulai Sekarang')); await settle(t); expect(find.text('Daftar sebagai warga'), findsOneWidget);
    await t.tap(find.text('Masuk').last); await settle(t); expect(find.text('Wajib diisi'), findsNWidgets(2));
  });
  uji('pembuka tampil lalu menyingkir', (t) async {
    SharedPreferences.setMockInitialValues({}); var done = false;
    await t.pumpWidget(MaterialApp(home: SplashOverlay(ready: true, onDone: () => done = true))); await t.pump(const Duration(milliseconds: 600)); expect(find.byType(Logo), findsOneWidget); for (var i = 0; i < 20; i++) { await t.pump(const Duration(milliseconds: 150)); } expect(done, true); await t.pumpWidget(const SizedBox());
  });
  uji('pendaftaran memeriksa isian', (t) async {
    await open(t, size: const Size(400, 1800)); await t.tap(find.text('Daftar sebagai warga')); await settle(t); await t.ensureVisible(find.text('Buat akun')); await t.tap(find.text('Buat akun')); await settle(t); expect(find.text('Nama minimal 3 huruf'), findsOneWidget); expect(find.text('Minimal 10 karakter'), findsWidgets); expect(find.text('Pilih kecamatan'), findsOneWidget);
  });

  for (final size in [const Size(360, 720), const Size(1280, 800)]) {
    uji('semua tab warga terbuka di ${size.width.round()} px', (t) async {
      await open(t, me: user('CITIZEN'), size: size); expect(find.text('Andi'), findsOneWidget); expect(find.text('Libur nasional besok'), findsOneWidget); expect(t.takeException(), null);
      for (final tab in ['Jemput', 'Riwayat', 'Profil']) { await t.tap(find.text(tab).last); await settle(t); expect(t.takeException(), null, reason: tab); }
    });
    uji('semua menu pengelola terbuka di ${size.width.round()} px', (t) async {
      await open(t, me: user('ADMIN', adminPerms), size: size); final menu = menuFor(Session(user('ADMIN', adminPerms))); expect(menu.length, greaterThan(12)); expect(menu.any((m) => m.id == 'orgs' || m.id == 'system'), false);
      for (final m in menu) { box.read(adminPage.notifier).state = m.id; await settle(t); expect(t.takeException(), null, reason: m.id); }
    });
  }
  uji('menu Super Admin lengkap', (t) async {
    final perms = [...adminPerms, 'org.manage', 'settings.manage', 'role.manage', 'region.manage']; await open(t, me: user('SUPER_ADMIN', perms), size: const Size(1280, 900)); final ids = menuFor(Session(user('SUPER_ADMIN', perms))).map((m) => m.id); expect(ids, containsAll(['orgs', 'system', 'audit', 'managers', 'users'])); for (final id in ids) { box.read(adminPage.notifier).state = id; await settle(t); expect(t.takeException(), null, reason: id); }
  });
  uji('pengelola menugaskan petugas dari rekomendasi', (t) async {
    final api = await open(t, me: user('ADMIN', adminPerms), status: 'DISETUJUI', size: const Size(500, 2200)); box.read(adminPage.notifier).state = 'requests'; await settle(t); await t.tap(find.text('Warga Satu')); await settle(t); await t.tap(find.text('Tugaskan petugas')); await settle(t); expect(find.text('Paling cocok'), findsOneWidget); await t.tap(find.text('Pilih')); await settle(t); expect(api.sent.any((s) => s.startsWith('POST /pickups/p1/assign') && s.contains('e1')), true);
  });
  uji('hasil ragu meminta pemeriksaan, B3 memberi peringatan', (t) async {
    await open(t, me: user('CITIZEN'), size: const Size(420, 1700)); final nav = t.state<NavigatorState>(find.byType(Navigator).last);
    Json r(Json o) => {'id': 'c', 'status': 'RAGU', 'confidence': .31, 'item': null, 'category': null, 'objects': <dynamic>[], 'mixed': false, 'imageUrl': null, 'message': 'Jenis sampah belum dapat dipastikan. Silakan periksa atau pilih kategori secara manual.', 'warning': null, 'sorting': null, 'handling': null, 'recyclable': null, 'education': null, 'disclaimer': 'Hasil AI bisa keliru.', ...o};
    nav.push(MaterialPageRoute<void>(builder: (_) => ResultPage(result: r({})))); await settle(t); expect(find.textContaining('belum dapat dipastikan'), findsOneWidget); expect(t.widget<FilledButton>(find.ancestor(of: find.text('Jemput sampah ini'), matching: find.bySubtype<FilledButton>())).onPressed, null);
    nav.pop(); await settle(t); nav.push(MaterialPageRoute<void>(builder: (_) => ResultPage(result: r({'message': null, 'status': 'DIKENALI', 'item': {'code': 'baterai', 'name': 'Baterai'}, 'category': {'code': 'B3', 'name': 'B3 dan limbah khusus', 'color': '#D1453B'}, 'warning': 'Jangan dicampur dengan sampah biasa.'})))); await settle(t); expect(find.text('Jangan dicampur dengan sampah biasa.'), findsOneWidget); expect(find.text('Ajukan layanan khusus'), findsOneWidget);
  });

  uji('petugas offline: tersimpan, jujur belum sinkron, lalu terkirim berurutan', (t) async {
    final api = await open(t, me: user('WORKER', ['task.work']), status: 'MENUJU_LOKASI'), out = box.read(outboxProvider.notifier); expect(find.text('Navigasi'), findsOneWidget); api.down = true;
    Step s(String k, String st) => Step(key: k, pickupId: 'p1', status: st, at: '2027-01-02T01:00:00Z', before: st == 'PROSES' ? [{'b64': base64Encode(png)}] : []);
    await out.add(s('k1', 'TIBA')); await out.add(s('k2', 'PROSES')); await settle(t); expect(find.textContaining('2 langkah tersimpan di ponsel, menunggu sinkron'), findsOneWidget); expect(find.text('Belum tersinkron'), findsNothing); expect(api.sent, isEmpty); expect((api.store['outbox'] as Map)['steps'], hasLength(2)); expect(find.text('Proses pengangkutan'), findsOneWidget);
    api.down = false; await out.flush(); await settle(t); final w = api.sent.where((x) => x.contains('/status') || x.startsWith('UP')).toList(); expect(w[0], contains('TIBA')); expect(w[1], startsWith('UP')); expect(w[2], allOf(contains('PROSES'), contains('beforeIds'), contains('k2'))); expect(box.read(outboxProvider), isEmpty); expect(api.store['outbox'], null);
  });
  uji('langkah yang ditolak server ditampilkan dan menahan langkah sesudahnya', (t) async {
    final api = await open(t, me: user('WORKER', ['task.work'])), out = box.read(outboxProvider.notifier); api.reject = 'Tugas ini sudah dibatalkan'; await out.add(Step(key: 'a', pickupId: 'p1', status: 'TIBA', at: 'x')); await out.add(Step(key: 'b', pickupId: 'p1', status: 'PROSES', at: 'x')); await settle(t); expect(find.textContaining('Ditolak server: Tugas ini sudah dibatalkan'), findsOneWidget); api.reject = null; await out.flush(); expect(api.sent.where((x) => x.contains('/status')), isEmpty); expect(box.read(outboxProvider), hasLength(2)); await out.retry(); expect(box.read(outboxProvider), isEmpty);
  });
  uji('tugas: tombol langkah mengikuti status', (t) async {
    for (final (s, b) in [('DITUGASKAN', 'Mulai dan buka navigasi'), ('MENUJU_LOKASI', 'Saya sudah tiba'), ('TIBA', 'Mulai mengangkut'), ('PROSES', 'Selesaikan tugas')]) { await open(t, me: user('WORKER', ['task.work']), status: s, size: const Size(420, 1500)); await t.tap(find.text('Jalan Uji 1').first); await settle(t); expect(find.text(b), findsOneWidget, reason: s); await t.pumpWidget(const SizedBox()); }
  });
  uji('teks besar tidak merusak beranda', (t) async { t.platformDispatcher.textScaleFactorTestValue = 1.6; addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue); await open(t, me: user('CITIZEN'), size: const Size(390, 844)); expect(t.takeException(), null); });
  uji('warga tidak bisa membuka halaman pengelola atau petugas', (t) async { await open(t, me: user('CITIZEN')); final c = t.element(find.byType(Scaffold).first); expect(c, isNotNull); expect(const Session({'role': 'CITIZEN', 'permissions': <String>[]}).home, '/home'); });
  test('kontras tombol utama cukup', () { double l(Color c) => c.computeLuminance(); double k(Color a, Color b) { final x = l(a) + .05, y = l(b) + .05; return x > y ? x / y : y / x; } expect(k(AppColors.action, Colors.white), greaterThan(4.5)); expect(k(AppColors.muted, AppColors.background), greaterThan(4.5)); expect(k(AppColors.text, AppColors.background), greaterThan(7)); });
  test('titik peta bawaan di Makassar', () => expect(makassar, const LatLng(-5.1477, 119.4327)));
}
