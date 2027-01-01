import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/providers.dart';
import '../../services/api.dart';
import '../../shared/ui.dart';
import '../../theme/app_theme.dart';
import '../pickup/pickup_page.dart';

/// Tindakan pengelola atas satu permintaan, sesuai statusnya.
class RequestActions extends ConsumerWidget {
  const RequestActions(this.p, {super.key});
  final Json p;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(sessionProvider).valueOrNull?.can('pickup.manage') != true) return const SizedBox.shrink();
    final s = p['status'] as String, id = p['id'];
    Future<void> act(String path, Json body, String done) async { await ref.read(apiProvider).post('/pickups/$id/$path', body); ref.invalidate(fetchProvider); if (context.mounted) toast(context, done); }
    final pref = (date: (p['preferredDate'] as String), time: p['preferredTime'] as String), ai = p['ai'] as Map?;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (ai != null) Padding(padding: const EdgeInsets.only(top: 14), child: InfoRow(Icons.auto_awesome_outlined, 'Hasil AI', '${ai['item'] ?? 'belum pasti'}'.replaceAll('_', ' ') + (ai['corrected'] == true ? ', dikoreksi warga' : ', keyakinan ${((ai['confidence'] as num) * 100).round()}%'))), const SectionTitle('Tindakan'),
      if (s == 'MENUNGGU') ...[BusyButton('Setujui untuk ${tanggalPendek(pref.date)}, ${pref.time}', icon: Icons.check, () => act('approve', {'date': pref.date, 'time': pref.time}, 'Permintaan disetujui')), const Gap(10)],
      if (['MENUNGGU', 'DISETUJUI', 'DITUGASKAN', 'JADWAL_ULANG', 'GAGAL'].contains(s)) ...[BusyButton(s == 'DITUGASKAN' ? 'Ganti petugas' : 'Tugaskan petugas', icon: Icons.badge_outlined, outlined: s == 'MENUNGGU', () => openForm<void>(context, 'Pilih petugas', AssignForm(p))), const Gap(10), BusyButton(s == 'MENUNGGU' ? 'Setujui dengan jadwal lain' : 'Ubah jadwal', outlined: true, icon: Icons.update, () async { final x = await pickSlot(context); if (x != null) await act(s == 'MENUNGGU' ? 'approve' : 'reschedule', {'date': x.date, 'time': x.time}, 'Jadwal disimpan'); }), const Gap(10)],
      if (s == 'MENUNGGU') BusyButton('Tolak', outlined: true, danger: true, () async { final n = await askText(context, 'Tolak permintaan', 'Alasan untuk warga'); if (n != null) await act('reject', {'note': n}, 'Permintaan ditolak'); }),
      if (['MENUJU_LOKASI', 'TIBA', 'PROSES', 'SELESAI', 'DIBATALKAN', 'DITOLAK'].contains(s)) const Text('Tidak ada tindakan untuk status ini.', style: TextStyle(color: AppColors.muted)),
    ]);
  }
}

/// Rekomendasi petugas beserta alasannya. Pengelola yang memutuskan, dan bisa memaksa bila kapasitas penuh.
class AssignForm extends ConsumerWidget {
  const AssignForm(this.p, {super.key});
  final Json p;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Future<void> assign(Json e) async {
      final api = ref.read(apiProvider), path = '/pickups/${p['id']}/assign', body = {'employeeId': e['employeeId']};
      try {
        await api.post(path, body);
      } on ApiException catch (x) {
        if (x.status != 409 || !context.mounted || !await confirm(context, 'Tetap tugaskan?', '${x.message}.', yes: 'Tugaskan')) rethrow;
        await api.post(path, {...body, 'force': true});
      }
      ref.invalidate(fetchProvider);
      if (context.mounted) { Navigator.pop(context); toast(context, '${e['name']} ditugaskan'); }
    }

    return Fetch('/pickups/${p['id']}/recommendations', (d) {
      final l = asList(d);
      if (l.isEmpty) return const EmptyState('Belum ada petugas aktif di organisasi ini.', icon: Icons.badge_outlined);
      return Column(children: [
        for (final (i, e) in l.indexed) ...[
          if (i > 0) const Divider(height: 22),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Avatar(e['name'] as String, null), const Gap(12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [Text('${e['name']}', style: const TextStyle(fontWeight: FontWeight.w700)), if (i == 0 && e['eligible'] == true) const StatusPill('DISETUJUI', 'Paling cocok')]), const Gap(3), Text((e['reasons'] as List).join(', '), style: const TextStyle(fontSize: 13, color: AppColors.muted, height: 1.4))])), const Gap(10),
            SizedBox(width: 104, child: BusyButton('Pilih', () => assign(e), outlined: i > 0 || e['eligible'] != true)),
          ]),
        ],
      ]);
    });
  }
}

class ReportActions extends ConsumerWidget {
  const ReportActions(this.r, {super.key});
  final Json r;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = r['status'] as String;
    Future<void> set(Json body, String done) async { await ref.read(apiProvider).patch('/reports/${r['id']}/status', body); ref.invalidate(fetchProvider); if (context.mounted) toast(context, done); }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SectionTitle('Tindakan'),
      if (s == 'BARU') ...[BusyButton('Laporan benar', icon: Icons.verified_outlined, () async { final p = await showDialog<int>(context: context, builder: (c) => SimpleDialog(title: const Text('Prioritas'), children: [for (final (v, t) in [(0, 'Biasa'), (1, 'Perlu segera'), (2, 'Penting'), (3, 'Darurat')]) SimpleDialogOption(onPressed: () => Navigator.pop(c, v), child: Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Text(t)))])); if (p != null) await set({'status': 'TERVERIFIKASI', 'priority': p}, 'Laporan diverifikasi'); }), const Gap(10)],
      if (s == 'TERVERIFIKASI' || s == 'DITUGASKAN') ...[BusyButton(s == 'DITUGASKAN' ? 'Ganti petugas' : 'Tugaskan petugas', icon: Icons.badge_outlined, () => openForm<void>(context, 'Tugaskan petugas', _AssignReport(r))), const Gap(10)],
      if (s == 'DITANGANI' || s == 'DITUGASKAN') BusyButton('Tutup laporan', icon: Icons.task_alt, outlined: true, () async { final n = await askText(context, 'Tutup laporan', 'Pesan untuk pelapor', required: false); if (n != null) await set({'status': 'SELESAI', if (n.isNotEmpty) 'note': n}, 'Laporan ditutup'); }),
      if (s == 'BARU' || s == 'TERVERIFIKASI') BusyButton('Tidak dapat diproses', outlined: true, danger: true, () async { final n = await askText(context, 'Tidak dapat diproses', 'Alasan untuk pelapor'); if (n != null) await set({'status': 'DITOLAK', 'note': n}, 'Laporan ditutup'); }),
      if (s == 'SELESAI' || s == 'DITOLAK') const Text('Laporan sudah ditutup.', style: TextStyle(color: AppColors.muted)),
    ]);
  }
}

class _AssignReport extends ConsumerStatefulWidget {
  const _AssignReport(this.r);
  final Json r;
  @override
  ConsumerState<_AssignReport> createState() => _AssignReportState();
}

class _AssignReportState extends ConsumerState<_AssignReport> {
  String? _e;
  ({String date, String time}) _slot = (date: ymd(DateTime.now().add(const Duration(days: 1))), time: '08:00');
  final _v = TextEditingController(text: '200');
  @override
  void dispose() {
    _v.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Fetch('/employees?page=1&orgId=${(widget.r['org'] as Map)['id']}', (d) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        DropdownButtonFormField<String>(initialValue: _e, decoration: const InputDecoration(labelText: 'Petugas'), items: [for (final e in asList(d)) if (e['active'] == true) DropdownMenuItem(value: e['id'] as String, child: Text('${e['fullName']}'))], onChanged: (v) => _e = v), const Gap(8),
        InfoRow(Icons.event, 'Jadwal', '${tanggalPendek(_slot.date)}, ${_slot.time}', onTap: () async { final x = await pickSlot(context); if (x != null) setState(() => _slot = x); }), const Gap(8), Field('Perkiraan volume (liter)', _v, type: TextInputType.number, hint: 'Gerobak motor sekitar 1.000 liter'),
        BusyButton('Tugaskan', () async { final v = double.tryParse(_v.text.trim()); if (_e == null) throw ApiException('Pilih petugas'); if (v == null || v < 1) throw ApiException('Isi perkiraan volume'); await ref.read(apiProvider).post('/reports/${widget.r['id']}/assign', {'employeeId': _e, 'date': _slot.date, 'time': _slot.time, 'volumeLiters': v}); ref.invalidate(fetchProvider); if (context.mounted) { Navigator.pop(context); toast(context, 'Petugas ditugaskan'); } }),
      ]));
}
