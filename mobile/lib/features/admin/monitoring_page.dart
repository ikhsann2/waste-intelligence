import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart' hide Path;

import '../../core/format.dart';
import '../../core/providers.dart';
import '../../shared/map.dart';
import '../../shared/ui.dart';
import '../../theme/app_theme.dart';
import 'admin_shell.dart';
import 'requests_page.dart';

class MonitoringPage extends ConsumerStatefulWidget {
  const MonitoringPage({super.key});
  @override
  ConsumerState<MonitoringPage> createState() => _MonitoringPageState();
}

class _MonitoringPageState extends ConsumerState<MonitoringPage> {
  final _on = {'pickups', 'workers', 'reports', 'banks', 'facilities', 'demand'};
  @override
  Widget build(BuildContext context) => Fetch(withOrg(ref, '/maps/overview'), (d) {
        final m = asJson(d), live = ref.watch(liveLocationProvider);
        LatLng at(Map x) => LatLng((x['lat'] as num).toDouble(), (x['lng'] as num).toDouble());
        final workers = [for (final w in asList(m['workers'])) {...w, ...?live[w['pickupId']]}], pickups = asList(m['pickups']), reports = asList(m['reports']), banks = asList(m['banks']), fac = asList(m['facilities']), demand = asList(m['demand']), top = demand.fold<num>(1, (a, x) => (x['count'] as num) > a ? x['count'] as num : a);
        final all = [for (final l in [pickups, reports, workers, banks, fac]) for (final x in l) at(x)];
        return Stack(children: [
          Positioned.fill(child: MapView(
            key: ValueKey(all.isEmpty), fit: all, zoom: 12,
            circles: [if (_on.contains('demand')) for (final x in demand) CircleMarker(point: at(x), radius: 24 + 40 * ((x['count'] as num) / top), color: AppColors.primary.withValues(alpha: .13 + .17 * ((x['count'] as num) / top)), borderColor: AppColors.primary.withValues(alpha: .5), borderStrokeWidth: 1)],
            markers: [
              if (_on.contains('facilities')) for (final x in fac) pin(at(x), Icons.factory_outlined, AppColors.neutral, label: '${x['name']}'), if (_on.contains('banks')) for (final x in banks) pin(at(x), Icons.savings, AppColors.tech, label: '${x['name']}'),
              if (_on.contains('reports')) for (final x in reports) pin(at(x), Icons.campaign, AppColors.danger, label: '${x['code']}, ${reportName(x['kind'] as String)}', onTap: () => context.push('/report/${x['id']}')),
              if (_on.contains('pickups')) for (final x in pickups) pin(at(x), statusIcons[x['status']] ?? Icons.delete_outline, statusColors[x['status']] ?? AppColors.info, label: '${x['code']}, ${x['statusText']}', onTap: () => context.push('/pickup/${x['id']}')),
              if (_on.contains('workers')) for (final x in workers) pin(at(x), Icons.local_shipping, AppColors.text, label: '${x['name']}, ${lalu(x['at'] as String?)}', pulse: true, onTap: () => context.push('/pickup/${x['pickupId']}')),
            ],
          )),
          Positioned(left: 12, right: 12, top: 12, child: SizedBox(height: 44, child: ListView(scrollDirection: Axis.horizontal, children: [for (final (k, t, n, i) in [('pickups', 'Permintaan', pickups.length, Icons.delete_outline), ('workers', 'Petugas bertugas', workers.length, Icons.local_shipping), ('reports', 'Laporan', reports.length, Icons.campaign), ('banks', 'Bank sampah', banks.length, Icons.savings), ('facilities', 'Fasilitas', fac.length, Icons.factory_outlined), ('demand', 'Kepadatan', demand.length, Icons.blur_on)]) Padding(padding: const EdgeInsets.only(right: 8), child: FilterChip(avatar: Icon(i, size: 17), showCheckmark: false, label: Text('$t ($n)'), selected: _on.contains(k), onSelected: (v) => setState(() => v ? _on.add(k) : _on.remove(k))))]))),
          Positioned(left: 12, bottom: 12, child: Container(constraints: const BoxConstraints(maxWidth: 290), padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: Colors.white.withValues(alpha: .95), borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.line)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Wrap(spacing: 10, runSpacing: 6, children: [for (final (s, t) in [('MENUNGGU', 'Menunggu'), ('DISETUJUI', 'Disetujui'), ('MENUJU_LOKASI', 'Berjalan'), ('SELESAI', 'Selesai'), ('GAGAL', 'Gagal')]) Row(mainAxisSize: MainAxisSize.min, children: [Icon(statusIcons[s], size: 16, color: statusColors[s]), const Gap(4), Text(t, style: const TextStyle(fontSize: 12.5))])]),
            if (demand.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text('Terpadat 30 hari: ${demand.first['name']} (${demand.first['count']})', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700))), if (workers.isEmpty) const Padding(padding: EdgeInsets.only(top: 4), child: Text('Posisi petugas hanya tampil saat tugas berjalan.', style: TextStyle(fontSize: 12.5, color: AppColors.muted))),
          ]))),
        ]);
      });
}
