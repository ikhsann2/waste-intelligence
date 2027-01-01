import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/providers.dart';
import '../../services/api.dart';
import '../../shared/ui.dart';
import '../../theme/app_theme.dart';
import 'admin_shell.dart';
import 'requests_page.dart';

const categoryNames = {'ORGANIK': 'Organik', 'ANORGANIK': 'Anorganik', 'RESIDU': 'Residu', 'B3': 'B3'};

/// Menampilkan kode atau kata sandi sekali, dengan tombol salin.
Future<void> showSecret(BuildContext context, String title, String body, String secret) => showDialog<void>(context: context, barrierDismissible: false, builder: (c) => AlertDialog(title: Text(title), content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [Text(body), const Gap(14), Container(padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: AppColors.mint, borderRadius: BorderRadius.circular(12)), child: SelectableText(secret, textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: 1.5))), const Gap(10), const Text('Hanya ditampilkan sekali. Salin sebelum menutup.', style: TextStyle(fontSize: 13, color: AppColors.muted))]), actions: [TextButton.icon(onPressed: () { Clipboard.setData(ClipboardData(text: secret)); toast(context, 'Tersalin'); }, icon: const Icon(Icons.copy), label: const Text('Salin')), FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Sudah disimpan'))]));

/// Organisasi tujuan data baru: pilihan Super Admin, atau milik pengelola sendiri.
String? targetOrg(WidgetRef ref) => ref.read(orgFilter) ?? ref.read(sessionProvider).valueOrNull?.org?['id'] as String?;

class WorkersPage extends ConsumerStatefulWidget {
  const WorkersPage({super.key});
  @override
  ConsumerState<WorkersPage> createState() => _WorkersPageState();
}

class _WorkersPageState extends ConsumerState<WorkersPage> {
  String _q = '';
  @override
  Widget build(BuildContext context) => PageBody(width: 900, children: [
        const OrgPicker(), Row(children: [Expanded(child: TextField(onSubmitted: (v) => setState(() => _q = v.trim()), decoration: const InputDecoration(hintText: 'Cari nama atau ID', prefixIcon: Icon(Icons.search), isDense: true))), const Gap(10), FilledButton.icon(onPressed: () => openForm<void>(context, 'Petugas baru', const EmployeeForm()), icon: const Icon(Icons.add), label: const Text('Tambah'))]), const Gap(8),
        Fetch(withOrg(ref, '/employees?page=1${_q.isEmpty ? '' : '&q=${Uri.encodeQueryComponent(_q)}'}'), (d) { final l = asList(d); return l.isEmpty ? const EmptyState('Belum ada petugas. Tambahkan petugas supaya permintaan bisa ditugaskan.', icon: Icons.badge_outlined) : Column(children: [
              for (final (i, e) in l.indexed) ...[if (i > 0) const Divider(), ListTile(
                contentPadding: const EdgeInsets.symmetric(vertical: 6), onTap: () => openForm<void>(context, '${e['fullName']}', EmployeeForm(employee: e)), leading: Avatar(e['fullName'] as String, e['photoUrl'] as String?),
                title: Row(children: [Flexible(child: Text('${e['fullName']}', style: const TextStyle(fontWeight: FontWeight.w700))), const Gap(8), if (e['active'] != true) const StatusPill('DIBATALKAN', 'Nonaktif') else if (e['onDuty'] == true) const StatusPill('PROSES', 'Bertugas')]),
                subtitle: Text('${e['employeeNo']} · ${e['position']}\n${(e['vehicle'] as Map?)?['name'] ?? 'Tanpa kendaraan'} · hari ini ${(e['today'] as Map)['done']}/${(e['today'] as Map)['total']}'), isThreeLine: true, trailing: e['rating'] == null ? null : Row(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.star_rounded, color: Color(0xFFE09B00), size: 19), Text(angka(e['rating'] as num, 1), style: const TextStyle(fontWeight: FontWeight.w700))]),
              )],
            ]); }),
        const SectionTitle('Kendala dari lapangan'), Fetch(withOrg(ref, '/employees/issues'), compact: true, (d) { final l = asList(d); return l.isEmpty ? const Text('Tidak ada kendala yang dilaporkan.', style: TextStyle(color: AppColors.muted)) : Column(children: [for (final x in l.take(10)) ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.report_problem_outlined, color: AppColors.warning), title: Text('${x['note']}'), subtitle: Text('${x['worker']} · ${lalu(x['at'] as String)}'))]); }),
      ]);
}

class EmployeeForm extends ConsumerStatefulWidget {
  const EmployeeForm({super.key, this.employee});
  final Json? employee;
  @override
  ConsumerState<EmployeeForm> createState() => _EmployeeFormState();
}

class _EmployeeFormState extends ConsumerState<EmployeeForm> {
  final _form = GlobalKey<FormState>();
  late final e = widget.employee;
  late final _name = TextEditingController(text: e?['fullName'] as String? ?? ''), _no = TextEditingController(), _phone = TextEditingController(text: e?['phone'] as String? ?? ''), _email = TextEditingController(text: e?['email'] as String? ?? ''), _pos = TextEditingController(text: e?['position'] as String? ?? 'Petugas pengangkut'), _cap = TextEditingController(text: '${e?['dailyCapacity'] ?? 20}');
  late final _cats = {for (final c in e?['categories'] as List? ?? const []) c as String}, _areas = {for (final c in e?['districts'] as List? ?? const []) c as String};
  late final _days = {if (e == null) for (var i = 1; i <= 6; i++) i else for (final s in e!['shifts'] as List) (s as Map)['weekday'] as int};
  late String _start = (e?['shifts'] as List?)?.firstOrNull?['start'] as String? ?? '07:00', _end = (e?['shifts'] as List?)?.firstOrNull?['end'] as String? ?? '16:00';
  late String? _vehicle = (e?['vehicle'] as Map?)?['id'] as String?;
  @override
  void dispose() {
    for (final c in [_name, _no, _phone, _email, _pos, _cap]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final api = ref.read(apiProvider), common = {'position': _pos.text.trim(), 'dailyCapacity': int.parse(_cap.text.trim()), 'categories': _cats.toList(), 'districts': _areas.toList(), 'shifts': [for (final d in _days) {'weekday': d, 'start': _start, 'end': _end}], 'vehicleId': _vehicle};
    if (e == null) {
      final r = asJson(await api.post('/employees', {...common, 'fullName': _name.text.trim(), if (_no.text.trim().isNotEmpty) 'employeeNo': _no.text.trim(), 'phone': _phone.text.trim(), 'email': _email.text.trim(), 'orgId': targetOrg(ref)}));
      ref.invalidate(fetchProvider);
      if (!mounted) return;
      await showSecret(context, 'Petugas ditambahkan', 'Berikan kata sandi sementara ini kepada ${r['fullName']} (${r['email']}). Kata sandi wajib diganti saat masuk pertama.', r['temporaryPassword'] as String);
    } else {
      await api.patch('/employees/${e!['id']}', {...common, 'fullName': _name.text.trim()});
      ref.invalidate(fetchProvider);
    }
    if (mounted) Navigator.pop(context);
  }

  Future<String?> _time(String v) async { final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: int.parse(v.substring(0, 2)), minute: int.parse(v.substring(3))), builder: (c, w) => MediaQuery(data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true), child: w!)); return t == null ? null : '${two(t.hour)}:${two(t.minute)}'; }
  @override
  Widget build(BuildContext context) => Form(key: _form, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Field('Nama', _name, capital: TextCapitalization.words, validator: minLength(3, 'Nama minimal 3 huruf')), if (e == null) ...[Field('Nomor telepon', _phone, type: TextInputType.phone, validator: validPhone), Field('Email', _email, type: TextInputType.emailAddress, validator: validEmail), Field('ID petugas', _no, hint: 'Kosongkan untuk dibuat otomatis', capital: TextCapitalization.characters)] else InfoRow(Icons.badge_outlined, 'ID petugas', '${e!['employeeNo']}'), Field('Jabatan', _pos, validator: wajib),
        Fetch(withOrg(ref, '/vehicles'), lines: 1, (d) => DropdownButtonFormField<String?>(initialValue: _vehicle, isExpanded: true, decoration: const InputDecoration(labelText: 'Kendaraan'), items: [const DropdownMenuItem(value: null, child: Text('Belum ada')), for (final v in asList(d)) if (v['active'] == true) DropdownMenuItem(value: v['id'] as String, child: Text('${v['name']} (${v['plate']})'))], onChanged: (v) => _vehicle = v)), const Gap(14), Field('Batas tugas per hari', _cap, type: TextInputType.number, validator: (v) => (int.tryParse(v) ?? 0) > 0 ? null : 'Isi angka'),
        const Text('Hari kerja', style: TextStyle(fontWeight: FontWeight.w700)), const Gap(8), Wrap(spacing: 6, runSpacing: 6, children: [for (var i = 1; i <= 7; i++) FilterChip(label: Text(hari[i - 1].substring(0, 3)), selected: _days.contains(i), onSelected: (v) => setState(() => v ? _days.add(i) : _days.remove(i)))]), InfoRow(Icons.schedule, 'Jam kerja', '$_start sampai $_end', onTap: () async { final a = await _time(_start); if (a == null) return; final b = await _time(_end); if (b != null) setState(() { _start = a; _end = b; }); }), const Gap(8),
        const Text('Kategori yang ditangani', style: TextStyle(fontWeight: FontWeight.w700)), const Text('Kosong berarti semua.', style: TextStyle(fontSize: 13, color: AppColors.muted)), const Gap(8), Wrap(spacing: 6, runSpacing: 6, children: [for (final c in categoryNames.entries) FilterChip(label: Text(c.value), selected: _cats.contains(c.key), onSelected: (v) => setState(() => v ? _cats.add(c.key) : _cats.remove(c.key)))]), const Gap(14),
        const Text('Wilayah tugas', style: TextStyle(fontWeight: FontWeight.w700)), const Gap(8), Fetch('/regions/districts', lines: 1, (d) => Wrap(spacing: 6, runSpacing: 6, children: [for (final x in asList(d)) FilterChip(label: Text('${x['name']}'), selected: _areas.contains(x['code']), onSelected: (v) => setState(() => v ? _areas.add(x['code'] as String) : _areas.remove(x['code'])))])), const Gap(20), BusyButton('Simpan', _save),
        if (e != null) ...[const Gap(10), BusyButton('Buat kode atur ulang kata sandi', outlined: true, () async { final r = asJson(await ref.read(apiProvider).post('/users/${e!['userId']}/reset-code')); if (context.mounted) await showSecret(context, 'Kode atur ulang', 'Berikan kepada ${e!['fullName']}. Berlaku 24 jam, dipakai di menu Lupa kata sandi.', r['code'] as String); }), const Gap(10), BusyButton(e!['active'] == true ? 'Nonaktifkan' : 'Aktifkan lagi', outlined: true, danger: e!['active'] == true, () async { await ref.read(apiProvider).patch('/employees/${e!['id']}', {'active': e!['active'] != true}); ref.invalidate(fetchProvider); if (context.mounted) Navigator.pop(context); })],
      ]));
}

class VehiclesPage extends ConsumerWidget {
  const VehiclesPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => PageBody(width: 900, children: [
        const OrgPicker(), Align(alignment: Alignment.centerRight, child: FilledButton.icon(onPressed: () => openForm<void>(context, 'Kendaraan baru', const _VehicleForm()), icon: const Icon(Icons.add), label: const Text('Tambah kendaraan'))),
        Fetch(withOrg(ref, '/vehicles'), (d) { final l = asList(d); return l.isEmpty ? const EmptyState('Belum ada kendaraan. Kapasitasnya dipakai untuk menyusun rute dan jadwal.', icon: Icons.local_shipping_outlined) : Column(children: [for (final (i, v) in l.indexed) ...[if (i > 0) const Divider(), ListTile(contentPadding: const EdgeInsets.symmetric(vertical: 6), leading: const Icon(Icons.local_shipping_outlined, size: 30), title: Text('${v['name']}', style: const TextStyle(fontWeight: FontWeight.w700)), subtitle: Text('${v['plate']} · ${angka(v['capacityLiters'] as num)} liter, ${berat(v['capacityKg'] as num)}\nDipegang: ${(v['holder'] as Map?)?['name'] ?? 'belum ada'}'), isThreeLine: true, trailing: v['active'] == true ? null : const StatusPill('DIBATALKAN', 'Nonaktif'), onTap: () => openForm<void>(context, '${v['name']}', _VehicleForm(vehicle: v)))]]); }),
      ]);
}

class _VehicleForm extends ConsumerStatefulWidget {
  const _VehicleForm({this.vehicle});
  final Json? vehicle;
  @override
  ConsumerState<_VehicleForm> createState() => _VehicleFormState();
}

class _VehicleFormState extends ConsumerState<_VehicleForm> {
  final _form = GlobalKey<FormState>();
  late final v = widget.vehicle, _name = TextEditingController(text: v?['name'] as String? ?? ''), _plate = TextEditingController(text: v?['plate'] as String? ?? ''), _l = TextEditingController(text: v == null ? '' : '${(v!['capacityLiters'] as num).round()}'), _kg = TextEditingController(text: v == null ? '' : '${(v!['capacityKg'] as num).round()}');
  @override
  void dispose() {
    for (final c in [_name, _plate, _l, _kg]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _num(String x) => (double.tryParse(x) ?? 0) >= 10 ? null : 'Minimal 10';
  @override
  Widget build(BuildContext context) => Form(key: _form, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Field('Nama', _name, hint: 'Misalnya Gerobak motor 1', validator: minLength(2, 'Wajib diisi')), if (v == null) Field('Nomor polisi', _plate, capital: TextCapitalization.characters, validator: minLength(3, 'Wajib diisi')) else InfoRow(Icons.pin_outlined, 'Nomor polisi', '${v!['plate']}'), Field('Kapasitas (liter)', _l, type: TextInputType.number, hint: 'Gerobak motor sekitar 1.000, truk kecil sekitar 6.000', validator: _num), Field('Kapasitas (kg)', _kg, type: TextInputType.number, validator: _num),
        BusyButton('Simpan', () async { if (!_form.currentState!.validate()) return; final api = ref.read(apiProvider), b = {'name': _name.text.trim(), 'capacityLiters': double.parse(_l.text.trim()), 'capacityKg': double.parse(_kg.text.trim())}; v == null ? await api.post('/vehicles', {...b, 'plate': _plate.text.trim(), 'orgId': targetOrg(ref)}) : await api.patch('/vehicles/${v!['id']}', b); ref.invalidate(fetchProvider); if (context.mounted) Navigator.pop(context); }),
        if (v != null) ...[const Gap(10), BusyButton(v!['active'] == true ? 'Nonaktifkan' : 'Aktifkan', outlined: true, () async { await ref.read(apiProvider).patch('/vehicles/${v!['id']}', {'active': v!['active'] != true}); ref.invalidate(fetchProvider); if (context.mounted) Navigator.pop(context); }), const Gap(10), BusyButton('Hapus kendaraan', outlined: true, danger: true, () async { if (!await confirm(context, 'Hapus ${v!['name']}?', 'Riwayat tugasnya tetap tersimpan.', yes: 'Hapus', danger: true)) return; await ref.read(apiProvider).delete('/vehicles/${v!['id']}'); ref.invalidate(fetchProvider); if (context.mounted) Navigator.pop(context); })],
      ]));
}

class UsersPage extends ConsumerStatefulWidget {
  const UsersPage({super.key});
  @override
  ConsumerState<UsersPage> createState() => _UsersPageState();
}

class _UsersPageState extends ConsumerState<UsersPage> {
  String _r = 'CITIZEN', _q = '';
  @override
  Widget build(BuildContext context) => FutureUsers(role: _r, query: _q, header: Column(children: [const OrgPicker(), FilterBar(hint: 'Cari nama, email, atau telepon', search: (v) => setState(() => _q = v.trim()), value: _r, onChanged: (v) => setState(() => _r = v), options: const {'CITIZEN': 'Warga', 'WORKER': 'Petugas', 'ADMIN': 'Pengelola', 'BANK_OPERATOR': 'Bank sampah', 'GOVERNMENT': 'Pemerintah', '': 'Semua'})]));
}

class FutureUsers extends ConsumerWidget {
  const FutureUsers({super.key, required this.role, required this.query, required this.header});
  final String role, query;
  final Widget header;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final path = withOrg(ref, '/users?page=1${role.isEmpty ? '' : '&role=$role'}${query.isEmpty ? '' : '&q=${Uri.encodeQueryComponent(query)}'}');
    return PageBody(width: 900, children: [header, Fetch(path, (d) {
      final l = itemsOf(d);
      if (l.isEmpty) return const EmptyState('Tidak ada pengguna di sini.', icon: Icons.group_outlined);
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text('${(d as Map)['total']} akun${(d['total'] as int) > l.length ? ', ${l.length} terbaru ditampilkan' : ''}', style: const TextStyle(color: AppColors.muted))),
        for (final u in l) ListTile(
          contentPadding: EdgeInsets.zero, leading: Avatar(u['fullName'] as String?, null), title: Text('${u['fullName']}', style: const TextStyle(fontWeight: FontWeight.w700)), subtitle: Text('${u['email']}\n${u['roleName']}${u['org'] == null ? '' : ', ${(u['org'] as Map)['name']}'}'), isThreeLine: true,
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [if (u['active'] != true) const StatusPill('DIBATALKAN', 'Nonaktif'), PopupMenuButton<String>(tooltip: 'Tindakan', itemBuilder: (_) => [const PopupMenuItem(value: 'reset', child: Text('Buat kode atur ulang kata sandi')), PopupMenuItem(value: 'active', child: Text(u['active'] == true ? 'Nonaktifkan akun' : 'Aktifkan akun'))], onSelected: (v) async {
            try {
              if (v == 'reset') { final r = asJson(await ref.read(apiProvider).post('/users/${u['id']}/reset-code')); if (context.mounted) await showSecret(context, 'Kode atur ulang', 'Berikan kepada ${u['fullName']}. Berlaku 24 jam.', r['code'] as String); return; }
              if (u['active'] == true && !await confirm(context, 'Nonaktifkan ${u['fullName']}?', 'Akun langsung keluar dari semua perangkat.', yes: 'Nonaktifkan', danger: true)) return;
              await ref.read(apiProvider).patch('/users/${u['id']}/active', {'active': u['active'] != true});
              ref.invalidate(fetchProvider);
            } on ApiException catch (e) { if (context.mounted) toast(context, '$e', error: true); }
          })]),
        ),
      ]);
    })]);
  }
}
