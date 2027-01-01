import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' hide Step;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/format.dart';
import '../../core/providers.dart';
import '../../services/api.dart';
import '../../services/location.dart';
import '../../services/outbox.dart';
import '../../shared/map.dart';
import '../../shared/ui.dart';
import '../../theme/app_theme.dart';
import '../pickup/pickup_page.dart';
import 'worker_shell.dart';

/// Satu tugas dari berangkat sampai selesai. Satu tombol besar untuk langkah berikutnya.
class TaskPage extends ConsumerStatefulWidget {
  const TaskPage(this.id, {super.key});
  final String id;
  @override
  ConsumerState<TaskPage> createState() => _TaskPageState();
}

class _TaskPageState extends ConsumerState<TaskPage> {
  List<Uint8List> _before = [], _after = [];
  final _kg = TextEditingController(), _liters = TextEditingController(), _note = TextEditingController();
  @override
  void dispose() {
    for (final c in [_kg, _liters, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _go(String status, {String? note, List<Uint8List> before = const [], List<Uint8List> after = const [], double? kg, double? liters}) async {
    final box = ref.read(outboxProvider.notifier);
    await box.add(Step(key: newKey(), pickupId: widget.id, status: status, at: DateTime.now().toUtc().toIso8601String(), note: note, before: [for (final p in before) await box.keepPhoto(p)], after: [for (final p in after) await box.keepPhoto(p)], kg: kg, liters: liters));
  }

  /// Persetujuan berbagi lokasi diminta sekali, dengan penjelasan, sebelum izin sistem muncul.
  Future<void> _track() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('trackingConsent') != true) {
      if (!mounted) return;
      final ok = await confirm(context, 'Bagikan lokasi selama tugas?', 'Pengelola melihat posisi Anda hanya selama tugas ini berjalan. Pelacakan berhenti sendiri saat tugas selesai, dan riwayat perjalanan tidak disimpan. Anda bisa menolak dan tetap bekerja.', yes: 'Setuju');
      await ref.read(apiProvider).post('/users/me/consents', {'kind': 'LOKASI', 'granted': ok, 'version': '2027-01'}).then((_) {}, onError: (_) {});
      if (!ok) return;
      await prefs.setBool('trackingConsent', true);
    }
    try {
      await ref.read(trackingProvider.notifier).start(widget.id);
    } on ApiException catch (e) {
      if (mounted) toast(context, '${e.message}. Tugas tetap bisa dilanjutkan', error: true);
    }
  }

  Future<void> _start(Json p) async {
    await _go('MENUJU_LOKASI');
    await _track();
    await openNavigation((p['lat'] as num).toDouble(), (p['lng'] as num).toDouble());
  }

  Future<void> _finish() async {
    if (_after.isEmpty) throw ApiException('Ambil foto sesudah pengangkutan');
    double? n(TextEditingController c) { final t = c.text.trim().replaceAll(',', '.'); if (t.isEmpty) return null; final v = double.tryParse(t); if (v == null || v < 0) throw ApiException('Angka berat atau volume tidak valid'); return v; }
    final kg = n(_kg), l = n(_liters);
    await _go('SELESAI', after: _after, kg: kg, liters: l, note: _note.text.trim().isEmpty ? null : _note.text.trim());
    await ref.read(trackingProvider.notifier).stop();
    if (!mounted) return;
    final waiting = ref.read(outboxProvider).any((s) => s.pickupId == widget.id);
    await showSuccess(context, waiting ? 'Tersimpan di ponsel' : 'Tugas selesai', waiting ? 'Akan dikirim otomatis saat internet tersambung. Jangan hapus aplikasi dulu.' : 'Bukti sudah diterima server dan warga sudah diberi kabar.');
    if (mounted) Navigator.of(context).maybePop();
  }

  Future<void> _stop(String status, String title) async {
    final note = await askText(context, title, 'Alasan');
    if (note == null) return;
    await _go(status, note: note);
    await ref.read(trackingProvider.notifier).stop();
    if (mounted) Navigator.of(context).maybePop();
  }

  Future<void> _issue() async {
    const kinds = {'AKSES_TERTUTUP': 'Akses tertutup', 'ALAMAT_SALAH': 'Alamat tidak ditemukan', 'SAMPAH_TIDAK_SESUAI': 'Sampah tidak sesuai', 'KENDARAAN': 'Kendaraan bermasalah', 'CUACA': 'Cuaca', 'LAINNYA': 'Lainnya'};
    var kind = 'AKSES_TERTUTUP';
    final note = TextEditingController(), key = newKey();
    await openForm<void>(context, 'Laporkan kendala', StatefulBuilder(builder: (c, set) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Wrap(spacing: 8, runSpacing: 6, children: [for (final k in kinds.entries) ChoiceChip(label: Text(k.value), selected: kind == k.key, onSelected: (_) => set(() => kind = k.key))]), const Gap(14), Field('Jelaskan kendalanya', note, lines: 3),
          BusyButton('Kirim ke pengelola', () async { await ref.read(apiProvider).post('/pickups/${widget.id}/issues', {'kind': kind, 'note': note.text.trim(), 'eventKey': key}); if (c.mounted) { Navigator.pop(c); toast(context, 'Kendala dikirim ke pengelola'); } }),
        ])));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Tugas'), actions: [PopupMenuButton<String>(tooltip: 'Pilihan lain', onSelected: (v) => v == 'issue' ? _issue() : v == 'fail' ? _stop('GAGAL', 'Tugas gagal') : _stop('JADWAL_ULANG', 'Minta jadwal ulang'), itemBuilder: (_) => const [PopupMenuItem(value: 'issue', child: Text('Laporkan kendala')), PopupMenuItem(value: 'later', child: Text('Minta jadwal ulang')), PopupMenuItem(value: 'fail', child: Text('Tandai gagal'))])]),
        body: Column(children: [
          Expanded(child: PageBody(children: [Fetch('/pickups/${widget.id}', lines: 6, (d) {
            final p = asJson(d), s = shownStatus(ref, p), at = LatLng((p['lat'] as num).toDouble(), (p['lng'] as num).toDouble()), waiting = ref.watch(outboxProvider).any((x) => x.pickupId == widget.id), images = asList(p['images']), phone = (p['requester'] as Map)['phone'] as String?;
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              PickupProgress(s), const Gap(12), Wrap(spacing: 8, runSpacing: 6, children: [StatusPill(s, statusText[s] ?? '${p['statusText']}'), if (waiting) const StatusPill('MENUNGGU', 'Belum tersinkron')]), const Gap(16),
              Text('${p['address']}', style: Theme.of(context).textTheme.headlineSmall), Text('${p['village']}, ${p['district']}', style: const TextStyle(color: AppColors.muted)), const Gap(14),
              ClipRRect(borderRadius: BorderRadius.circular(18), child: SizedBox(height: 180, child: MapView(center: at, zoom: 16, markers: [pin(at, Icons.delete_outline, AppColors.danger, label: 'Titik penjemputan')]))), const Gap(12),
              Row(children: [Expanded(child: BusyButton('Navigasi', icon: Icons.navigation_outlined, outlined: s != 'MENUJU_LOKASI', () => openNavigation(at.latitude, at.longitude))), if (phone != null) ...[const Gap(10), OutlinedButton.icon(onPressed: () => call(context, phone), icon: const Icon(Icons.call_outlined), label: const Text('Telepon'))]]),
              const SectionTitle('Yang diangkut'), Row(children: [BinIcon('${(p['category'] as Map)['code']}', size: 56, open: true), const Gap(14), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${(p['category'] as Map)['name']}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)), Text('Sekitar ${angka(p['volumeLiters'] as num)} liter, ${berat(p['estimatedKg'] as num)} (perkiraan)', style: const TextStyle(color: AppColors.muted))]))]),
              if ((p['category'] as Map)['code'] == 'B3') const Padding(padding: EdgeInsets.only(top: 12), child: Notice('Limbah B3. Pakai sarung tangan, angkut terpisah, dan jangan dicampur dengan muatan lain.', kind: 'danger')),
              InfoRow(Icons.person_outline, 'Pemohon', '${(p['requester'] as Map)['name']}'), InfoRow(Icons.event, 'Jadwal', '${tanggalIso(p['scheduledDate'] as String?)}, ${p['scheduledTime'] ?? '-'}'), if (p['note'] != null) InfoRow(Icons.notes, 'Catatan', '${p['note']}'),
              if (images.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Wrap(spacing: 10, runSpacing: 10, children: [for (final i in images) NetPhoto(i['url'] as String?, size: 92)])),
              if (s == 'TIBA') ...[const SectionTitle('Foto sebelum diangkut'), PhotoStrip(photos: _before, cameraOnly: true, label: 'Ambil foto', onChanged: (v) => setState(() => _before = v))],
              if (s == 'PROSES') ...[const SectionTitle('Foto sesudah diangkut'), PhotoStrip(photos: _after, cameraOnly: true, label: 'Ambil foto', onChanged: (v) => setState(() => _after = v)), const SectionTitle('Hasil timbangan'), Row(children: [Expanded(child: Field('Berat (kg)', _kg, type: const TextInputType.numberWithOptions(decimal: true))), const Gap(12), Expanded(child: Field('Volume nyata (liter)', _liters, type: const TextInputType.numberWithOptions(decimal: true)))]), const Text('Kosongkan bila tidak ditimbang. Jangan diisi dengan perkiraan.', style: TextStyle(fontSize: 13, color: AppColors.muted)), const Gap(12), Field('Catatan', _note, lines: 2)],
            ]);
          })])),
          _NextStep(widget.id, builder: (p, s) => switch (s) {
            'DITUGASKAN' => BusyButton('Mulai dan buka navigasi', icon: Icons.play_arrow, () => _start(p)), 'MENUJU_LOKASI' => BusyButton('Saya sudah tiba', icon: Icons.place_outlined, () => _go('TIBA')),
            'TIBA' => BusyButton('Mulai mengangkut', icon: Icons.recycling, () async { if (_before.isEmpty) throw ApiException('Ambil foto sebelum pengangkutan'); await _go('PROSES', before: _before); }), 'PROSES' => BusyButton('Selesaikan tugas', icon: Icons.check, _finish), _ => null,
          }),
        ]),
      );
}

class _NextStep extends ConsumerWidget {
  const _NextStep(this.id, {required this.builder});
  final String id;
  final Widget? Function(Json p, String status) builder;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(fetchProvider('/pickups/$id')).valueOrNull;
    if (d == null) return const SizedBox.shrink();
    final p = asJson(d), b = builder(p, shownStatus(ref, p));
    return b == null ? const SizedBox.shrink() : Material(color: Colors.white, child: SafeArea(top: false, child: Container(width: double.infinity, padding: const EdgeInsets.fromLTRB(20, 12, 20, 12), decoration: const BoxDecoration(border: Border(top: BorderSide(color: AppColors.line))), child: b)));
  }
}
