import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart' hide Path;

import '../../core/format.dart';
import '../../core/providers.dart';
import '../../services/api.dart';
import '../../shared/map.dart';
import '../../shared/ui.dart';
import '../../theme/app_theme.dart';
import 'admin_shell.dart';
import 'team_pages.dart';

const orgTypes = {'PENGELOLA': 'Pengelola sampah', 'PEMERINTAH': 'Pemerintah daerah', 'BANK_SAMPAH': 'Bank sampah', 'SEKOLAH': 'Sekolah', 'PERUMAHAN': 'Perumahan', 'PERUSAHAAN': 'Perusahaan'};

class OrganizationsPage extends ConsumerWidget {
  const OrganizationsPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => PageBody(width: 900, children: [
        Align(alignment: Alignment.centerRight, child: FilledButton.icon(onPressed: () => openForm<void>(context, 'Organisasi baru', const _OrgForm()), icon: const Icon(Icons.add), label: const Text('Tambah organisasi'))),
        Fetch('/organizations?page=1', (d) => Column(children: [
              for (final (i, o) in asList(d).indexed) ...[if (i > 0) const Divider(), ListTile(contentPadding: const EdgeInsets.symmetric(vertical: 6), leading: const Icon(Icons.apartment_outlined, size: 30), title: Text('${o['name']}', style: const TextStyle(fontWeight: FontWeight.w700)), subtitle: Text('${orgTypes[o['type']]}${o['parent'] == null ? '' : ', di bawah ${o['parent']}'}\n${(o['counts'] as Map)['members']} anggota, ${(o['counts'] as Map)['employees']} petugas, ${(o['districts'] as List).length} kecamatan'), isThreeLine: true, trailing: o['active'] == true ? const Icon(Icons.chevron_right) : const StatusPill('DIBATALKAN', 'Nonaktif'), onTap: () => openForm<void>(context, '${o['name']}', _OrgForm(org: o)))],
            ])),
      ]);
}

class _OrgForm extends ConsumerStatefulWidget {
  const _OrgForm({this.org});
  final Json? org;
  @override
  ConsumerState<_OrgForm> createState() => _OrgFormState();
}

class _OrgFormState extends ConsumerState<_OrgForm> {
  final _form = GlobalKey<FormState>();
  late final o = widget.org, _name = TextEditingController(text: o?['name'] as String? ?? ''), _phone = TextEditingController(text: o?['phone'] as String? ?? ''), _addr = TextEditingController(text: o?['address'] as String? ?? '');
  String _type = 'PENGELOLA';
  String? _parent;
  @override
  void dispose() {
    for (final c in [_name, _phone, _addr]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Form(key: _form, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Field('Nama organisasi', _name, validator: minLength(3, 'Nama minimal 3 huruf')),
        if (o == null) ...[DropdownButtonFormField<String>(initialValue: _type, decoration: const InputDecoration(labelText: 'Jenis'), items: [for (final t in orgTypes.entries) DropdownMenuItem(value: t.key, child: Text(t.value))], onChanged: (v) => _type = v!), const Gap(14), Fetch('/organizations?page=1', lines: 1, (d) => DropdownButtonFormField<String?>(initialValue: _parent, isExpanded: true, decoration: const InputDecoration(labelText: 'Organisasi induk', helperText: 'Pengelola induk dapat melihat data organisasi ini'), items: [const DropdownMenuItem(value: null, child: Text('Tidak ada')), for (final x in asList(d)) if (x['parentId'] == null) DropdownMenuItem(value: x['id'] as String, child: Text('${x['name']}'))], onChanged: (v) => _parent = v)), const Gap(14)],
        Field('Telepon', _phone, type: TextInputType.phone), Field('Alamat', _addr, lines: 2),
        BusyButton('Simpan', () async { if (!_form.currentState!.validate()) return; final b = {'name': _name.text.trim(), if (_phone.text.trim().isNotEmpty) 'phone': _phone.text.trim(), if (_addr.text.trim().isNotEmpty) 'address': _addr.text.trim()}, api = ref.read(apiProvider); o == null ? await api.post('/organizations', {...b, 'type': _type, if (_parent != null) 'parentId': _parent}) : await api.patch('/organizations/${o!['id']}', b); ref.invalidate(fetchProvider); if (context.mounted) Navigator.pop(context); }),
        if (o != null) ...[const Gap(10), BusyButton(o!['active'] == true ? 'Nonaktifkan' : 'Aktifkan', outlined: true, danger: o!['active'] == true, () async { await ref.read(apiProvider).patch('/organizations/${o!['id']}', {'active': o!['active'] != true}); ref.invalidate(fetchProvider); if (context.mounted) Navigator.pop(context); })],
      ]));
}

class AreasPage extends ConsumerStatefulWidget {
  const AreasPage({super.key});
  @override
  ConsumerState<AreasPage> createState() => _AreasPageState();
}

class _AreasPageState extends ConsumerState<AreasPage> {
  Set<String>? _pick;
  @override
  Widget build(BuildContext context) {
    final me = ref.watch(sessionProvider).valueOrNull, org = ref.watch(orgFilter) ?? me?.org?['id'] as String?;
    ref.listen(orgFilter, (_, _) => setState(() => _pick = null));
    return PageBody(width: 900, children: [
      const OrgPicker(), SectionTitle('Kecamatan yang dilayani', top: 0, action: me?.isSuper == true ? 'Tambah kota' : null, onAction: () => openForm<void>(context, 'Tambah kabupaten atau kota', const _AddRegion())),
      Fetch('/regions/districts', (d) {
        final l = asList(d), mine = _pick ?? {for (final x in l) if ((x['org'] as Map?)?['id'] == org) x['code'] as String};
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('Permintaan warga otomatis masuk ke organisasi yang melayani kecamatannya.', style: TextStyle(color: AppColors.muted)), const Gap(12),
          Wrap(spacing: 8, runSpacing: 8, children: [for (final x in l) Builder(builder: (_) { final other = x['org'] != null && (x['org'] as Map)['id'] != org; return FilterChip(label: Text(other ? '${x['name']} (${(x['org'] as Map)['name']})' : '${x['name']}'), selected: mine.contains(x['code']), onSelected: other ? null : (v) => setState(() { _pick = {...mine}; v ? _pick!.add(x['code'] as String) : _pick!.remove(x['code']); })); })]),
          if (_pick != null) Padding(padding: const EdgeInsets.only(top: 14), child: BusyButton('Simpan wilayah layanan', () async { await ref.read(apiProvider).put('/service-areas', {'orgId': org, 'districts': _pick!.toList()}); ref.invalidate(fetchProvider); if (mounted) setState(() => _pick = null); })),
        ]);
      }),
      SectionTitle('Fasilitas pengolahan', action: 'Tambah', onAction: () => openForm<void>(context, 'Fasilitas baru', const _FacilityForm())),
      Fetch(withOrg(ref, '/facilities'), lines: 2, (d) { final l = asList(d); return l.isEmpty ? const Text('Belum ada fasilitas. Tambahkan TPS atau TPA supaya rute petugas berakhir di sana.', style: TextStyle(color: AppColors.muted)) : Column(children: [for (final f in l) ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.factory_outlined), title: Text('${f['name']}', style: const TextStyle(fontWeight: FontWeight.w700)), subtitle: Text('${facilityTypes[f['type']]}${f['address'] == null ? '' : ', ${f['address']}'}'), trailing: IconButton(tooltip: 'Hapus', icon: const Icon(Icons.delete_outline), onPressed: () async { if (!await confirm(context, 'Hapus ${f['name']}?', 'Fasilitas tidak lagi dipakai dalam rute.', yes: 'Hapus', danger: true)) return; try { await ref.read(apiProvider).delete('/facilities/${f['id']}'); ref.invalidate(fetchProvider); } catch (e) { if (context.mounted) toast(context, '$e', error: true); } }))]); }),
    ]);
  }
}

const facilityTypes = {'TPS': 'TPS', 'TPS3R': 'TPS 3R', 'TPA': 'TPA', 'PUSAT_DAUR_ULANG': 'Pusat daur ulang', 'KOMPOS': 'Rumah kompos', 'PENERIMA_B3': 'Penerima B3'};

class _FacilityForm extends ConsumerStatefulWidget {
  const _FacilityForm();
  @override
  ConsumerState<_FacilityForm> createState() => _FacilityFormState();
}

class _FacilityFormState extends ConsumerState<_FacilityForm> {
  final _name = TextEditingController(), _addr = TextEditingController();
  String _type = 'TPS';
  LatLng? _at;
  @override
  void dispose() {
    _name.dispose();
    _addr.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [LocationField(value: _at, onChanged: (p) => setState(() => _at = p)), const Gap(14), Field('Nama', _name), DropdownButtonFormField<String>(initialValue: _type, decoration: const InputDecoration(labelText: 'Jenis'), items: [for (final t in facilityTypes.entries) DropdownMenuItem(value: t.key, child: Text(t.value))], onChanged: (v) => _type = v!), const Gap(14), Field('Alamat', _addr), BusyButton('Simpan', () async { if (_at == null) throw ApiException('Tentukan titik di peta'); await ref.read(apiProvider).post('/facilities', {'name': _name.text.trim(), 'type': _type, if (_addr.text.trim().isNotEmpty) 'address': _addr.text.trim(), 'lat': _at!.latitude, 'lng': _at!.longitude, 'orgId': targetOrg(ref)}); ref.invalidate(fetchProvider); if (context.mounted) Navigator.pop(context); })]);
}

class _AddRegion extends ConsumerStatefulWidget {
  const _AddRegion();
  @override
  ConsumerState<_AddRegion> createState() => _AddRegionState();
}

class _AddRegionState extends ConsumerState<_AddRegion> {
  String _q = '';
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextField(autofocus: true, decoration: const InputDecoration(hintText: 'Contoh: Gowa', prefixIcon: Icon(Icons.search)), onSubmitted: (v) => setState(() => _q = v.trim())), const Gap(8), const Text('Kecamatan dan kelurahan diambil dari kode wilayah Kemendagri.', style: TextStyle(fontSize: 13, color: AppColors.muted)),
        if (_q.length > 1) Fetch('/regions/search?q=${Uri.encodeQueryComponent(_q)}', (d) => Column(children: [for (final r in asList(d)) ListTile(contentPadding: EdgeInsets.zero, title: Text('${r['name']}'), subtitle: Text('${r['province']}'), trailing: const Icon(Icons.add), onTap: () async { try { final x = asJson(await ref.read(apiProvider).post('/regions', {'code': r['code']})); ref.invalidate(fetchProvider); if (context.mounted) { Navigator.pop(context); toast(context, '${x['name']}: ${x['districts']} kecamatan, ${x['villages']} kelurahan/desa'); } } catch (e) { if (context.mounted) toast(context, '$e', error: true); } })])),
      ]);
}

class InvitationsPage extends ConsumerWidget {
  const InvitationsPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => PageBody(width: 900, children: [
        const OrgPicker(), const Text('Akun pengelola hanya dibuat lewat undangan. Kode berlaku 7 hari dan sekali pakai.', style: TextStyle(color: AppColors.muted)), const Gap(12), FilledButton.icon(onPressed: () => openForm<void>(context, 'Undang pengelola', const _InviteForm()), icon: const Icon(Icons.person_add_alt), label: const Text('Buat undangan')), const Gap(8),
        Fetch('/invitations', (d) { final l = asList(d); return l.isEmpty ? const EmptyState('Belum ada undangan.', icon: Icons.mail_outline) : Column(children: [for (final i in l) ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.mail_outline), title: Text('${i['email']}', style: const TextStyle(fontWeight: FontWeight.w700)), subtitle: Text('${const {'ADMIN': 'Pengelola sampah', 'GOVERNMENT': 'Pemerintah daerah', 'BANK_OPERATOR': 'Pengelola bank sampah'}[i['roleCode']]}, ${(i['org'] as Map)['name']} · ${waktu(i['createdAt'] as String)}'), trailing: StatusPill(i['status'] == 'DITERIMA' ? 'DITERIMA' : i['status'] == 'MENUNGGU' ? 'MENUNGGU' : 'DIBATALKAN', '${i['status']}'.toLowerCase()))]); }),
      ]);
}

class _InviteForm extends ConsumerStatefulWidget {
  const _InviteForm();
  @override
  ConsumerState<_InviteForm> createState() => _InviteFormState();
}

class _InviteFormState extends ConsumerState<_InviteForm> {
  final _email = TextEditingController();
  String _role = 'ADMIN';
  late String? _org = targetOrg(ref), _bank;
  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final superAdmin = ref.watch(sessionProvider).valueOrNull?.isSuper ?? false;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Field('Email', _email, type: TextInputType.emailAddress, validator: validEmail), DropdownButtonFormField<String>(initialValue: _role, decoration: const InputDecoration(labelText: 'Peran'), items: [const DropdownMenuItem(value: 'ADMIN', child: Text('Pengelola sampah')), if (superAdmin) const DropdownMenuItem(value: 'GOVERNMENT', child: Text('Pemerintah daerah (hanya melihat)')), const DropdownMenuItem(value: 'BANK_OPERATOR', child: Text('Pengelola bank sampah'))], onChanged: (v) => setState(() => _role = v!)), const Gap(14),
      if (superAdmin) Fetch('/organizations?page=1', lines: 1, (d) => DropdownButtonFormField<String>(initialValue: _org, isExpanded: true, decoration: const InputDecoration(labelText: 'Organisasi'), items: [for (final x in asList(d)) DropdownMenuItem(value: x['id'] as String, child: Text('${x['name']}'))], onChanged: (v) => _org = v)), const Gap(14),
      if (_role == 'BANK_OPERATOR') Padding(padding: const EdgeInsets.only(bottom: 14), child: Fetch('/banks', lines: 1, (d) => DropdownButtonFormField<String>(initialValue: _bank, isExpanded: true, decoration: const InputDecoration(labelText: 'Bank sampah'), items: [for (final x in asList(d)) DropdownMenuItem(value: x['id'] as String, child: Text('${x['name']}'))], onChanged: (v) => _bank = v))),
      BusyButton('Buat undangan', () async { final m = validEmail(_email.text.trim()); if (m != null) throw ApiException(m); final r = asJson(await ref.read(apiProvider).post('/invitations', {'email': _email.text.trim(), 'role': _role, 'orgId': _org, if (_role == 'BANK_OPERATOR') 'bankId': _bank})); ref.invalidate(fetchProvider); if (!context.mounted) return; await showSecret(context, 'Undangan dibuat', r['emailSent'] == true ? 'Kode juga sudah dikirim ke ${r['email']}.' : 'Kirim kode ini ke ${r['email']}. Di aplikasi, pilih "Punya kode undangan".', r['code'] as String); if (context.mounted) Navigator.pop(context); }),
    ]);
  }
}
