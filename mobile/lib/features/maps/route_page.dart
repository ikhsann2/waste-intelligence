import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart' hide Path;

import '../../core/format.dart';
import '../../core/providers.dart';
import '../../services/location.dart';
import '../../shared/map.dart';
import '../../shared/ui.dart';
import '../../theme/app_theme.dart';

/// Peta tugas hari ini beserta urutan kunjungan yang disarankan.
class RoutePage extends ConsumerStatefulWidget {
  const RoutePage({super.key});
  @override
  ConsumerState<RoutePage> createState() => _RoutePageState();
}

class _RoutePageState extends ConsumerState<RoutePage> {
  Json? _route;
  LatLng? _me;
  Future<void> _plan() async {
    final p = await readLocation(), r = asJson(await ref.read(apiProvider).post('/maps/route', {'lat': p.latitude, 'lng': p.longitude}));
    ref.invalidate(fetchProvider);
    if (mounted) setState(() { _me = LatLng(p.latitude, p.longitude); _route = r; });
  }

  @override
  Widget build(BuildContext context) => Fetch('/pickups/tasks', (d) {
        final open = asList((d as Map)['open']), r = _route, order = {for (final s in asList(r?['stops'] ?? const [])) s['pickupId']: s};
        LatLng at(Json p) => LatLng((p['lat'] as num).toDouble(), (p['lng'] as num).toDouble());
        final pts = [for (final p in open) at(p), ?_me], line = [for (final g in (r?['geometry'] as List? ?? const [])) LatLng(((g as List)[0] as num).toDouble(), (g[1] as num).toDouble())], f = r?['facility'] as Map?;
        final sorted = [...open]..sort((a, b) => ((order[a['id']]?['sequence'] ?? 99) as int).compareTo((order[b['id']]?['sequence'] ?? 99) as int)), next = sorted.firstOrNull;
        return Stack(children: [
          Positioned.fill(child: MapView(key: ValueKey('${open.length}${r?.hashCode}'), fit: pts.isEmpty ? null : pts, lines: [if (line.length > 1) Polyline(points: line, strokeWidth: 5, color: AppColors.action, borderStrokeWidth: 2, borderColor: Colors.white)], markers: [
            for (final (i, p) in sorted.indexed) pin(at(p), Icons.delete_outline, AppColors.category[(p['category'] as Map)['code']] ?? AppColors.action, number: r == null ? null : '${i + 1}', label: '${p['address']}', onTap: () => context.push('/task/${p['id']}')), if (_me != null) pin(_me!, Icons.navigation, AppColors.text, label: 'Posisi Anda'), if (f != null) pin(LatLng((f['lat'] as num).toDouble(), (f['lng'] as num).toDouble()), Icons.factory_outlined, AppColors.neutral, label: '${f['name']}'),
          ])),
          Positioned(left: 12, right: 12, bottom: 12, child: Sheet(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            if (open.isEmpty) const Text('Tidak ada lokasi yang tersisa hari ini.', textAlign: TextAlign.center) else ...[
              Text(r == null ? '${open.length} lokasi hari ini' : '${open.length} lokasi, ${jarak(r['distance'] as num)}, sekitar ${((r['duration'] as num) / 60).round()} menit di jalan', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              if (r != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text('${r['note']}', style: const TextStyle(fontSize: 12.5, color: AppColors.muted))), if (next != null && r != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text('Pertama: ${next['address']}', style: const TextStyle(fontWeight: FontWeight.w600))), const Gap(12),
              Row(children: [Expanded(child: BusyButton(r == null ? 'Susun rute' : 'Hitung ulang', _plan, icon: Icons.route_outlined, outlined: r != null)), if (r != null && next != null) ...[const Gap(10), Expanded(child: BusyButton('Navigasi', icon: Icons.navigation_outlined, () => openNavigation(at(next).latitude, at(next).longitude)))]]),
            ],
          ]))),
        ]);
      });
}
