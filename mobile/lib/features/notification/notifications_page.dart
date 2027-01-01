import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/providers.dart';
import '../../shared/ui.dart';
import '../../theme/app_theme.dart';
import '../pickup/history_page.dart';

class NotificationsPage extends ConsumerWidget {
  const NotificationsPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final role = ref.watch(sessionProvider).valueOrNull?.role;
    void open(Json n) {
      if (n['readAt'] == null) ref.read(apiProvider).patch('/notifications/${n['id']}/read').then((_) => ref.invalidate(fetchProvider), onError: (_) {});
      final id = n['refId'];
      if (id == null) return;
      final to = switch (n['kind']) { 'TUGAS' => '/task/$id', 'PICKUP' => role == 'WORKER' ? '/task/$id' : '/pickup/$id', 'LAPORAN' => '/report/$id', 'BANK' => role == 'CITIZEN' ? '/savings' : null, _ => null };
      if (to != null) context.push(to);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Notifikasi'), actions: [TextButton(onPressed: () async { try { await ref.read(apiProvider).patch('/notifications/read-all'); ref.invalidate(fetchProvider); } catch (e) { if (context.mounted) toast(context, '$e', error: true); } }, child: const Text('Tandai dibaca'))]),
      body: PagedList('/notifications?', empty: (_, _) => const EmptyState('Belum ada notifikasi.', icon: Icons.notifications_none), (n) => ListTile(
            contentPadding: const EdgeInsets.symmetric(vertical: 4), onTap: () => open(n),
            leading: Badge(isLabelVisible: n['readAt'] == null, smallSize: 10, backgroundColor: AppColors.primary, child: Icon(switch (n['kind']) { 'TUGAS' => Icons.assignment_outlined, 'LAPORAN' => Icons.campaign_outlined, 'BANK' => Icons.savings_outlined, 'PENGUMUMAN' => Icons.info_outline, _ => Icons.local_shipping_outlined })),
            title: Text('${n['title']}', style: TextStyle(fontWeight: n['readAt'] == null ? FontWeight.w800 : FontWeight.w600)), subtitle: Text('${n['body']}\n${lalu(n['createdAt'] as String)}'), isThreeLine: true,
          )),
    );
  }
}
