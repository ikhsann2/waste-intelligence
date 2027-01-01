import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/providers.dart';
import '../../shared/ui.dart';
import '../../theme/app_theme.dart';
import '../dashboard/citizen_shell.dart';
import '../waste_scanner/result_page.dart';

class HistoryPage extends StatelessWidget {
  const HistoryPage({super.key});
  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 3,
        child: SafeArea(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.fromLTRB(20, 16, 20, 4), child: Text('Riwayat', style: Theme.of(context).textTheme.headlineMedium)),
          const TabBar(tabs: [Tab(text: 'Penjemputan'), Tab(text: 'Laporan'), Tab(text: 'Pindai')]),
          Expanded(child: TabBarView(children: [
            PagedList('/pickups?', (p) => PickupTile(p), empty: (c, ref) => EmptyState('Belum ada penjemputan.', icon: Icons.local_shipping_outlined, action: 'Jemput sampah', onAction: () => ref.read(citizenTab.notifier).state = 2)),
            PagedList('/reports?', (r) => ListTile(contentPadding: const EdgeInsets.symmetric(vertical: 6), leading: ExcludeSemantics(child: NetPhoto((r['images'] as List).firstOrNull?['url'] as String?, size: 54)), title: Text('${r['kindText']}', style: const TextStyle(fontWeight: FontWeight.w700)), subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${r['code']} · ${waktu(r['createdAt'] as String)}', style: const TextStyle(fontSize: 13)), const Gap(5), StatusPill('${r['status']}', '${r['statusText']}')]), onTap: () => context.push('/report/${r['id']}')), empty: (c, _) => EmptyState('Belum ada laporan.', icon: Icons.campaign_outlined, action: 'Buat laporan', onAction: () => c.push('/report/new'))),
            PagedList('/waste/classifications?', (s) => ListTile(contentPadding: const EdgeInsets.symmetric(vertical: 6), leading: ExcludeSemantics(child: NetPhoto(s['imageUrl'] as String?, size: 54)), title: Text('${(s['item'] as Map?)?['name'] ?? (s['category'] as Map?)?['name'] ?? 'Belum dikenali'}', style: const TextStyle(fontWeight: FontWeight.w700)), subtitle: Text(waktu(s['createdAt'] as String), style: const TextStyle(fontSize: 13)), trailing: s['category'] == null ? null : BinIcon('${(s['category'] as Map)['code']}', size: 34), onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ResultPage(result: s)))), empty: (c, ref) => EmptyState('Belum ada hasil pindai.', icon: Icons.center_focus_strong_outlined, action: 'Scan sampah', onAction: () => ref.read(citizenTab.notifier).state = 1)),
          ])),
        ])),
      );
}

/// Daftar berhalaman dari API dengan tombol halaman.
class PagedList extends ConsumerStatefulWidget {
  const PagedList(this.path, this.tile, {super.key, this.empty, this.header, this.padding = const EdgeInsets.fromLTRB(20, 8, 20, 32), this.width = 720});
  final String path;
  final Widget Function(Json) tile;
  final Widget Function(BuildContext, WidgetRef)? empty;
  final Widget? header;
  final EdgeInsets padding;
  final double width;
  @override
  ConsumerState<PagedList> createState() => _PagedListState();
}

class _PagedListState extends ConsumerState<PagedList> {
  int _page = 1;
  @override
  void didUpdateWidget(PagedList old) {
    super.didUpdateWidget(old);
    if (old.path != widget.path) _page = 1;
  }

  @override
  Widget build(BuildContext context) => PageBody(padding: widget.padding, width: widget.width, children: [
        ?widget.header,
        Fetch('${widget.path}${widget.path.endsWith('?') ? '' : '&'}page=$_page', (d) {
          final items = itemsOf(d), pages = (d as Map)['pages'] as int;
          if (items.isEmpty) return widget.empty?.call(context, ref) ?? const EmptyState('Belum ada data.');
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final (i, x) in items.indexed) ...[if (i > 0) const Divider(), Appear(order: i, child: widget.tile(x))],
            if (pages > 1) Padding(padding: const EdgeInsets.only(top: 14), child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [IconButton(tooltip: 'Sebelumnya', onPressed: _page > 1 ? () => setState(() => _page--) : null, icon: const Icon(Icons.chevron_left)), Text('Halaman $_page dari $pages'), IconButton(tooltip: 'Berikutnya', onPressed: _page < pages ? () => setState(() => _page++) : null, icon: const Icon(Icons.chevron_right))])),
          ]);
        }),
      ]);
}

class PickupTile extends StatelessWidget {
  const PickupTile(this.p, {super.key, this.onTap, this.showName = false});
  final Json p;
  final VoidCallback? onTap;
  final bool showName;
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap ?? () => context.push('/pickup/${p['id']}'),
        child: Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          BinIcon('${(p['category'] as Map)['code']}', size: 44), const Gap(14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(showName ? '${(p['requester'] as Map)['name']}' : '${p['serviceText']}', style: const TextStyle(fontWeight: FontWeight.w700)), Text(showName ? '${p['serviceText']} · ${p['village']}, ${p['district']}' : '${p['address']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.muted, fontSize: 13.5)), const Gap(7),
            Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [StatusPill('${p['status']}', '${p['statusText']}'), Text('${p['code']}', style: const TextStyle(fontSize: 12.5, color: AppColors.muted)), if ((p['priority'] as num? ?? 0) > 0) const Icon(Icons.priority_high, size: 16, color: AppColors.danger, semanticLabel: 'Prioritas')]),
          ])),
          const Gap(8), Text(tanggalPendek((p['scheduledDate'] ?? p['preferredDate']) as String?), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
        ])),
      );
}
