import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/providers.dart';
import '../../services/api.dart';
import '../../shared/ui.dart';
import '../../theme/app_theme.dart';
import '../pickup/history_page.dart';
import 'admin_shell.dart';
import 'team_pages.dart';

class AuditPage extends ConsumerStatefulWidget {
  const AuditPage({super.key});
  @override
  ConsumerState<AuditPage> createState() => _AuditPageState();
}

class _AuditPageState extends ConsumerState<AuditPage> {
  String _q = '';
  @override
  Widget build(BuildContext context) => PagedList(withOrg(ref, _q.isEmpty ? '/audit?' : '/audit?q=${Uri.encodeQueryComponent(_q)}').replaceFirst('?&', '?'), width: 900, header: Column(children: [const OrgPicker(), TextField(onSubmitted: (v) => setState(() => _q = v.trim()), decoration: const InputDecoration(hintText: 'Cari tindakan atau pelaku', prefixIcon: Icon(Icons.search), isDense: true))]), (a) => ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.history), title: Text('${a['action']}'.replaceAll('_', ' ').toLowerCase().replaceFirstMapped(RegExp('^.'), (m) => m[0]!.toUpperCase()), style: const TextStyle(fontWeight: FontWeight.w700)), subtitle: Text('${a['actor'] ?? 'Sistem'} · ${waktu(a['at'] as String)}${(a['detail'] as Map?)?['code'] == null ? '' : ' · ${(a['detail'] as Map)['code']}'}')));
}

class PolicyPage extends ConsumerStatefulWidget {
  const PolicyPage({super.key});
  @override
  ConsumerState<PolicyPage> createState() => _PolicyPageState();
}

class _PolicyPageState extends ConsumerState<PolicyPage> {
  Json? _p;
  @override
  Widget build(BuildContext context) => PageBody(children: [Fetch('/organizations?page=1', (d) {
        final id = ref.watch(sessionProvider).valueOrNull?.org?['id'], o = asList(d).where((x) => x['id'] == id).firstOrNull;
        if (o == null) return const EmptyState('Organisasi tidak ditemukan.');
        final p = _p ??= asJson(o['policy']);
        Widget number(String k, String t, String s, int min, int max) => ListTile(contentPadding: EdgeInsets.zero, title: Text(t), subtitle: Text(s), trailing: Row(mainAxisSize: MainAxisSize.min, children: [IconButton(tooltip: 'Kurangi $t', onPressed: (p[k] as int) > min ? () => setState(() => p[k] = (p[k] as int) - 1) : null, icon: const Icon(Icons.remove_circle_outline)), SizedBox(width: 30, child: Text('${p[k]}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800))), IconButton(tooltip: 'Tambah $t', onPressed: (p[k] as int) < max ? () => setState(() => p[k] = (p[k] as int) + 1) : null, icon: const Icon(Icons.add_circle_outline))]));
        Future<void> time(String k) async { final v = p[k] as String, t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: int.parse(v.substring(0, 2)), minute: int.parse(v.substring(3)))); if (t != null) setState(() => p[k] = '${two(t.hour)}:${two(t.minute)}'); }
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          number('minDaysAhead', 'Jarak pemesanan', 'Hari paling cepat sebelum penjemputan', 0, 14), number('maxDaysAhead', 'Pemesanan terjauh', 'Hari paling lambat ke depan', 1, 90), number('maxActivePerUser', 'Permintaan berjalan', 'Batas per warga dalam satu waktu', 1, 50), InfoRow(Icons.wb_twilight, 'Jam layanan mulai', '${p['serviceStart']}', onTap: () => time('serviceStart')), InfoRow(Icons.nights_stay_outlined, 'Jam layanan selesai', '${p['serviceEnd']}', onTap: () => time('serviceEnd')),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Warga bisa membatalkan setelah petugas ditugaskan'), value: p['cancelUntil'] == 'DITUGASKAN', onChanged: (v) => setState(() => p['cancelUntil'] = v ? 'DITUGASKAN' : 'DISETUJUI')), SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Warga melihat posisi petugas'), subtitle: const Text('Hanya saat petugas menuju ke tempatnya'), value: p['citizenSeesWorker'] == true, onChanged: (v) => setState(() => p['citizenSeesWorker'] = v)), const Gap(14),
          BusyButton('Simpan kebijakan', () async { await ref.read(apiProvider).put('/organizations/$id/policy', p); ref.invalidate(fetchProvider); if (context.mounted) toast(context, 'Kebijakan disimpan'); }), const Gap(24), const BroadcastForm(),
        ]);
      })]);
}

class BroadcastForm extends ConsumerStatefulWidget {
  const BroadcastForm({super.key});
  @override
  ConsumerState<BroadcastForm> createState() => _BroadcastFormState();
}

class _BroadcastFormState extends ConsumerState<BroadcastForm> {
  final _t = TextEditingController(), _b = TextEditingController();
  String _to = 'CITIZEN';
  @override
  void dispose() {
    _t.dispose();
    _b.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SectionTitle('Kirim pengumuman', top: 0), Wrap(spacing: 8, children: [for (final (k, t) in [('CITIZEN', 'Warga'), ('WORKER', 'Petugas'), ('ALL', 'Keduanya')]) ChoiceChip(label: Text(t), selected: _to == k, onSelected: (_) => setState(() => _to = k))]), const Gap(12), Field('Judul', _t), Field('Isi', _b, lines: 3),
        BusyButton('Kirim', outlined: true, icon: Icons.campaign_outlined, () async { if (_t.text.trim().length < 3 || _b.text.trim().length < 3) throw ApiException('Isi judul dan pesannya'); if (!await confirm(context, 'Kirim sekarang?', 'Pengumuman langsung masuk ke notifikasi penerima dan tidak bisa ditarik.', yes: 'Kirim')) return; final r = asJson(await ref.read(apiProvider).post('/notifications/broadcast', {'title': _t.text.trim(), 'body': _b.text.trim(), 'audience': _to, if (ref.read(orgFilter) != null) 'orgId': ref.read(orgFilter)})); _t.clear(); _b.clear(); if (context.mounted) toast(context, 'Terkirim ke ${r['recipients']} orang'); }),
      ]);
}

class SystemPage extends ConsumerWidget {
  const SystemPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Future<void> save(Json b) async { try { await ref.read(apiProvider).put('/settings', b); ref.invalidate(fetchProvider); } catch (e) { if (context.mounted) toast(context, '$e', error: true); } }
    return PageBody(width: 900, children: [
      Fetch('/settings', (d) { final m = asJson(d), s = asJson(m['settings']); return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const SectionTitle('Integrasi', top: 0), for (final i in asList(m['integrations'])) ListTile(contentPadding: EdgeInsets.zero, leading: Icon(i['active'] == true ? Icons.check_circle : Icons.radio_button_unchecked, color: i['active'] == true ? AppColors.action : AppColors.muted), title: Text('${i['name']}', style: const TextStyle(fontWeight: FontWeight.w700)), subtitle: Text('${i['detail']}')), const Notice('Kunci API hanya diisi di server, tidak pernah lewat aplikasi ini.'),
            const SectionTitle('Aplikasi'), SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Pendaftaran warga dibuka'), value: s['registrationOpen'] == true, onChanged: (v) => save({'registrationOpen': v})), InfoRow(Icons.campaign_outlined, 'Pengumuman di beranda warga', '${s['announcement']}'.isEmpty ? 'Tidak ada' : '${s['announcement']}', onTap: () async { final t = await askText(context, 'Pengumuman beranda', 'Kosongkan untuk menghapus', yes: 'Simpan', required: false); if (t != null) await save({'announcement': t}); }), InfoRow(Icons.auto_delete_outlined, 'Foto pindai dihapus setelah', '${s['scanPhotoDays']} hari'), InfoRow(Icons.policy_outlined, 'Catatan akses disimpan', '${s['accessLogDays']} hari'),
          ]); }), const Gap(18), const BroadcastForm(), const SectionTitle('Hak akses per peran'),
      Fetch('/roles', (d) { final m = asJson(d), all = asJson(m['permissions']); return Column(children: [for (final r in asList(m['roles'])) Theme(data: Theme.of(context).copyWith(dividerColor: Colors.transparent), child: ExpansionTile(tilePadding: EdgeInsets.zero, title: Text('${r['name']}', style: const TextStyle(fontWeight: FontWeight.w700)), subtitle: Text('${r['users']} akun, ${(r['permissions'] as List).length} hak'), children: [for (final p in all.entries) CheckboxListTile(dense: true, contentPadding: EdgeInsets.zero, title: Text('${p.value}'), value: (r['permissions'] as List).contains(p.key), onChanged: r['code'] == 'SUPER_ADMIN' || const ['role.manage', 'org.manage', 'settings.manage', 'region.manage', 'category.manage'].contains(p.key) ? null : (v) async { final x = {...(r['permissions'] as List).cast<String>()}; v! ? x.add(p.key) : x.remove(p.key); try { await ref.read(apiProvider).put('/roles/${r['code']}', {'permissions': x.toList()}); ref.invalidate(fetchProvider); } catch (e) { if (context.mounted) toast(context, '$e', error: true); } })]))]); }),
      const SectionTitle('Kategori sampah'), Fetch('/waste/categories', lines: 2, (d) => Column(children: [for (final c in asList((d as Map)['categories'])) ListTile(contentPadding: EdgeInsets.zero, leading: BinIcon(c['code'] as String, size: 38), title: Text('${c['name']}', style: const TextStyle(fontWeight: FontWeight.w700)), subtitle: Text('${c['guidance']}'), trailing: const Icon(Icons.edit_outlined), onTap: () async { final t = await askText(context, 'Petunjuk ${categoryNames[c['code']]}', 'Petunjuk untuk warga', yes: 'Simpan'); if (t == null) return; try { await ref.read(apiProvider).patch('/waste/categories/${c['code']}', {'guidance': t}); ref.invalidate(fetchProvider); } catch (e) { if (context.mounted) toast(context, '$e', error: true); } })])),
      const SectionTitle('Kejadian keamanan'), Fetch('/audit/security?page=1', lines: 1, (d) { final l = itemsOf(d); return l.isEmpty ? const Text('Tidak ada kejadian.', style: TextStyle(color: AppColors.muted)) : Column(children: [for (final e in l.take(15)) ListTile(dense: true, contentPadding: EdgeInsets.zero, leading: const Icon(Icons.shield_outlined), title: Text('${e['kind']}'.replaceAll('_', ' ').toLowerCase()), subtitle: Text(waktu(e['at'] as String)))]); }),
    ]);
  }
}
