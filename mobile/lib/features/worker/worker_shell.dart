import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/providers.dart';
import '../../services/location.dart';
import '../../services/outbox.dart';
import '../../shared/shell.dart';
import '../../shared/ui.dart';
import '../../theme/app_theme.dart';
import '../maps/route_page.dart';
import '../pickup/history_page.dart';
import '../profile/profile_page.dart';

final workerTab = StateProvider<int>((_) => 0);

/// Status yang tampil ke petugas: langkah terakhir di antrean bila belum diterima server.
String shownStatus(WidgetRef ref, Json p) => ref.watch(outboxProvider).where((s) => s.pickupId == p['id']).lastOrNull?.status ?? p['status'] as String;
const statusText = {'DITUGASKAN': 'Ditugaskan', 'MENUJU_LOKASI': 'Menuju lokasi', 'TIBA': 'Tiba di lokasi', 'PROSES': 'Proses pengangkutan', 'SELESAI': 'Selesai', 'GAGAL': 'Gagal', 'JADWAL_ULANG': 'Perlu penjadwalan ulang'};

class WorkerShell extends ConsumerWidget {
  const WorkerShell({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i = ref.watch(workerTab);
    ref.watch(liveProvider);
    return PopScope(
      canPop: i == 0, onPopInvokedWithResult: (done, _) { if (!done) ref.read(workerTab.notifier).state = 0; },
      child: Scaffold(
        body: OfflineBar(child: Column(children: [
          Expanded(child: switch (i) { 1 => const TasksPage(), 2 => const RoutePage(), 3 => const WorkerHistory(), 4 => const ProfilePage(), _ => const WorkerHome() }), const SyncBar(),
        ])),
        bottomNavigationBar: BottomBar(index: i, onTap: (v) => ref.read(workerTab.notifier).state = v, tabs: const [
          (icon: Icons.home_outlined, active: Icons.home, label: 'Beranda'), (icon: Icons.checklist_outlined, active: Icons.checklist, label: 'Tugas'), (icon: Icons.map_outlined, active: Icons.map, label: 'Peta'), (icon: Icons.history_outlined, active: Icons.history, label: 'Riwayat'), (icon: Icons.person_outline, active: Icons.person, label: 'Profil'),
        ]),
      ),
    );
  }
}

/// Memberi tahu apa adanya bila ada pekerjaan yang belum sampai ke server.
class SyncBar extends ConsumerWidget {
  const SyncBar({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final q = ref.watch(outboxProvider), bad = q.where((s) => s.error != null).firstOrNull;
    return AnimatedSize(duration: const Duration(milliseconds: 220), child: q.isEmpty ? const SizedBox(width: double.infinity) : Material(color: bad == null ? const Color(0xFFFFF3DC) : const Color(0xFFFCE6E4), child: Padding(padding: const EdgeInsets.fromLTRB(16, 8, 8, 8), child: Row(children: [
          Icon(bad == null ? Icons.cloud_upload_outlined : Icons.sync_problem, color: bad == null ? AppColors.warning : AppColors.danger), const Gap(12),
          Expanded(child: Text(bad == null ? '${q.length} langkah tersimpan di ponsel, menunggu sinkron' : 'Ditolak server: ${bad.error}', style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600))),
          if (bad != null) TextButton(onPressed: () async { if (await confirm(context, 'Buang langkah ini?', 'Perubahan yang ditolak akan dihapus dari ponsel, lalu status mengikuti server.', yes: 'Buang', danger: true)) await ref.read(outboxProvider.notifier).discard(bad.pickupId); }, child: const Text('Buang')),
          TextButton(onPressed: () => ref.read(outboxProvider.notifier).retry(), child: const Text('Kirim')),
        ]))));
  }
}

class WorkerHome extends ConsumerWidget {
  const WorkerHome({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(sessionProvider).valueOrNull;
    if (me == null) return const SizedBox.shrink();
    final tasks = ref.watch(fetchProvider('/pickups/tasks')).valueOrNull as Map?, open = asList(tasks?['open'] ?? const []), done = asList(tasks?['done'] ?? const []), sum = ref.watch(fetchProvider('/employees/me/summary')).valueOrNull as Map?, shift = asList(sum?['shifts'] ?? const []).where((s) => s['weekday'] == DateTime.now().weekday).firstOrNull, e = me.employee, tracking = ref.watch(trackingProvider);
    final total = open.length + done.length, next = open.firstOrNull;
    return RefreshIndicator(
      onRefresh: () async { ref.invalidate(fetchProvider); await Future<void>.delayed(const Duration(milliseconds: 500)); },
      child: ListView(padding: EdgeInsets.zero, physics: const AlwaysScrollableScrollPhysics(), children: [
        Hero1(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(me.name, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -.4)), Text([e?['employeeNo'], (e?['vehicle'] as Map?)?['name']].whereType<String>().join(' · '), style: const TextStyle(color: AppColors.mint))])), BellButton(color: Colors.white, onPressed: () => context.push('/notifications'))]), const Gap(20),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [CountUp(done.length, style: const TextStyle(fontSize: 52, height: 1, fontWeight: FontWeight.w800, letterSpacing: -2)), Expanded(child: Padding(padding: const EdgeInsets.only(bottom: 6, left: 6), child: Text('dari $total lokasi selesai hari ini', style: const TextStyle(color: AppColors.mint))))]), const Gap(12),
          ClipRRect(borderRadius: BorderRadius.circular(9), child: LinearProgressIndicator(minHeight: 9, value: total == 0 ? 0 : done.length / total, backgroundColor: Colors.white24, color: AppColors.light)), const Gap(14),
          Row(children: [const Icon(Icons.schedule, size: 18, color: AppColors.mint), const Gap(8), Expanded(child: Text(shift == null ? 'Tidak ada jadwal kerja hari ini' : 'Jadwal ${shift['start']} sampai ${shift['end']}', style: const TextStyle(color: AppColors.mint)))]),
          if (tracking != null) const Padding(padding: EdgeInsets.only(top: 8), child: Row(children: [Icon(Icons.share_location, size: 18, color: AppColors.light), Gap(8), Expanded(child: Text('Lokasi sedang dibagikan sampai tugas selesai', style: TextStyle(color: AppColors.light, fontWeight: FontWeight.w600)))])),
        ])),
        Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 720), child: Padding(padding: const EdgeInsets.fromLTRB(20, 20, 20, 32), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (tasks == null) const Skeleton(lines: 2) else if (next == null) const EmptyState('Tidak ada tugas yang tersisa hari ini.', icon: Icons.task_alt) else ...[
            Text('Berikutnya', style: Theme.of(context).textTheme.titleLarge), const Gap(10),
            Sheet(onTap: () => context.push('/task/${next['id']}'), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [BinIcon('${(next['category'] as Map)['code']}', size: 50), const Gap(14), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${next['address']}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)), Text('${next['village']} · ${next['scheduledTime']} · ${angka(next['volumeLiters'] as num)} liter', style: const TextStyle(color: AppColors.muted))]))]), const Gap(12), Align(alignment: Alignment.centerLeft, child: StatusPill(shownStatus(ref, next), statusText[shownStatus(ref, next)] ?? '')), const Gap(14),
              Row(children: [Expanded(child: BusyButton('Navigasi', outlined: true, icon: Icons.navigation_outlined, () => openNavigation((next['lat'] as num).toDouble(), (next['lng'] as num).toDouble()))), const Gap(10), Expanded(child: FilledButton(onPressed: () => context.push('/task/${next['id']}'), child: Text(shownStatus(ref, next) == 'DITUGASKAN' ? 'Mulai tugas' : 'Lanjutkan')))]),
            ])),
            if (open.length > 1) ...[SectionTitle('Setelah itu', action: 'Semua', onAction: () => ref.read(workerTab.notifier).state = 1), for (final t in open.skip(1).take(3)) TaskTile(t)],
          ],
          const Gap(12), TextButton.icon(onPressed: () => context.push('/assistant'), icon: const Icon(Icons.forum_outlined), label: const Text('Tanya asisten')),
        ])))),
      ]),
    );
  }
}

class TaskTile extends ConsumerWidget {
  const TaskTile(this.p, {super.key});
  final Json p;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = shownStatus(ref, p), waiting = ref.watch(outboxProvider).any((x) => x.pickupId == p['id']);
    return InkWell(onTap: () => context.push('/task/${p['id']}'), child: Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Row(children: [
          SizedBox(width: 48, child: Column(children: [Text('${p['scheduledTime'] ?? '-'}', style: const TextStyle(fontWeight: FontWeight.w800)), Text(tanggalPendek(p['scheduledDate'] as String?), style: const TextStyle(fontSize: 12, color: AppColors.muted))])), const Gap(12), BinIcon('${(p['category'] as Map)['code']}', size: 38), const Gap(12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${p['address']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)), Text('${p['village']} · ${angka(p['volumeLiters'] as num)} liter', style: const TextStyle(fontSize: 13, color: AppColors.muted)), const Gap(5), Wrap(spacing: 6, children: [StatusPill(s, statusText[s] ?? '${p['statusText']}'), if (waiting) const StatusPill('MENUNGGU', 'Belum tersinkron')])])), const Icon(Icons.chevron_right, color: AppColors.muted),
        ])));
  }
}

class TasksPage extends StatelessWidget {
  const TasksPage({super.key});
  @override
  Widget build(BuildContext context) => SafeArea(child: PageBody(children: [
        Text('Tugas', style: Theme.of(context).textTheme.headlineMedium),
        Fetch('/pickups/tasks', (d) { final m = d as Map, open = asList(m['open']), up = asList(m['upcoming']), done = asList(m['done']); return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (open.isEmpty && up.isEmpty && done.isEmpty) const Center(child: EmptyState('Belum ada tugas. Anda akan diberi kabar saat pengelola menugaskan.', icon: Icons.checklist)),
              for (final (t, l) in [('Perlu dikerjakan', open), ('Akan datang', up), ('Selesai hari ini', done)]) if (l.isNotEmpty) ...[SectionTitle('$t (${l.length})', top: 18), for (final p in l) TaskTile(p)],
            ]); }),
      ]));
}

class WorkerHistory extends StatelessWidget {
  const WorkerHistory({super.key});
  @override
  Widget build(BuildContext context) => SafeArea(child: PagedList('/pickups?', (p) => PickupTile(p, onTap: () => context.push('/task/${p['id']}')), header: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Riwayat kerja', style: Theme.of(context).textTheme.headlineMedium), const Gap(10),
        Fetch('/employees/me/summary', lines: 1, (d) { final s = asJson(d); return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('30 hari terakhir', style: TextStyle(color: AppColors.muted)), const Gap(6), Wrap(spacing: 26, runSpacing: 10, children: [for (final (l, v) in [('Selesai', '${s['done']}'), ('Gagal', '${s['failed']}'), ('Diangkut', berat(s['estimatedKg'] as num)), ('Rata-rata', s['averageMinutes'] == null ? '-' : '${s['averageMinutes']} menit'), ('Nilai', s['rating'] == null ? '-' : '${angka(s['rating'] as num, 1)} (${s['ratings']})')]) Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(v, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)), Text(l, style: const TextStyle(fontSize: 12.5, color: AppColors.muted))])]), const Gap(6), if ((s['weighedKg'] as num) < (s['estimatedKg'] as num)) const Text('Sebagian berat masih perkiraan karena belum ditimbang.', style: TextStyle(fontSize: 12.5, color: AppColors.muted))]); }), const Gap(8),
      ])));
}
