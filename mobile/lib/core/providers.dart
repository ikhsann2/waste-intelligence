import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/firebase.dart';
import '../services/api.dart';
import '../services/realtime.dart';

typedef Json = Map<String, dynamic>;
Json asJson(dynamic v) => Map<String, dynamic>.from(v as Map);
List<Json> asList(dynamic v) => [for (final x in v as List) asJson(x)];
List<Json> itemsOf(dynamic v) => asList((v as Map)['items']);

class Session {
  const Session(this.data);
  final Json data;
  String get role => data['role'] as String;
  String get name => data['fullName'] as String? ?? data['email'] as String;
  bool get mustChangePassword => data['mustChangePassword'] == true;
  Json? get employee => data['employee'] == null ? null : asJson(data['employee']);
  Json? get org => data['org'] == null ? null : asJson(data['org']);
  Json? get bank => data['bank'] == null ? null : asJson(data['bank']);
  List<Json> get addresses => asList(data['addresses'] ?? const []);
  bool get isStaff => role != 'CITIZEN' && role != 'WORKER';
  bool get isSuper => role == 'SUPER_ADMIN';
  bool can(String permission) => (data['permissions'] as List).contains(permission);
  String get home => isStaff ? '/admin' : role == 'WORKER' ? '/work' : '/home';
}

final apiProvider = Provider<Api>((ref) => throw UnimplementedError('diisi di main'));

/// Pilihan di perangkat ini: pengenalan sudah dilihat, dan gerak dikurangi.
class DevicePrefs extends Notifier<({bool onboarded, bool lessMotion})> {
  DevicePrefs([this._initial = (onboarded: true, lessMotion: false)]);
  final ({bool onboarded, bool lessMotion}) _initial;
  @override
  ({bool onboarded, bool lessMotion}) build() => _initial;
  Future<void> finishOnboarding() async {
    state = (onboarded: true, lessMotion: state.lessMotion);
    await (await SharedPreferences.getInstance()).setBool('onboarded', true);
  }

  Future<void> setLessMotion(bool v) async {
    state = (onboarded: state.onboarded, lessMotion: v);
    await (await SharedPreferences.getInstance()).setBool('lessMotion', v);
  }
}

final prefsProvider = NotifierProvider<DevicePrefs, ({bool onboarded, bool lessMotion})>(DevicePrefs.new);

/// Naik setiap kali tersambung lagi, supaya semua data dimuat ulang.
final _onlineAgain = StateProvider((ref) => 0);

class SessionNotifier extends AsyncNotifier<Session?> {
  @override
  Future<Session?> build() async {
    final api = ref.watch(apiProvider);
    api.onSignedOut = () => state = const AsyncData(null);
    final timer = Timer.periodic(const Duration(seconds: 15), (_) { if (api.offline.value) reconnect(); });
    ref.onDispose(timer.cancel);
    if (!api.hasSession) return null;
    final me = api.cachedMe;
    if (me != null) {
      // Terbuka dengan identitas terakhir, juga tanpa internet. Hak akses tetap diperiksa server.
      unawaited(Future.microtask(reconnect));
      return Session(me);
    }
    if (!await api.refresh()) return null;
    return _ready(Session(await api.loadMe()));
  }

  Session _ready(Session s) {
    unawaited(PushSetup.register(ref.read(apiProvider)));
    return s;
  }

  Future<void> reload() async => state = AsyncData(_ready(Session(await ref.read(apiProvider).loadMe())));

  bool _connecting = false;
  Future<void> reconnect() async {
    final api = ref.read(apiProvider);
    if (_connecting || !api.hasSession) return;
    _connecting = true;
    final was = api.offline.value;
    try {
      if (await api.refresh()) {
        await reload();
        if (was) ref.read(_onlineAgain.notifier).state++;
      }
    } on ApiException {
      // Dicoba lagi oleh pengatur waktu.
    } finally {
      _connecting = false;
    }
  }

  Future<Json> open(String path, Json body) async {
    final r = await ref.read(apiProvider).openSession(path, body);
    await reload();
    return r;
  }

  Future<void> logout() async {
    await ref.read(apiProvider).logout();
    state = const AsyncData(null);
  }
}

final sessionProvider = AsyncNotifierProvider<SessionNotifier, Session?>(SessionNotifier.new);

/// Data GET apa pun; terikat pada sesi supaya data akun lama tidak terbawa.
final fetchProvider = FutureProvider.autoDispose.family<dynamic, String>((ref, path) {
  ref.watch(sessionProvider.select((s) => s.valueOrNull?.data['id']));
  ref.watch(_onlineAgain);
  return ref.watch(apiProvider).get(path);
});

/// Posisi petugas terbaru dari WebSocket, per tugas.
final liveLocationProvider = StateProvider<Map<String, Json>>((_) => const {});
final messengerKey = GlobalKey<ScaffoldMessengerState>();

/// Kabar langsung dari server: memuat ulang data dan menampilkan pemberitahuan di dalam aplikasi.
class LiveFeed extends Notifier<int> {
  @override
  int build() {
    final user = ref.watch(sessionProvider.select((s) => s.valueOrNull?.data['id']));
    if (user == null) return 0;
    Timer? soon;
    final rt = Realtime(ref.watch(apiProvider), (event, data) {
      if (event == 'location') {
        final d = asJson(data);
        ref.read(liveLocationProvider.notifier).state = {...ref.read(liveLocationProvider), d['pickupId'] as String: d};
        return;
      }
      if (event == 'notification') {
        state++;
        final d = asJson(data);
        messengerKey.currentState
          ?..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(duration: const Duration(seconds: 5), content: Row(children: [const Icon(Icons.notifications_active_outlined, color: Color(0xFFA8E6B2)), const SizedBox(width: 12), Expanded(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${d['title']}', style: const TextStyle(fontWeight: FontWeight.w700)), Text('${d['body']}', maxLines: 2, overflow: TextOverflow.ellipsis)]))])));
      }
      // Beberapa kabar beruntun cukup satu kali muat ulang.
      soon?.cancel();
      soon = Timer(const Duration(milliseconds: 400), () => ref.invalidate(fetchProvider));
    });
    rt.start();
    ref.onDispose(() {
      soon?.cancel();
      rt.stop();
    });
    return 0;
  }
}

final liveProvider = NotifierProvider<LiveFeed, int>(LiveFeed.new);
final unreadProvider = Provider.autoDispose<int>((ref) => (ref.watch(fetchProvider('/notifications?page=1')).valueOrNull as Map?)?['unread'] as int? ?? 0);
