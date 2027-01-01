import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/providers.dart';
import '../../shared/ui.dart';
import '../../theme/app_theme.dart';
import '../pickup/history_page.dart';
import '../reports/report_pages.dart';
import 'admin_shell.dart';

class FilterBar extends StatelessWidget {
  const FilterBar({super.key, required this.options, required this.value, required this.onChanged, this.search, this.hint = 'Cari'});
  final Map<String, String> options;
  final String value, hint;
  final ValueChanged<String> onChanged;
  final ValueChanged<String>? search;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (search != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: TextField(textInputAction: TextInputAction.search, onSubmitted: search, onChanged: (v) { if (v.isEmpty) search!(''); }, decoration: InputDecoration(hintText: hint, prefixIcon: const Icon(Icons.search), isDense: true))),
        SizedBox(height: 42, child: ListView(scrollDirection: Axis.horizontal, children: [for (final o in options.entries) Padding(padding: const EdgeInsets.only(right: 8), child: ChoiceChip(label: Text(o.value), selected: value == o.key, onSelected: (_) => onChanged(o.key)))])), const Gap(6),
      ]);
}

class RequestsPage extends ConsumerStatefulWidget {
  const RequestsPage({super.key});
  @override
  ConsumerState<RequestsPage> createState() => _RequestsPageState();
}

class _RequestsPageState extends ConsumerState<RequestsPage> {
  String _s = 'MENUNGGU', _q = '';
  @override
  Widget build(BuildContext context) => PagedList(
        withOrg(ref, '/pickups?${_s.isEmpty ? '' : 'status=$_s&'}${_q.isEmpty ? '' : 'q=${Uri.encodeQueryComponent(_q)}&'}'.replaceFirst(RegExp(r'&$'), '')), (p) => PickupTile(p, showName: true), width: 900,
        empty: (_, _) => EmptyState(_s == 'MENUNGGU' ? 'Tidak ada permintaan yang menunggu. Semua sudah diputuskan.' : 'Tidak ada permintaan di sini.', icon: Icons.inbox_outlined),
        header: Column(children: [const OrgPicker(), FilterBar(hint: 'Cari kode, nama, atau alamat', search: (v) => setState(() => _q = v.trim()), value: _s, onChanged: (v) => setState(() => _s = v), options: const {'MENUNGGU': 'Menunggu', 'DISETUJUI': 'Disetujui', 'DITUGASKAN': 'Ditugaskan', 'BERJALAN': 'Berjalan', 'JADWAL_ULANG': 'Jadwal ulang', 'GAGAL': 'Gagal', 'SELESAI': 'Selesai', '': 'Semua'})]),
      );
}

class CitizenReportsPage extends ConsumerStatefulWidget {
  const CitizenReportsPage({super.key});
  @override
  ConsumerState<CitizenReportsPage> createState() => _CitizenReportsPageState();
}

class _CitizenReportsPageState extends ConsumerState<CitizenReportsPage> {
  String _s = 'BARU', _q = '';
  @override
  Widget build(BuildContext context) => PagedList(
        withOrg(ref, '/reports?${_s.isEmpty ? '' : 'status=$_s&'}${_q.isEmpty ? '' : 'q=${Uri.encodeQueryComponent(_q)}&'}'.replaceFirst(RegExp(r'&$'), '')), width: 900,
        (r) => InkWell(onTap: () => context.push('/report/${r['id']}'), child: Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [NetPhoto((r['images'] as List).firstOrNull?['url'] as String?, size: 74), const Gap(14), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${r['kindText']}', style: const TextStyle(fontWeight: FontWeight.w700)), Text('${r['description']}', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, color: AppColors.muted)), const Gap(6), Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [StatusPill('${r['status']}', '${r['statusText']}'), Text('${r['village']} · ${lalu(r['createdAt'] as String)}', style: const TextStyle(fontSize: 12.5, color: AppColors.muted))])]))]))),
        empty: (_, _) => const EmptyState('Tidak ada laporan di sini.', icon: Icons.campaign_outlined),
        header: Column(children: [const OrgPicker(), FilterBar(hint: 'Cari kode atau isi laporan', search: (v) => setState(() => _q = v.trim()), value: _s, onChanged: (v) => setState(() => _s = v), options: const {'BARU': 'Perlu verifikasi', 'TERVERIFIKASI': 'Terverifikasi', 'DITUGASKAN': 'Ditugaskan', 'DITANGANI': 'Ditangani', 'SELESAI': 'Selesai', 'DITOLAK': 'Ditolak', '': 'Semua'})]),
      );
}

/// Dipakai layar lain untuk menamai jenis laporan.
String reportName(String kind) => reportKinds[kind]?.$1 ?? kind;
