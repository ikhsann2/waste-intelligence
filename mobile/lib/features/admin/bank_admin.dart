import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart' hide Path;

import '../../core/format.dart';
import '../../core/providers.dart';
import '../../services/api.dart';
import '../../shared/charts.dart';
import '../../shared/map.dart';
import '../../shared/ui.dart';
import '../../theme/app_theme.dart';
import '../pickup/history_page.dart';
import 'admin_shell.dart';
import 'team_pages.dart';

class BankAdminPage extends ConsumerWidget {
  const BankAdminPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => PageBody(width: 900, children: [
        const OrgPicker(), Align(alignment: Alignment.centerRight, child: FilledButton.icon(onPressed: () => openForm<void>(context, 'Bank sampah baru', const _BankForm()), icon: const Icon(Icons.add), label: const Text('Tambah bank sampah'))),
        Fetch('/banks', (d) { final l = asList(d); return l.isEmpty ? const EmptyState('Belum ada bank sampah.', icon: Icons.savings_outlined) : Column(children: [for (final (i, b) in l.indexed) ...[if (i > 0) const Divider(), ListTile(contentPadding: const EdgeInsets.symmetric(vertical: 6), leading: const Icon(Icons.savings_outlined, size: 30), title: Text('${b['name']}', style: const TextStyle(fontWeight: FontWeight.w700)), subtitle: Text('${b['address']}\n${(b['accepts'] as List).length} jenis diterima · ${b['today']}'), isThreeLine: true, trailing: const Icon(Icons.chevron_right), onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => Scaffold(appBar: AppBar(title: Text('${b['name']}'), actions: [IconButton(tooltip: 'Ubah data', icon: const Icon(Icons.edit_outlined), onPressed: () => openForm<void>(context, 'Ubah bank sampah', _BankForm(bank: b)))]), body: BankOperatorPage(bankId: b['id'] as String)))))]]); }),
      ]);
}

class _BankForm extends ConsumerStatefulWidget {
  const _BankForm({this.bank});
  final Json? bank;
  @override
  ConsumerState<_BankForm> createState() => _BankFormState();
}

class _BankFormState extends ConsumerState<_BankForm> {
  final _form = GlobalKey<FormState>();
  late final b = widget.bank, _name = TextEditingController(text: b?['name'] as String? ?? ''), _addr = TextEditingController(text: b?['address'] as String? ?? ''), _phone = TextEditingController(text: b?['phone'] as String? ?? '');
  late final _days = {if (b == null) for (var i = 1; i <= 6; i++) i else for (final h in b!['hours'] as List) (h as Map)['day'] as int};
  late final _open = TextEditingController(text: (b?['hours'] as List?)?.firstOrNull?['open'] as String? ?? '08:00'), _close = TextEditingController(text: (b?['hours'] as List?)?.firstOrNull?['close'] as String? ?? '15:00');
  LatLng? _at;
  @override
  void dispose() {
    for (final c in [_name, _addr, _phone, _open, _close]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _time(String v) => RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(v) ? null : 'Format 08:00';
  @override
  Widget build(BuildContext context) => Form(key: _form, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (b == null) ...[LocationField(value: _at, onChanged: (p) => setState(() => _at = p)), const Gap(14)], Field('Nama', _name, validator: minLength(3, 'Wajib diisi')), Field('Alamat', _addr, lines: 2, validator: minLength(5, 'Wajib diisi')), Field('Telepon', _phone, type: TextInputType.phone),
        const Text('Hari buka', style: TextStyle(fontWeight: FontWeight.w700)), const Gap(8), Wrap(spacing: 6, runSpacing: 6, children: [for (var i = 1; i <= 7; i++) FilterChip(label: Text(hari[i - 1].substring(0, 3)), selected: _days.contains(i), onSelected: (v) => setState(() => v ? _days.add(i) : _days.remove(i)))]), const Gap(14), Row(children: [Expanded(child: Field('Buka', _open, validator: _time)), const Gap(12), Expanded(child: Field('Tutup', _close, validator: _time))]),
        BusyButton('Simpan', () async { if (!_form.currentState!.validate()) return; if (b == null && _at == null) throw ApiException('Tentukan titik di peta'); final api = ref.read(apiProvider), x = {'name': _name.text.trim(), 'address': _addr.text.trim(), if (_phone.text.trim().isNotEmpty) 'phone': _phone.text.trim(), 'hours': [for (final d in _days.toList()..sort()) {'day': d, 'open': _open.text.trim(), 'close': _close.text.trim()}]}; b == null ? await api.post('/banks', {...x, 'lat': _at!.latitude, 'lng': _at!.longitude, 'orgId': targetOrg(ref)}) : await api.patch('/banks/${b!['id']}', x); ref.invalidate(fetchProvider); if (context.mounted) Navigator.pop(context); }),
        if (b != null) Padding(padding: const EdgeInsets.only(top: 10), child: BusyButton('Hapus bank sampah', outlined: true, danger: true, () async { if (!await confirm(context, 'Hapus ${b!['name']}?', 'Hanya bisa bila semua saldo nasabah sudah ditarik.', yes: 'Hapus', danger: true)) return; await ref.read(apiProvider).delete('/banks/${b!['id']}'); ref.invalidate(fetchProvider); if (context.mounted) Navigator.of(context)..pop()..pop(); })),
      ]));
}

/// Meja kerja pengelola bank sampah: timbang setoran, nasabah, harga, dan laporan.
class BankOperatorPage extends ConsumerWidget {
  const BankOperatorPage({super.key, this.bankId});
  final String? bankId;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = bankId;
    if (id == null) return const EmptyState('Akun ini belum terhubung ke bank sampah. Hubungi pengelola.');
    return DefaultTabController(length: 4, child: Column(children: [
      const TabBar(isScrollable: true, tabs: [Tab(text: 'Setoran'), Tab(text: 'Nasabah'), Tab(text: 'Harga'), Tab(text: 'Laporan')]),
      Expanded(child: TabBarView(children: [_Deposits(id), _Customers(id), _Prices(id), _BankReport(id)])),
    ]));
  }
}

class _Deposits extends ConsumerWidget {
  const _Deposits(this.id);
  final String id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Future<void> weigh(Json d) => openForm<void>(context, 'Timbang setoran', _Weigh(d));
    return PagedList('/banks/deposits?bankId=$id', width: 900, header: Align(alignment: Alignment.centerLeft, child: FilledButton.icon(onPressed: () => openForm<void>(context, 'Setoran langsung', _WalkIn(id)), icon: const Icon(Icons.add), label: const Text('Setoran langsung'))), empty: (_, _) => const EmptyState('Belum ada setoran.', icon: Icons.scale_outlined), (d) => ListTile(
          contentPadding: const EdgeInsets.symmetric(vertical: 6), leading: BinIcon('${d['category']}', size: 38), title: Text('${(d['customer'] as Map)['name']}', style: const TextStyle(fontWeight: FontWeight.w700)), subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${d['item']} · ${d['code']} · ${tanggalPendek(d['date'] as String)}'), const Gap(5), StatusPill('${d['status']}', const {'DIAJUKAN': 'Menunggu ditimbang', 'DITERIMA': 'Diterima', 'DITOLAK': 'Ditolak', 'DIBATALKAN': 'Dibatalkan'}[d['status']]!)]),
          trailing: d['status'] == 'DIAJUKAN' ? FilledButton(style: FilledButton.styleFrom(minimumSize: const Size(0, 42)), onPressed: () => weigh(d), child: const Text('Timbang')) : d['amount'] == null ? null : Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [Text(rupiah(d['amount'] as num), style: const TextStyle(fontWeight: FontWeight.w800)), Text(berat(d['actualKg'] as num), style: const TextStyle(fontSize: 13))]),
        ));
  }
}

double _kg(TextEditingController c) { final v = double.tryParse(c.text.trim().replaceAll(',', '.')); if (v == null || v <= 0) throw ApiException('Isi berat dari timbangan'); return v; }

class _Weigh extends ConsumerStatefulWidget {
  const _Weigh(this.d);
  final Json d;
  @override
  ConsumerState<_Weigh> createState() => _WeighState();
}

class _WeighState extends ConsumerState<_Weigh> {
  final _w = TextEditingController();
  @override
  void dispose() {
    _w.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        InfoRow(Icons.person_outline, 'Nasabah', '${(widget.d['customer'] as Map)['name']} (${(widget.d['customer'] as Map)['number']})'), InfoRow(Icons.recycling, 'Jenis', '${widget.d['item']}'), const Gap(10), Field('Berat timbangan (kg)', _w, type: const TextInputType.numberWithOptions(decimal: true), hint: 'Rupiah dihitung dari angka ini dan harga yang berlaku'),
        BusyButton('Terima setoran', () async { final r = asJson(await ref.read(apiProvider).post('/banks/deposits/${widget.d['id']}/accept', {'actualKg': _kg(_w)})); ref.invalidate(fetchProvider); if (context.mounted) { Navigator.pop(context); toast(context, '${rupiah(r['amount'] as num)} masuk ke saldo nasabah'); } }), const Gap(10),
        BusyButton('Tolak', outlined: true, danger: true, () async { final n = await askText(context, 'Tolak setoran', 'Alasan'); if (n == null) return; await ref.read(apiProvider).post('/banks/deposits/${widget.d['id']}/reject', {'note': n}); ref.invalidate(fetchProvider); if (context.mounted) Navigator.pop(context); }),
      ]);
}

class _WalkIn extends ConsumerStatefulWidget {
  const _WalkIn(this.bank);
  final String bank;
  @override
  ConsumerState<_WalkIn> createState() => _WalkInState();
}

class _WalkInState extends ConsumerState<_WalkIn> {
  final _no = TextEditingController(), _w = TextEditingController();
  String? _item;
  @override
  void dispose() {
    _no.dispose();
    _w.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Field('Nomor nasabah', _no, hint: 'Warga melihatnya di menu Bank sampah', capital: TextCapitalization.characters), Fetch('/banks', lines: 1, (d) { final a = asList(asList(d).where((b) => b['id'] == widget.bank).firstOrNull?['accepts'] ?? const []); return DropdownButtonFormField<String>(initialValue: _item, isExpanded: true, decoration: const InputDecoration(labelText: 'Jenis sampah'), items: [for (final x in a) DropdownMenuItem(value: x['itemCode'] as String, child: Text('${x['name']} (${rupiah(x['pricePerKg'] as num)}/kg)'))], onChanged: (v) => _item = v); }), const Gap(14), Field('Berat timbangan (kg)', _w, type: const TextInputType.numberWithOptions(decimal: true)),
        BusyButton('Simpan setoran', () async { if (_item == null) throw ApiException('Pilih jenis sampah'); final r = asJson(await ref.read(apiProvider).post('/banks/${widget.bank}/walk-in', {'customerNumber': _no.text.trim(), 'itemCode': _item, 'actualKg': _kg(_w)})); ref.invalidate(fetchProvider); if (context.mounted) { Navigator.pop(context); toast(context, '${rupiah(r['amount'] as num)} masuk ke saldo nasabah'); } }),
      ]);
}

class _Customers extends ConsumerWidget {
  const _Customers(this.id);
  final String id;
  Future<void> _withdraw(BuildContext context, WidgetRef ref, Json c) async {
    final a = TextEditingController();
    await openForm<void>(context, 'Tarik saldo', Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [InfoRow(Icons.person_outline, 'Nasabah', '${c['name']} (${c['number']})'), InfoRow(Icons.savings_outlined, 'Saldo', rupiah(c['balance'] as num)), const Gap(10), Field('Jumlah ditarik (Rp)', a, type: TextInputType.number, hint: 'Serahkan uang tunainya setelah tercatat'), Builder(builder: (f) => BusyButton('Catat penarikan', () async { final n = int.tryParse(a.text.replaceAll(RegExp(r'\D'), '')); if (n == null) throw ApiException('Isi jumlahnya'); await ref.read(apiProvider).post('/banks/$id/withdraw', {'customerNumber': c['number'], 'amount': n}); ref.invalidate(fetchProvider); if (f.mounted) { Navigator.pop(f); toast(context, 'Penarikan tercatat'); } }))]));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => PageBody(width: 900, children: [Fetch('/banks/$id/customers?page=1', (d) { final l = asList(d); return l.isEmpty ? const EmptyState('Belum ada nasabah. Warga menjadi nasabah saat mengajukan setoran pertama.', icon: Icons.group_outlined) : Column(children: [for (final c in l) ListTile(contentPadding: EdgeInsets.zero, leading: Avatar(c['name'] as String, null), title: Text('${c['name']}', style: const TextStyle(fontWeight: FontWeight.w700)), subtitle: Text('${c['number']} · ${c['deposits']} setoran'), trailing: TextButton(onPressed: (c['balance'] as num) > 0 ? () => _withdraw(context, ref, c) : null, child: Text(rupiah(c['balance'] as num))))]); })]);
}

class _Prices extends ConsumerWidget {
  const _Prices(this.id);
  final String id;
  @override
  Widget build(BuildContext context, WidgetRef ref) => PageBody(width: 900, children: [Fetch('/banks', (bd) => Fetch('/waste/categories', (d) {
        final now = {for (final a in asList(asList(bd).where((b) => b['id'] == id).firstOrNull?['accepts'] ?? const [])) a['itemCode']: a['pricePerKg'] as num};
        Future<void> set(Json i, bool active, [num? price]) async { try { await ref.read(apiProvider).put('/banks/$id/prices', {'itemCode': i['code'], 'pricePerKg': price ?? now[i['code']] ?? 0, 'active': active}); ref.invalidate(fetchProvider); } catch (e) { if (context.mounted) toast(context, '$e', error: true); } }
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Nyalakan jenis yang diterima, lalu isi harga beli per kilogram.', style: TextStyle(color: AppColors.muted)), const Gap(8),
          for (final c in asList((d as Map)['categories'])) if (c['code'] != 'B3') for (final i in asList(c['items'])) ListTile(contentPadding: EdgeInsets.zero, leading: BinIcon(c['code'] as String, size: 32), title: Text('${i['name']}'), subtitle: now.containsKey(i['code']) ? Text('${rupiah(now[i['code']]!)}/kg', style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.action)) : null, onTap: () async { final t = await askText(context, '${i['name']}', 'Harga per kg (Rp)', yes: 'Simpan', required: false), n = int.tryParse((t ?? '').replaceAll(RegExp(r'\D'), '')); if (n != null) await set(i, true, n); }, trailing: Switch(value: now.containsKey(i['code']), onChanged: (v) => set(i, v))),
        ]);
      }))]);
}

class _BankReport extends StatelessWidget {
  const _BankReport(this.id);
  final String id;
  @override
  Widget build(BuildContext context) => PageBody(width: 900, children: [Fetch('/banks/$id/report', (d) { final r = asJson(d), items = asList(r['items']), tx = asList(r['transactions']); return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Sheet(child: StatGrid([Stat('Nasabah', r['customers'] as num), Stat('Terkumpul', r['totalKg'] as num, format: berat), Stat('Dibayarkan', r['totalAmount'] as num, format: rupiah), Stat('Saldo nasabah', r['balance'] as num, format: rupiah)])), const SectionTitle('Berat per jenis'), if (items.isEmpty) const Text('Belum ada setoran yang ditimbang.', style: TextStyle(color: AppColors.muted)) else RankBars([for (final i in items) (label: '${i['item']}', value: (i['kg'] as num).toDouble(), color: null)], format: berat),
            const SectionTitle('Transaksi terakhir'), for (final t in tx.take(50)) ListTile(contentPadding: EdgeInsets.zero, title: Text('${t['customer']}', style: const TextStyle(fontWeight: FontWeight.w600)), subtitle: Text([t['kind'] == 'SETORAN' ? 'Setoran' : 'Penarikan', t['note'], waktu(t['at'] as String)].whereType<String>().join(' · ')), trailing: Text(rupiah(t['amount'] as num), style: const TextStyle(fontWeight: FontWeight.w800))),
          ]); })]);
}
