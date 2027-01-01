import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/providers.dart';
import '../../shared/charts.dart';
import '../../shared/ui.dart';
import '../../theme/app_theme.dart';
import 'admin_shell.dart';
import 'team_pages.dart';

class AiPage extends StatelessWidget {
  const AiPage({super.key});
  @override
  Widget build(BuildContext context) => const DefaultTabController(length: 4, child: Column(children: [TabBar(isScrollable: true, tabs: [Tab(text: 'Usulan jadwal'), Tab(text: 'Prediksi'), Tab(text: 'Perlu diperiksa'), Tab(text: 'Mutu model')]), Expanded(child: TabBarView(children: [_Schedule(), _Prediction(), _Anomalies(), _Model()]))]));
}

class _Schedule extends ConsumerStatefulWidget {
  const _Schedule();
  @override
  ConsumerState<_Schedule> createState() => _ScheduleState();
}

class _ScheduleState extends ConsumerState<_Schedule> with AutomaticKeepAliveClientMixin {
  DateTime _date = DateTime.now().add(const Duration(days: 1));
  Json? _plan;
  final _skip = <String>{};
  @override
  bool get wantKeepAlive => true;
  Future<void> _decide(String d) async {
    final r = asJson(await ref.read(apiProvider).post('/ai/recommendations/${_plan!['id']}/decide', {'decision': d, 'skip': _skip.toList()})), failed = asList(r['failed']);
    ref.invalidate(fetchProvider);
    if (!mounted) return;
    setState(() => _plan = null);
    toast(context, d == 'DITOLAK' ? 'Usulan dibuang' : '${r['assigned']} tugas dibagikan${failed.isEmpty ? '' : '. ${failed.length} gagal: ${failed.first['reason']}'}', error: failed.isNotEmpty);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final p = _plan, routes = asList(p?['routes'] ?? const []), dropped = asList(p?['dropped'] ?? const []);
    return PageBody(width: 900, children: [
      const OrgPicker(), const Text('AI membagi permintaan ke petugas menurut jarak, kapasitas kendaraan, jam kerja, dan prioritas. Tidak ada yang berubah sebelum Anda setujui.', style: TextStyle(color: AppColors.muted)), const Gap(12),
      InfoRow(Icons.event, 'Tanggal', tanggal(_date), onTap: () async { final d = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 30))); if (d != null) setState(() => _date = d); }), const Gap(8), BusyButton('Susun usulan', icon: Icons.auto_awesome_outlined, outlined: p != null, () async { final r = asJson(await ref.read(apiProvider).post('/ai/scheduling', {'date': ymd(_date), 'orgId': targetOrg(ref)})); setState(() { _plan = r; _skip.clear(); }); }),
      if (p != null) ...[
        const Gap(16), Notice('${p['note']}'),
        for (final r in routes) ...[SectionTitle('${r['worker']}', top: 20), Text('${r['vehicle'] ?? 'Tanpa kendaraan'} · ${angka(r['liters'] as num)}${r['capacityLiters'] == null ? '' : ' dari ${angka(r['capacityLiters'] as num)}'} liter · ${jarak(r['distance'] as num)} · ${((r['duration'] as num) / 60).round()} menit', style: const TextStyle(color: AppColors.muted)), for (final (i, s) in asList(r['stops']).indexed) CheckboxListTile(contentPadding: EdgeInsets.zero, controlAffinity: ListTileControlAffinity.leading, value: !_skip.contains(s['pickupId']), onChanged: (v) => setState(() => v! ? _skip.remove(s['pickupId']) : _skip.add(s['pickupId'] as String)), title: Text('${i + 1}. ${s['address']}', style: const TextStyle(fontWeight: FontWeight.w600)), subtitle: Text('${s['time']} · ${s['village']} · ${angka(s['liters'] as num)} liter'))],
        if (dropped.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 14), child: Notice('${dropped.length} permintaan belum tertampung: ${dropped.map((x) => x['code']).join(', ')}. Tambah petugas atau pindahkan ke hari lain.', kind: 'warning')), const Gap(18), BusyButton('Setujui dan tugaskan', () => _decide('DITERIMA'), icon: Icons.check), const Gap(10), BusyButton('Buang usulan', () => _decide('DITOLAK'), outlined: true),
      ],
    ]);
  }
}

class _Prediction extends ConsumerWidget {
  const _Prediction();
  @override
  Widget build(BuildContext context, WidgetRef ref) => PageBody(width: 900, children: [const OrgPicker(), Fetch(withOrg(ref, '/ai/predictions'), (d) {
        final m = asJson(d), q = asJson(m['requests']), l = asJson(m['liters']), needs = asList(m['needs']), back = asJson(m['backlog']);
        if (l['enough'] != true) return Column(children: [EmptyState('${l['note']}', icon: Icons.hourglass_bottom), Text('Antrean sekarang: ${back['requests']} permintaan, ${angka(back['liters'] as num)} liter.', style: const TextStyle(fontWeight: FontWeight.w700))]);
        BarChart chart(Json f, String unit) => BarChart(unit: unit, labels: [for (final x in asList(f['days'])) tanggalPendek(x['date'] as String)], values: [for (final x in asList(f['days'])) (x['value'] as num).toDouble()], low: [for (final x in asList(f['days'])) (x['low'] as num).toDouble()], high: [for (final x in asList(f['days'])) (x['high'] as num).toDouble()]);
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const SectionTitle('Volume 7 hari ke depan', top: 4), chart(l, 'liter'), Text('${l['note']} Garis hitam menunjukkan kisaran kemungkinan.', style: const TextStyle(fontSize: 13, color: AppColors.muted)), const SectionTitle('Jumlah permintaan'), chart(q, 'permintaan'), const SectionTitle('Kebutuhan harian'),
          for (final n in needs) Padding(padding: const EdgeInsets.symmetric(vertical: 7), child: Row(children: [SizedBox(width: 74, child: Text(tanggalPendek(n['date'] as String), style: const TextStyle(fontWeight: FontWeight.w700))), Expanded(child: Text('${n['workersNeeded']} petugas (tersedia ${n['workersAvailable']})${n['vehiclesNeeded'] == null ? '' : ', ${n['vehiclesNeeded']} kendaraan'}')), StatusPill(n['risk'] == 'TINGGI' ? 'GAGAL' : n['risk'] == 'SEDANG' ? 'MENUNGGU' : 'SELESAI', n['risk'] == 'TINGGI' ? 'Bisa menumpuk' : n['risk'] == 'SEDANG' ? 'Waspada' : 'Aman')])),
          const SectionTitle('Per kecamatan, total 7 hari'), RankBars([for (final a in asList(m['areas'])) if ((a['forecast'] as Map)['enough'] == true) (label: '${a['name']}', value: asList((a['forecast'] as Map)['days']).fold<double>(0, (x, y) => x + (y['value'] as num)), color: null)], format: (v) => '${angka(v)} liter'),
        ]);
      })]);
}

class _Anomalies extends ConsumerWidget {
  const _Anomalies();
  @override
  Widget build(BuildContext context, WidgetRef ref) => PageBody(width: 900, children: [const OrgPicker(), Fetch(withOrg(ref, '/ai/anomalies'), (d) { final m = asJson(d), l = asList(m['items']); return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Notice('${m['note']}'), const Gap(8), if (l.isEmpty) const Center(child: EmptyState('Tidak ada pola yang perlu diperiksa.', icon: Icons.verified_outlined)), for (final a in l) ListTile(contentPadding: const EdgeInsets.symmetric(vertical: 4), leading: Icon(const {'BELUM_SELESAI': Icons.event_busy, 'TERLALU_LAMA': Icons.timer_outlined, 'BEDA_VOLUME': Icons.scale_outlined, 'MUNGKIN_GANDA': Icons.copy_all_outlined}[a['kind']] ?? Icons.insights, color: a['level'] == 'PENTING' ? AppColors.danger : AppColors.warning), title: Text('${a['title']}', style: const TextStyle(fontWeight: FontWeight.w700)), subtitle: Text('${a['detail']}'), trailing: const Icon(Icons.chevron_right), onTap: () => context.push('/pickup/${a['pickupId']}'))]); })]);
}

class _Model extends ConsumerWidget {
  const _Model();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    String pct(dynamic v) => v == null ? '-' : '${angka((v as num) * 100, 1)}%';
    return PageBody(width: 900, children: [
      Fetch('/ai/models', (d) {
        final m = asJson(d), e = asJson(m['engine']), v = asList(m['versions']).where((x) => x['active'] == true).firstOrNull, k = v == null ? null : asJson(v['metrics']), shown = k?['asShown'] as Map?;
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [Icon(e['ready'] == true ? Icons.check_circle : Icons.pause_circle_outline, color: e['ready'] == true ? AppColors.action : AppColors.warning), const Gap(10), Expanded(child: Text(e['ready'] == true ? 'AI Engine siap, model ${e['modelVersion']}' : e['configured'] == true ? 'AI Engine sedang tidur atau dinyalakan' : 'AI Engine belum dipasang', style: const TextStyle(fontWeight: FontWeight.w700)))]), const Gap(4), Text('${(m['last7Days'] as Map)['scans']} pindaian dalam 7 hari, rata-rata ${angka(((m['last7Days'] as Map)['averageMs'] as num) / 1000, 1)} detik.', style: const TextStyle(color: AppColors.muted)),
          if (k != null) ...[
            const SectionTitle('Hasil uji pada foto yang tidak dipakai melatih'), Sheet(child: StatGrid([Stat('Kategori tepat', (k['categoryAccuracy'] as num) * 100, format: (x) => '${angka(x, 1)}%'), Stat('Jenis rinci tepat', (k['fineAccuracy'] as num) * 100, format: (x) => '${angka(x, 1)}%'), Stat('Tepat saat AI yakin', ((shown?['precisionWhenAnswered'] ?? 0) as num) * 100, format: (x) => '${angka(x, 1)}%'), Stat('AI mengaku ragu', ((shown?['unsure'] ?? 0) as num) * 100, format: (x) => '${angka(x, 1)}%')])), const Gap(10),
            Text('Diuji pada ${angka((k['counts'] as Map)['test'] as num)} foto. Di lokasi yang belum pernah dilihat model, ketepatannya ${pct((k['unseenSite'] as Map?)?['itemAccuracy'])}. Angka di lapangan bisa berbeda, terutama untuk tumpukan campuran.', style: const TextStyle(color: AppColors.muted, height: 1.5)), const SectionTitle('Per kategori'),
            SingleChildScrollView(scrollDirection: Axis.horizontal, child: DataTable(horizontalMargin: 0, columnSpacing: 28, columns: const [DataColumn(label: Text('Kategori')), DataColumn(label: Text('Presisi'), numeric: true), DataColumn(label: Text('Recall'), numeric: true), DataColumn(label: Text('F1'), numeric: true), DataColumn(label: Text('Foto uji'), numeric: true)], rows: [for (final c in (k['categories'] as Map).entries) DataRow(cells: [DataCell(Text(categoryNames[c.key] ?? '${c.key}')), DataCell(Text(pct((c.value as Map)['precision']))), DataCell(Text(pct((c.value as Map)['recall']))), DataCell(Text(pct((c.value as Map)['f1']))), DataCell(Text('${(c.value as Map)['n']}'))])])),
          ],
        ]);
      }),
      const SectionTitle('Koreksi dari warga'), Fetch('/waste/ai-quality?page=1', lines: 2, (d) { final m = asJson(d), total = m['total'] as int; return Text(total == 0 ? 'Belum ada pindaian dari warga.' : '$total pindaian, ${m['corrected']} dikoreksi warga. Pada hasil yang AI yakin, ${m['wrongCategory']} kategorinya ternyata salah.', style: const TextStyle(height: 1.5)); }),
    ]);
  }
}
