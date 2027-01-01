import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../core/providers.dart';
import 'api.dart';

String newKey() => List.generate(20, (_) => 'abcdefghijkmnpqrstuvwxyz23456789'[Random.secure().nextInt(32)]).join();

/// Satu langkah kerja petugas yang belum diterima server.
class Step {
  Step({required this.key, required this.pickupId, required this.status, required this.at, this.note, this.before = const [], this.after = const [], this.kg, this.liters, this.error});
  factory Step.fromJson(Json j) => Step(key: j['key'] as String, pickupId: j['pickupId'] as String, status: j['status'] as String, at: j['at'] as String, note: j['note'] as String?, before: [for (final x in j['before'] as List) asJson(x)], after: [for (final x in j['after'] as List) asJson(x)], kg: (j['kg'] as num?)?.toDouble(), liters: (j['liters'] as num?)?.toDouble(), error: j['error'] as String?);
  final String key, pickupId, status, at;
  final String? note;

  /// Foto: {'path': berkas di perangkat} atau {'id': sudah diunggah}
  final List<Json> before, after;
  final double? kg, liters;
  String? error;
  Json toJson() => {'key': key, 'pickupId': pickupId, 'status': status, 'at': at, 'note': note, 'before': before, 'after': after, 'kg': kg, 'liters': liters, 'error': error};
}

/// Antrean kerja petugas. Setiap langkah disimpan dulu di perangkat, lalu dikirim berurutan.
/// Langkah baru dianggap tersinkron setelah server menjawab; sebelum itu selalu tampil sebagai "menunggu sinkron".
class Outbox extends Notifier<List<Step>> {
  Timer? _timer;
  bool _sending = false;
  Api get _api => ref.read(apiProvider);

  @override
  List<Step> build() {
    final worker = ref.watch(sessionProvider.select((s) => s.valueOrNull?.role == 'WORKER'));
    ref.onDispose(() => _timer?.cancel());
    if (!worker) return const [];
    Future.microtask(_restore);
    _timer = Timer.periodic(const Duration(seconds: 20), (_) => flush());
    return const [];
  }

  Future<void> _restore() async {
    final j = await _api.readJson('outbox');
    if (j != null && state.isEmpty) state = [for (final x in j['steps'] as List) Step.fromJson(asJson(x))];
    await flush();
  }

  Future<void> _persist() => _api.keepJson('outbox', state.isEmpty ? null : {'steps': [for (final s in state) s.toJson()]});
  Step? pending(String pickupId) => state.where((s) => s.pickupId == pickupId).lastOrNull;

  Future<Json> keepPhoto(Uint8List bytes) async {
    if (kIsWeb) return {'b64': base64Encode(bytes)};
    final f = File('${(await getApplicationSupportDirectory()).path}/bukti-${newKey()}.jpg');
    await f.writeAsBytes(bytes, flush: true);
    return {'path': f.path};
  }

  Future<void> add(Step s) async {
    state = [...state, s];
    await _persist();
    await flush();
  }

  Future<void> discard(String pickupId) async {
    for (final s in state.where((s) => s.pickupId == pickupId)) {
      _dropFiles(s);
    }
    state = state.where((s) => s.pickupId != pickupId).toList();
    await _persist();
    ref.invalidate(fetchProvider);
  }

  void _dropFiles(Step s) {
    for (final p in [...s.before, ...s.after]) {
      if (p['path'] != null) unawaited(File(p['path'] as String).delete().then((_) {}, onError: (_) {}));
    }
  }

  Future<List<String>> _upload(List<Json> photos) async {
    for (final p in photos) {
      if (p['id'] != null) continue;
      final bytes = p['b64'] != null ? base64Decode(p['b64'] as String) : await File(p['path'] as String).readAsBytes();
      p['id'] = asJson(await _api.upload('/files?purpose=bukti', bytes))['id'];
      await _persist();
    }
    return [for (final p in photos) p['id'] as String];
  }

  Future<void> flush() async {
    if (_sending || state.isEmpty) return;
    _sending = true;
    var sent = false;
    try {
      final blocked = <String>{};
      for (final s in [...state]) {
        if (blocked.contains(s.pickupId)) continue;
        if (s.error != null) {
          blocked.add(s.pickupId);
          continue;
        }
        try {
          final before = await _upload(s.before), after = await _upload(s.after);
          final body = {'eventKey': s.key, 'at': s.at, if (s.note != null) 'note': s.note, if (before.isNotEmpty) 'beforeIds': before};
          if (s.status == 'SELESAI') {
            await _api.post('/pickups/${s.pickupId}/complete', {...body, 'afterIds': after, if (s.kg != null) 'actualKg': s.kg, if (s.liters != null) 'actualLiters': s.liters});
          } else {
            await _api.patch('/pickups/${s.pickupId}/status', {...body, 'status': s.status, if (after.isNotEmpty) 'afterIds': after});
          }
          _dropFiles(s);
          state = state.where((x) => x.key != s.key).toList();
          sent = true;
        } on ApiException catch (e) {
          if (e.offline || e.status == 429 || (e.status ?? 500) >= 500 || e.status == 401) break;
          s.error = e.message;
          blocked.add(s.pickupId);
          state = [...state];
        } on FileSystemException {
          s.error = 'Foto di perangkat tidak ditemukan. Ulangi langkah ini';
          state = [...state];
        }
        await _persist();
      }
    } finally {
      _sending = false;
    }
    if (sent) ref.invalidate(fetchProvider);
  }

  /// Petugas mencoba lagi langkah yang ditolak server.
  Future<void> retry() async {
    for (final s in state) {
      s.error = null;
    }
    state = [...state];
    await flush();
  }
}

final outboxProvider = NotifierProvider<Outbox, List<Step>>(Outbox.new);
