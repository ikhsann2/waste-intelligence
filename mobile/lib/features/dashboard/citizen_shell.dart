import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart' hide Path;

import '../../core/format.dart';
import '../../core/providers.dart';
import '../../shared/map.dart';
import '../../shared/shell.dart';
import '../../shared/ui.dart';
import '../../theme/app_theme.dart';
import '../pickup/history_page.dart';
import '../pickup/new_pickup_page.dart';
import '../profile/profile_page.dart';
import '../waste_scanner/scanner_page.dart';

final citizenTab = StateProvider<int>((_) => 0);

class CitizenShell extends ConsumerWidget {
  const CitizenShell({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i = ref.watch(citizenTab);
    ref.watch(liveProvider);
    return PopScope(
      canPop: i == 0, onPopInvokedWithResult: (done, _) { if (!done) ref.read(citizenTab.notifier).state = 0; },
      child: Scaffold(
        // Kamera dan formulir hanya hidup saat tabnya dibuka.
        body: OfflineBar(child: switch (i) { 1 => const ScannerPage(), 2 => const NewPickupPage(), 3 => const HistoryPage(), 4 => const ProfilePage(), _ => const CitizenHome() }),
        bottomNavigationBar: BottomBar(index: i, feature: 1, onTap: (v) => ref.read(citizenTab.notifier).state = v, tabs: const [
          (icon: Icons.home_outlined, active: Icons.home, label: 'Beranda'), (icon: Icons.center_focus_strong_outlined, active: Icons.center_focus_strong, label: 'Scan AI'), (icon: Icons.local_shipping_outlined, active: Icons.local_shipping, label: 'Jemput'), (icon: Icons.receipt_long_outlined, active: Icons.receipt_long, label: 'Riwayat'), (icon: Icons.person_outline, active: Icons.person, label: 'Profil'),
        ]),
      ),
    );
  }
}

class CitizenHome extends ConsumerWidget {
  const CitizenHome({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(sessionProvider).valueOrNull;
    if (me == null) return const SizedBox.shrink();
    final h = DateTime.now().hour, greet = h < 11 ? 'Selamat pagi' : h < 15 ? 'Selamat siang' : h < 19 ? 'Selamat sore' : 'Selamat malam', home = me.addresses.firstOrNull;
    final config = ref.watch(fetchProvider('/config')).valueOrNull as Map?, note = config?['announcement'] as String? ?? '';
    return RefreshIndicator(
      onRefresh: () async { ref.invalidate(fetchProvider); await Future<void>.delayed(const Duration(milliseconds: 500)); },
      child: ListView(padding: EdgeInsets.zero, physics: const AlwaysScrollableScrollPhysics(), children: [
        Hero1(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('$greet,', style: const TextStyle(color: AppColors.mint)), Text(me.name.split(' ').first, style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w800, letterSpacing: -.5)), if (home != null) Text('${home['village']}, ${home['district']}', style: const TextStyle(color: AppColors.mint, fontSize: 13))])), BellButton(color: Colors.white, onPressed: () => context.push('/notifications'))]),
          const Gap(20),
          Row(children: [
            Expanded(child: _BigAction('Scan sampah', 'Kenali jenisnya', Icons.center_focus_strong, true, () => ref.read(citizenTab.notifier).state = 1)), const Gap(12),
            Expanded(child: _BigAction('Jemput sampah', 'Atur jadwalnya', Icons.local_shipping, false, () => ref.read(citizenTab.notifier).state = 2)),
          ]),
        ])),
        Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 720), child: Padding(padding: const EdgeInsets.fromLTRB(20, 18, 20, 32), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (note.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 14), child: Notice(note)),
          Fetch('/pickups?status=TERBUKA&page=1', lines: 1, (d) { final p = itemsOf(d).firstOrNull; return p == null ? const _NoRequest() : ActiveTicket(p); }),
          const Gap(18),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [for (final (i, t, r) in [(Icons.campaign_outlined, 'Lapor', '/report/new'), (Icons.savings_outlined, 'Bank sampah', '/banks'), (Icons.menu_book_outlined, 'Panduan', '/guide'), (Icons.forum_outlined, 'Tanya AI', '/assistant')]) Expanded(child: _Shortcut(i, t, () => context.push(r)))]),
          SectionTitle('Bank sampah terdekat', action: 'Semua', onAction: () => context.push('/banks')), _NearBank(home: home),
          SectionTitle('Kenali wadahnya', action: 'Panduan', onAction: () => context.push('/guide')), const _BinGuide(),
        ])))),
      ]),
    );
  }
}

class _BigAction extends StatelessWidget {
  const _BigAction(this.title, this.sub, this.icon, this.solid, this.onTap);
  final String title, sub;
  final IconData icon;
  final bool solid;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(color: solid ? AppColors.light : Colors.white.withValues(alpha: .13), borderRadius: BorderRadius.circular(18), child: InkWell(borderRadius: BorderRadius.circular(18), onTap: onTap, child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(icon, size: 30, color: solid ? AppColors.dark : Colors.white), const Gap(18), Text(title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: solid ? AppColors.dark : Colors.white)), Text(sub, style: TextStyle(fontSize: 12.5, color: solid ? AppColors.dark : AppColors.mint))]))));
}

class _Shortcut extends StatelessWidget {
  const _Shortcut(this.icon, this.label, this.onTap);
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => InkWell(borderRadius: BorderRadius.circular(14), onTap: onTap, child: Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Column(children: [Icon(icon, size: 28, color: AppColors.action), const Gap(6), Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600))])));
}

class _NoRequest extends ConsumerWidget {
  const _NoRequest();
  @override
  Widget build(BuildContext context, WidgetRef ref) => Row(children: [const BinIcon('RESIDU', size: 52), const Gap(14), const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Belum ada penjemputan berjalan', style: TextStyle(fontWeight: FontWeight.w700)), Text('Permintaan Anda akan tampil di sini.', style: TextStyle(color: AppColors.muted, fontSize: 13.5))])), IconButton(tooltip: 'Jemput sampah', onPressed: () => ref.read(citizenTab.notifier).state = 2, icon: const Icon(Icons.add_circle, color: AppColors.action, size: 32))]);
}

/// Karcis permintaan yang sedang berjalan, dengan tepi sobekan.
class ActiveTicket extends StatelessWidget {
  const ActiveTicket(this.p, {super.key});
  final Json p;
  @override
  Widget build(BuildContext context) => Semantics(button: true, child: GestureDetector(onTap: () => context.push('/pickup/${p['id']}'), child: CustomPaint(
        painter: _TicketPaint(),
        child: Padding(padding: const EdgeInsets.fromLTRB(20, 18, 20, 18), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [BinIcon('${(p['category'] as Map)['code']}', size: 40), const Gap(12), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${p['statusText']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16.5)), Text('${p['serviceText']} · ${p['code']}', style: const TextStyle(color: AppColors.muted, fontSize: 13))])), const Icon(Icons.chevron_right, color: AppColors.muted)]),
          const Gap(16), PickupProgress('${p['status']}'), const Gap(18),
          Row(children: [const Icon(Icons.event, size: 18, color: AppColors.action), const Gap(8), Expanded(child: Text(p['scheduledDate'] != null ? '${tanggalIso(p['scheduledDate'] as String)}, ${p['scheduledTime']}' : 'Diminta ${tanggalIso(p['preferredDate'] as String)}, ${p['preferredTime']}', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)))]),
        ])),
      )));
}

class _TicketPaint extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final y = s.height - 54, body = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & s, const Radius.circular(18))), holes = Path()..addOval(Rect.fromCircle(center: Offset(0, y), radius: 9))..addOval(Rect.fromCircle(center: Offset(s.width, y), radius: 9)), p = Path.combine(PathOperation.difference, body, holes);
    canvas
      ..drawPath(p, Paint()..color = Colors.white)
      ..drawPath(p, Paint()..color = const Color(0xFFC9DED0)..style = PaintingStyle.stroke..strokeWidth = 1.2);
    for (var x = 18.0; x < s.width - 18; x += 9) {
      canvas.drawLine(Offset(x, y), Offset(x + 4, y), Paint()..color = const Color(0xFFC9DED0)..strokeWidth = 1.2);
    }
  }

  @override
  bool shouldRepaint(_TicketPaint o) => false;
}

class _NearBank extends StatelessWidget {
  const _NearBank({this.home});
  final Json? home;
  @override
  Widget build(BuildContext context) => Fetch(home?['lat'] == null ? '/banks' : '/banks?lat=${home!['lat']}&lng=${home!['lng']}', lines: 1, (d) {
        final banks = asList(d), b = banks.firstOrNull;
        if (b == null) return const Text('Belum ada bank sampah terdaftar di wilayah ini.', style: TextStyle(color: AppColors.muted));
        final at = LatLng((b['lat'] as num).toDouble(), (b['lng'] as num).toDouble()), me = home?['lat'] == null ? null : LatLng((home!['lat'] as num).toDouble(), (home!['lng'] as num).toDouble());
        return Sheet(padding: EdgeInsets.zero, onTap: () => context.push('/bank/${b['id']}'), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(height: 140, child: IgnorePointer(child: MapView(interactive: false, fit: me == null ? [at] : [at, me], markers: [pin(at, Icons.savings, AppColors.action), if (me != null) pin(me, Icons.home, AppColors.info)]))),
          Padding(padding: const EdgeInsets.all(16), child: Row(children: [Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${b['name']}', style: const TextStyle(fontWeight: FontWeight.w700)), Text('${b['today']}', style: const TextStyle(color: AppColors.muted, fontSize: 13.5))])), if (b['straightMeters'] != null) Text(jarak(b['straightMeters'] as num), style: const TextStyle(fontWeight: FontWeight.w700))])),
        ]));
      });
}

class _BinGuide extends StatefulWidget {
  const _BinGuide();
  @override
  State<_BinGuide> createState() => _BinGuideState();
}

class _BinGuideState extends State<_BinGuide> {
  int _i = 0;
  static const _b = [('ORGANIK', 'Organik', 'Sisa makanan, sayur, buah, daun, dan ranting.'), ('ANORGANIK', 'Anorganik', 'Botol, kertas, kardus, kaleng, dan kaca yang sudah bersih.'), ('RESIDU', 'Residu', 'Tisu kotor, popok, dan styrofoam.'), ('B3', 'B3', 'Baterai, lampu, elektronik, dan obat. Jangan dicampur dengan sampah lain.')];
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [for (final (i, b) in _b.indexed) Expanded(child: Semantics(button: true, selected: i == _i, label: b.$2, child: InkWell(borderRadius: BorderRadius.circular(14), onTap: () => setState(() => _i = i), child: Padding(padding: const EdgeInsets.all(8), child: Column(children: [BinIcon(b.$1, size: 56, open: i == _i), const Gap(6), Text(b.$2, textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, fontWeight: i == _i ? FontWeight.w800 : FontWeight.w600))])))))]),
        const Gap(8), AnimatedSwitcher(duration: const Duration(milliseconds: 220), child: Text(_b[_i].$3, key: ValueKey(_i), style: const TextStyle(height: 1.5))),
      ]);
}
