import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart' hide Path;

import '../../core/format.dart';
import '../../core/providers.dart';
import '../../services/api.dart';
import '../../services/location.dart';
import '../../shared/map.dart';
import '../../shared/ui.dart';
import '../../theme/app_theme.dart';
import '../pickup/pickup_page.dart';

class BanksPage extends ConsumerStatefulWidget {
  const BanksPage({super.key});
  @override
  ConsumerState<BanksPage> createState() => _BanksPageState();
}

class _BanksPageState extends ConsumerState<BanksPage> {
  LatLng? _me;
  String? _why;
  @override
  void initState() {
    super.initState();
    final a = ref.read(sessionProvider).valueOrNull?.addresses.where((a) => a['lat'] != null).firstOrNull;
    if (a != null) _me = LatLng((a['lat'] as num).toDouble(), (a['lng'] as num).toDouble());
  }

  Future<void> _here() async { final p = await readLocation(); if (mounted) setState(() { _me = LatLng(p.latitude, p.longitude); _why = null; }); }
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Bank sampah'), actions: [IconButton(tooltip: 'Urutkan dari lokasi saya', icon: const Icon(Icons.my_location), onPressed: () => _here().catchError((Object e) { if (mounted) setState(() => _why = '$e'); }))]),
        body: PageBody(children: [
          if (_why != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(_why!, kind: 'warning')),
          Fetch('/banks/me/summary', compact: true, (d) { final s = asJson(d); return (s['accounts'] as List).isEmpty ? const SizedBox.shrink() : Padding(padding: const EdgeInsets.only(bottom: 18), child: Sheet(color: AppColors.dark, onTap: () => context.push('/savings'), child: Row(children: [Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('Saldo tabungan sampah', style: TextStyle(color: AppColors.mint)), Text(rupiah(s['balance'] as num), style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800)), Text('${berat(s['totalKg'] as num)} sudah disetor', style: const TextStyle(color: AppColors.mint, fontSize: 13))])), const Icon(Icons.chevron_right, color: Colors.white)]))); }),
          Fetch(_me == null ? '/banks' : '/banks?lat=${_me!.latitude}&lng=${_me!.longitude}', (d) {
            final banks = asList(d);
            if (banks.isEmpty) return const EmptyState('Belum ada bank sampah terdaftar.', icon: Icons.savings_outlined);
            LatLng at(Json b) => LatLng((b['lat'] as num).toDouble(), (b['lng'] as num).toDouble());
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              ClipRRect(borderRadius: BorderRadius.circular(18), child: SizedBox(height: 220, child: MapView(key: ValueKey(_me), fit: [for (final b in banks.take(8)) at(b), ?_me], markers: [for (final b in banks) pin(at(b), Icons.savings, AppColors.action, label: '${b['name']}', onTap: () => context.push('/bank/${b['id']}')), if (_me != null) pin(_me!, Icons.person, AppColors.info, label: 'Anda')]))), const Gap(8),
              for (final (i, b) in banks.indexed) ...[if (i > 0) const Divider(), ListTile(contentPadding: const EdgeInsets.symmetric(vertical: 4), title: Text('${b['name']}', style: const TextStyle(fontWeight: FontWeight.w700)), subtitle: Text('${b['address']}\n${b['today']} · menerima ${(b['accepts'] as List).length} jenis'), isThreeLine: true, trailing: Text(b['straightMeters'] == null ? '' : jarak(b['straightMeters'] as num), style: const TextStyle(fontWeight: FontWeight.w700)), onTap: () => context.push('/bank/${b['id']}'))],
              if (_me != null) const Padding(padding: EdgeInsets.only(top: 8), child: Text('Jarak dihitung garis lurus, bukan jarak jalan.', style: TextStyle(fontSize: 12.5, color: AppColors.muted))),
            ]);
          }),
        ]),
      );
}

class BankPage extends ConsumerWidget {
  const BankPage(this.id, {super.key});
  final String id;
  Future<void> _deposit(BuildContext context, WidgetRef ref, Json b) async {
    var item = (asList(b['accepts']).first)['itemCode'] as String;
    DateTime date = DateTime.now();
    final kg = TextEditingController();
    await openForm<void>(context, 'Ajukan setoran', StatefulBuilder(builder: (c, set) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          DropdownButtonFormField<String>(initialValue: item, decoration: const InputDecoration(labelText: 'Jenis sampah'), items: [for (final a in asList(b['accepts'])) DropdownMenuItem(value: a['itemCode'] as String, child: Text('${a['name']} (${rupiah(a['pricePerKg'] as num)}/kg)'))], onChanged: (v) => item = v!), const Gap(14),
          InfoRow(Icons.event, 'Tanggal setor', tanggal(date), onTap: () async { final d = await showDatePicker(context: c, initialDate: date, firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 30))); if (d != null) set(() => date = d); }), const Gap(8),
          Field('Perkiraan berat (kg)', kg, type: const TextInputType.numberWithOptions(decimal: true), hint: 'Opsional. Nilai rupiah dihitung dari timbangan di bank sampah.'),
          BusyButton('Ajukan', () async { final t = kg.text.trim().replaceAll(',', '.'), n = t.isEmpty ? null : double.tryParse(t); if (t.isNotEmpty && n == null) throw ApiException('Berat tidak valid'); final r = asJson(await ref.read(apiProvider).post('/banks/$id/deposits', {'itemCode': item, 'date': ymd(date), if (n != null) 'estimatedKg': n})); ref.invalidate(fetchProvider); if (c.mounted) { Navigator.pop(c); await showSuccess(context, 'Setoran diajukan', 'Bawa sampahnya pada ${tanggal(date)} dan sebutkan kode ${r['code']}.'); } }),
        ])));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
        appBar: AppBar(title: const Text('Bank sampah')),
        body: PageBody(children: [Fetch('/banks', (d) {
          final b = asList(d).where((x) => x['id'] == id).firstOrNull;
          if (b == null) return const EmptyState('Bank sampah tidak ditemukan.');
          final at = LatLng((b['lat'] as num).toDouble(), (b['lng'] as num).toDouble()), accepts = asList(b['accepts']), hours = asList(b['hours']), citizen = ref.watch(sessionProvider).valueOrNull?.role == 'CITIZEN';
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            ClipRRect(borderRadius: BorderRadius.circular(18), child: SizedBox(height: 190, child: MapView(center: at, zoom: 16, markers: [pin(at, Icons.savings, AppColors.action)]))), const Gap(16), Text('${b['name']}', style: Theme.of(context).textTheme.headlineSmall), Text('${b['address']}', style: const TextStyle(color: AppColors.muted)), const Gap(12),
            Row(children: [Expanded(child: BusyButton('Arahkan', outlined: true, icon: Icons.navigation_outlined, () => openNavigation(at.latitude, at.longitude))), if (b['phone'] != null) ...[const Gap(10), OutlinedButton(onPressed: () => call(context, '${b['phone']}'.replaceAll(RegExp(r'\D'), '').replaceFirst(RegExp('^0'), '62')), child: const Text('Telepon'))]]),
            if (b['membership'] != null) InfoRow(Icons.badge_outlined, 'Nomor nasabah', '${(b['membership'] as Map)['number']}, saldo ${rupiah((b['membership'] as Map)['balance'] as num)}'),
            const SectionTitle('Yang diterima'), if (accepts.isEmpty) const Text('Pengelola belum mengisi daftar harga.', style: TextStyle(color: AppColors.muted)), for (final a in accepts) Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Row(children: [BinIcon('${a['category']}', size: 30), const Gap(12), Expanded(child: Text('${a['name']}', style: const TextStyle(fontWeight: FontWeight.w600))), Text('${rupiah(a['pricePerKg'] as num)}/kg', style: const TextStyle(fontWeight: FontWeight.w700))])), if (accepts.isNotEmpty) Text('Harga diperbarui ${tanggalPendek(accepts.first['updatedAt'] as String?)}. Bisa berubah sewaktu-waktu.', style: const TextStyle(fontSize: 12.5, color: AppColors.muted)),
            if (hours.isNotEmpty) ...[const SectionTitle('Jam buka'), for (final h in hours) Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: Row(children: [SizedBox(width: 90, child: Text(hari[(h['day'] as int) - 1])), Text('${h['open']} sampai ${h['close']}', style: const TextStyle(fontWeight: FontWeight.w600))]))], const Gap(22),
            if (citizen && accepts.isNotEmpty) FilledButton.icon(onPressed: () => _deposit(context, ref, b), icon: const Icon(Icons.add), label: const Text('Ajukan setoran')),
          ]);
        })]),
      );
}

class SavingsPage extends ConsumerWidget {
  const SavingsPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
        appBar: AppBar(title: const Text('Tabungan sampah')),
        body: PageBody(children: [Fetch('/banks/me/summary', (d) { final s = asJson(d), deposits = asList(s['deposits']), tx = asList(s['transactions']); return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              CountUp(s['balance'] as num, format: rupiah, style: const TextStyle(fontSize: 36, fontWeight: FontWeight.w800, letterSpacing: -1)), Text('${berat(s['totalKg'] as num)} sudah disetor', style: const TextStyle(color: AppColors.muted)), for (final a in asList(s['accounts'])) InfoRow(Icons.savings_outlined, '${(a['bank'] as Map)['name']}', '${a['number']}, saldo ${rupiah(a['balance'] as num)}'),
              const SectionTitle('Setoran'), if (deposits.isEmpty) const Text('Belum ada setoran.', style: TextStyle(color: AppColors.muted)),
              for (final x in deposits) ListTile(contentPadding: EdgeInsets.zero, leading: BinIcon('${x['category']}', size: 34), title: Text('${x['item']}', style: const TextStyle(fontWeight: FontWeight.w700)), subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${x['code']} · ${tanggalPendek(x['date'] as String)}'), const Gap(4), StatusPill('${x['status']}', const {'DIAJUKAN': 'Menunggu disetor', 'DITERIMA': 'Diterima', 'DITOLAK': 'Ditolak', 'DIBATALKAN': 'Dibatalkan'}[x['status']]!)]), trailing: x['amount'] != null ? Text(rupiah(x['amount'] as num), style: const TextStyle(fontWeight: FontWeight.w800)) : x['status'] == 'DIAJUKAN' ? TextButton(onPressed: () async { try { await ref.read(apiProvider).post('/banks/deposits/${x['id']}/cancel'); ref.invalidate(fetchProvider); } catch (e) { if (context.mounted) toast(context, '$e', error: true); } }, child: const Text('Batalkan')) : null),
              const SectionTitle('Mutasi saldo'), if (tx.isEmpty) const Text('Belum ada mutasi.', style: TextStyle(color: AppColors.muted)), for (final t in tx) ListTile(contentPadding: EdgeInsets.zero, title: Text(t['kind'] == 'SETORAN' ? 'Setoran' : 'Penarikan', style: const TextStyle(fontWeight: FontWeight.w600)), subtitle: Text([waktu(t['at'] as String), t['note']].whereType<String>().join(' · ')), trailing: Text(rupiah(t['amount'] as num), style: TextStyle(fontWeight: FontWeight.w800, color: (t['amount'] as num) < 0 ? AppColors.danger : AppColors.action))),
            ]); })]),
      );
}
