import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/providers.dart';
import '../../services/files.dart';
import '../../shared/charts.dart';
import '../../shared/ui.dart';
import '../../theme/app_theme.dart';
import 'admin_shell.dart';

/// Urutan tetap supaya warna kategori tidak pernah berpindah arti.
const _order = ['ORGANIK', 'ANORGANIK', 'B3', 'RESIDU'];
List<({String label, double value, Color? color})> categoryRows(List<Json> c) => [for (final k in _order) for (final x in c) if (x['code'] == k) (label: x['name'] as String, value: (x['kg'] as num).toDouble(), color: AppColors.category[k])];

class DashboardPage extends ConsumerWidget {
  const DashboardPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void go(String id) => ref.read(adminPage.notifier).state = id;
    final wide = MediaQuery.sizeOf(context).width >= 1300;
    return PageBody(width: 1180, children: [
      const OrgPicker(),
      Fetch(withOrg(ref, '/analytics/overview'), lines: 5, (d) {
        final o = asJson(d), r = asJson(o['requests']), c = asJson(o['collected']), rp = asJson(o['reports']), w = asJson(o['workers']), todo = (r['waiting'] as int) + (r['reschedule'] as int);
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (todo > 0 || (rp['open'] as int) > 0) Notice([if (todo > 0) '$todo permintaan perlu keputusan', if ((rp['open'] as int) > 0) '${rp['open']} laporan warga belum selesai'].join(' dan '), kind: 'warning', action: todo > 0 ? 'Buka permintaan' : 'Buka laporan', onAction: () => go(todo > 0 ? 'requests' : 'reports')), const Gap(12),
          Sheet(child: StatGrid([
            Stat('Masuk hari ini', r['today'] as num, icon: Icons.today), Stat('Menunggu', r['waiting'] as num, icon: Icons.hourglass_empty, onTap: () => go('requests')), Stat('Disetujui', r['approved'] as num, icon: Icons.event_available), Stat('Ditugaskan', r['assigned'] as num, icon: Icons.badge_outlined), Stat('Sedang berjalan', r['running'] as num, icon: Icons.local_shipping_outlined, onTap: () => go('monitoring')), Stat('Selesai', r['done'] as num, icon: Icons.check_circle_outline), Stat('Gagal', r['failed'] as num, icon: Icons.error_outline, alert: true),
            Stat('Total permintaan', r['total'] as num, icon: Icons.inbox_outlined), Stat('Petugas aktif', w['active'] as num, icon: Icons.groups_outlined), Stat('Sedang bertugas', w['onDuty'] as num, icon: Icons.directions_run), Stat('Kendaraan', o['vehicles'] as num, icon: Icons.fire_truck_outlined), Stat('Laporan sampah liar', rp['total'] as num, icon: Icons.campaign_outlined, onTap: () => go('reports')), Stat('Warga terdaftar', o['citizens'] as num, icon: Icons.people_outline), if (o['completionRate'] != null) Stat('Tingkat selesai', ((o['completionRate'] as num) * 100).round(), icon: Icons.percent, format: (v) => '${v.round()}%'),
          ])), const Gap(20),
          _Split(wide, [
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const SectionTitle('Terkumpul 30 hari terakhir', top: 4), CountUp(c['kg'] as num, format: berat, style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w800, letterSpacing: -1)), Text('${((c['weighedShare'] as num) * 100).round()}% permintaan ditimbang. ${c['note']}', style: const TextStyle(color: AppColors.muted, fontSize: 13)), const Gap(8), RankBars(categoryRows(asList(c['byCategory'])), format: berat)]),
            const TrendChart(),
          ]), const Gap(8),
          _Split(wide, [const RegionChart(), const WorkerChart()]),
        ]);
      }),
    ]);
  }
}

class _Split extends StatelessWidget {
  const _Split(this.wide, this.children);
  final bool wide;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => wide ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [for (final (i, c) in children.indexed) ...[if (i > 0) const Gap(40), Expanded(child: c)]]) : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final c in children) ...[c, const Gap(16)]]);
}

class TrendChart extends ConsumerStatefulWidget {
  const TrendChart({super.key, this.range = ''});
  final String range;
  @override
  ConsumerState<TrendChart> createState() => _TrendChartState();
}

class _TrendChartState extends ConsumerState<TrendChart> {
  String _unit = 'day', _what = 'requests';
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SectionTitle('Pengangkutan dari waktu ke waktu', top: 4),
        Wrap(spacing: 8, runSpacing: 6, children: [for (final (k, t) in [('day', 'Harian'), ('week', 'Mingguan'), ('month', 'Bulanan')]) ChoiceChip(label: Text(t), selected: _unit == k, onSelected: (_) => setState(() => _unit = k)), const Gap(6), for (final (k, t) in [('requests', 'Masuk'), ('done', 'Selesai'), ('kg', 'Berat')]) ChoiceChip(label: Text(t), selected: _what == k, onSelected: (_) => setState(() => _what = k))]), const Gap(12),
        Fetch(withOrg(ref, '/analytics/pickups?unit=$_unit${widget.range}'), lines: 3, (d) { final s = asList(d); return BarChart(key: ValueKey('$_unit$_what'), unit: _what == 'kg' ? 'kg' : _what == 'done' ? 'selesai' : 'permintaan masuk', labels: [for (final x in s) _unit == 'month' ? bulan[DateTime.parse(x['at'] as String).month - 1].substring(0, 3) : tanggalPendek(x['at'] as String)], values: [for (final x in s) (x[_what] as num).toDouble()]); }),
      ]);
}

class RegionChart extends ConsumerWidget {
  const RegionChart({super.key, this.range = ''});
  final String range;
  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const SectionTitle('Permintaan per kecamatan', top: 4), Fetch(withOrg(ref, range.isEmpty ? '/analytics/regions' : '/analytics/regions?${range.substring(1)}'), lines: 3, (d) { final r = asList(d); return r.isEmpty ? const Text('Belum ada data pada rentang ini.', style: TextStyle(color: AppColors.muted)) : RankBars([for (final x in r.take(8)) (label: x['name'] as String, value: (x['requests'] as num).toDouble(), color: null)]); })]);
}

class WorkerChart extends ConsumerWidget {
  const WorkerChart({super.key, this.range = ''});
  final String range;
  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SectionTitle('Kinerja petugas', top: 4),
        Fetch(withOrg(ref, range.isEmpty ? '/analytics/workers' : '/analytics/workers?${range.substring(1)}'), lines: 3, (d) { final w = asList(d); return w.isEmpty ? const Text('Belum ada petugas.', style: TextStyle(color: AppColors.muted)) : SingleChildScrollView(scrollDirection: Axis.horizontal, child: DataTable(columnSpacing: 22, horizontalMargin: 0, headingTextStyle: const TextStyle(fontFamily: 'PlusJakartaSans', fontSize: 12.5, color: AppColors.muted, fontWeight: FontWeight.w700), columns: [for (final (t, n) in [('Petugas', false), ('Selesai', true), ('Gagal', true), ('Berat', true), ('Rata-rata', true), ('Nilai', true)]) DataColumn(label: Text(t), numeric: n)], rows: [for (final x in w.take(12)) DataRow(cells: [DataCell(Text('${x['name']}', style: const TextStyle(fontWeight: FontWeight.w600))), DataCell(Text('${x['done']}')), DataCell(Text('${x['failed']}')), DataCell(Text(berat(x['kg'] as num))), DataCell(Text(x['minutes'] == null ? '-' : '${angka(x['minutes'] as num)} mnt')), DataCell(Text(x['stars'] == null ? '-' : angka(x['stars'] as num, 1)))])])); }),
      ]);
}

/// Rentang tanggal bebas, lalu ekspor PDF atau Excel.
class AnalyticsPage extends ConsumerStatefulWidget {
  const AnalyticsPage({super.key});
  @override
  ConsumerState<AnalyticsPage> createState() => _AnalyticsPageState();
}

class _AnalyticsPageState extends ConsumerState<AnalyticsPage> {
  late DateTimeRange _r = DateTimeRange(start: DateUtils.dateOnly(DateTime.now()).subtract(const Duration(days: 29)), end: DateUtils.dateOnly(DateTime.now()));
  String get _q => '&from=${ymd(_r.start)}&to=${ymd(_r.end)}';
  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 1300, org = ref.watch(orgFilter);
    Future<void> export(String f) => saveFile(context, ref, '/analytics/export?format=$f$_q${org == null ? '' : '&orgId=$org'}', 'laporan-sampah-${ymd(_r.start)}-${ymd(_r.end)}.$f', f == 'pdf' ? mimePdf : mimeXlsx);
    return PageBody(width: 1180, children: [
      const OrgPicker(),
      Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
        OutlinedButton.icon(onPressed: () async { final r = await showDateRangePicker(context: context, firstDate: DateTime(2025), lastDate: DateTime.now(), initialDateRange: _r); if (r != null) setState(() => _r = r); }, icon: const Icon(Icons.date_range), label: Text('${tanggalPendek(ymd(_r.start))} sampai ${tanggalPendek(ymd(_r.end))} ${_r.end.year}')),
        BusyButton('Unduh PDF', () => export('pdf'), icon: Icons.picture_as_pdf_outlined), BusyButton('Unduh Excel', () => export('xlsx'), icon: Icons.table_view_outlined, outlined: true),
      ]), const Gap(20),
      _Split(wide, [TrendChart(key: ValueKey(_q), range: _q), Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const SectionTitle('Berat per kategori', top: 4), Fetch(withOrg(ref, '/analytics/waste-volume?${_q.substring(1)}'), lines: 3, (d) => RankBars(categoryRows(asList(d)), format: berat))])]), _Split(wide, [RegionChart(range: _q), WorkerChart(range: _q)]),
    ]);
  }
}
