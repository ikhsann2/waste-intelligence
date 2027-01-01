import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../shared/logo.dart';
import '../../shared/ui.dart';
import '../../theme/app_theme.dart';
import '../assistant/assistant_page.dart';
import '../profile/profile_page.dart';
import 'ai_page.dart';
import 'bank_admin.dart';
import 'dashboard_page.dart';
import 'monitoring_page.dart';
import 'organization_pages.dart';
import 'requests_page.dart';
import 'settings_pages.dart';
import 'team_pages.dart';

typedef AdminItem = ({String id, String label, IconData icon, Widget Function() page});
final adminPage = StateProvider<String>((_) => '');

List<AdminItem> menuFor(Session me) {
  final s = me.isSuper;
  return [
    if (me.can('analytics.view')) (id: 'dashboard', label: s ? 'Ringkasan' : 'Dashboard', icon: Icons.space_dashboard_outlined, page: () => const DashboardPage()),
    if (s) (id: 'orgs', label: 'Organisasi', icon: Icons.apartment_outlined, page: () => const OrganizationsPage()),
    if (me.can('pickup.view')) (id: 'requests', label: s ? 'Operasional' : 'Permintaan', icon: Icons.inbox_outlined, page: () => const RequestsPage()),
    if (me.can('pickup.view')) (id: 'monitoring', label: 'Pemantauan peta', icon: Icons.map_outlined, page: () => const MonitoringPage()),
    if (me.can('report.view')) (id: 'reports', label: 'Laporan warga', icon: Icons.campaign_outlined, page: () => const CitizenReportsPage()),
    if (me.can('employee.manage')) (id: 'workers', label: 'Petugas', icon: Icons.badge_outlined, page: () => const WorkersPage()),
    if (me.can('vehicle.manage')) (id: 'vehicles', label: 'Kendaraan', icon: Icons.local_shipping_outlined, page: () => const VehiclesPage()),
    if (me.can('area.manage')) (id: 'areas', label: 'Wilayah', icon: Icons.layers_outlined, page: () => const AreasPage()),
    if (me.can('bank.manage')) (id: 'banks', label: 'Bank sampah', icon: Icons.savings_outlined, page: () => const BankAdminPage()),
    if (me.role == 'BANK_OPERATOR') (id: 'bank', label: 'Bank sampah saya', icon: Icons.savings_outlined, page: () => BankOperatorPage(bankId: me.bank?['id'] as String?)),
    if (me.can('ai.manage')) (id: 'ai', label: s ? 'AI Intelligence' : 'AI Analytics', icon: Icons.auto_awesome_outlined, page: () => const AiPage()),
    if (me.can('analytics.view')) (id: 'analytics', label: 'Analitik dan ekspor', icon: Icons.query_stats, page: () => const AnalyticsPage()),
    if (me.can('user.manage')) (id: 'users', label: 'Pengguna', icon: Icons.group_outlined, page: () => const UsersPage()),
    if (me.can('user.manage')) (id: 'managers', label: 'Undang pengelola', icon: Icons.person_add_alt_outlined, page: () => const InvitationsPage()),
    if (me.can('audit.view')) (id: 'audit', label: 'Catatan audit', icon: Icons.history_edu_outlined, page: () => const AuditPage()),
    if (me.can('pickup.manage') && !s) (id: 'policy', label: 'Kebijakan layanan', icon: Icons.tune, page: () => const PolicyPage()),
    if (me.can('settings.manage')) (id: 'system', label: 'Sistem dan integrasi', icon: Icons.settings_outlined, page: () => const SystemPage()),
    (id: 'assistant', label: 'Asisten', icon: Icons.forum_outlined, page: () => const AssistantPage(embedded: true)),
    (id: 'profile', label: 'Profil', icon: Icons.person_outline, page: () => const ProfilePage()),
  ];
}

class AdminShell extends ConsumerWidget {
  const AdminShell({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(sessionProvider).valueOrNull;
    if (me == null) return const SizedBox.shrink();
    ref.watch(liveProvider);
    final menu = menuFor(me), id = ref.watch(adminPage), i = menu.indexWhere((m) => m.id == id).clamp(0, menu.length - 1), at = menu[i], wide = MediaQuery.sizeOf(context).width >= 1000;
    Widget nav(BuildContext c) => _Menu(me: me, menu: menu, index: i, onPick: (v) { ref.read(adminPage.notifier).state = menu[v].id; if (!wide) Navigator.pop(c); });
    final body = OfflineBar(child: AnimatedSwitcher(duration: reduceMotion(context) ? Duration.zero : const Duration(milliseconds: 220), child: KeyedSubtree(key: ValueKey(at.id), child: at.page())));
    return PopScope(
      canPop: i == 0, onPopInvokedWithResult: (done, _) { if (!done) ref.read(adminPage.notifier).state = menu.first.id; },
      child: Scaffold(
        appBar: AppBar(automaticallyImplyLeading: !wide, title: Text(at.label), actions: [BellButton(onPressed: () => context.push('/notifications')), const Gap(8)]), drawer: wide ? null : Drawer(backgroundColor: AppColors.dark, child: Builder(builder: nav)),
        body: wide ? Row(children: [SizedBox(width: 250, child: Material(color: AppColors.dark, child: Builder(builder: nav))), Expanded(child: body)]) : body,
      ),
    );
  }
}

class _Menu extends StatelessWidget {
  const _Menu({required this.me, required this.menu, required this.index, required this.onPick});
  final Session me;
  final List<AdminItem> menu;
  final int index;
  final ValueChanged<int> onPick;
  @override
  Widget build(BuildContext context) => CustomPaint(painter: const ContourPainter(color: Color(0x12FFFFFF), seed: 2), child: SafeArea(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Padding(padding: EdgeInsets.fromLTRB(18, 16, 18, 10), child: Row(children: [Logo(size: 34, onDark: true), Gap(8), Flexible(child: FittedBox(child: Wordmark(size: 17, onDark: true)))])), Padding(padding: const EdgeInsets.fromLTRB(18, 0, 18, 12), child: Text(me.org?['name'] as String? ?? '', style: const TextStyle(color: AppColors.mint, fontSize: 13))),
        Expanded(child: ListView(padding: const EdgeInsets.symmetric(horizontal: 10), children: [for (final (i, m) in menu.indexed) Padding(padding: const EdgeInsets.only(bottom: 2), child: ListTile(dense: true, selected: i == index, selectedTileColor: Colors.white.withValues(alpha: .15), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)), leading: Icon(m.icon, color: i == index ? AppColors.light : Colors.white70, size: 21), title: Text(m.label, style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: i == index ? FontWeight.w800 : FontWeight.w600)), onTap: () => onPick(i)))])),
        Consumer(builder: (c, ref, _) => ListTile(dense: true, leading: const Icon(Icons.logout, color: Colors.white70), title: Text('Keluar (${me.name.split(' ').first})', style: const TextStyle(color: Colors.white)), onTap: () => signOut(context, ref))),
      ])));
}

/// Pilihan organisasi untuk Super Admin. Kosong berarti semua wilayah.
final orgFilter = StateProvider<String?>((_) => null);
String withOrg(WidgetRef ref, String path) { final o = ref.watch(orgFilter); return o == null ? path : '$path${path.contains('?') ? '&' : '?'}orgId=$o'; }

class OrgPicker extends ConsumerWidget {
  const OrgPicker({super.key, this.required = false});
  final bool required;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(sessionProvider).valueOrNull?.isSuper != true) return const SizedBox.shrink();
    return Fetch('/organizations?page=1', compact: true, (d) { final o = asList(d), v = ref.watch(orgFilter); return o.length < 2 && !required ? const SizedBox.shrink() : Padding(padding: const EdgeInsets.only(bottom: 14), child: DropdownButtonFormField<String?>(initialValue: o.any((x) => x['id'] == v) ? v : null, isExpanded: true, decoration: const InputDecoration(labelText: 'Organisasi', isDense: true), items: [const DropdownMenuItem(value: null, child: Text('Semua organisasi')), for (final x in o) DropdownMenuItem(value: x['id'] as String, child: Text('${x['name']}'))], onChanged: (x) => ref.read(orgFilter.notifier).state = x)); });
  }
}
