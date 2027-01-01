import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart' hide Path;

import '../../core/format.dart';
import '../../core/providers.dart';
import '../../services/api.dart';
import '../../services/files.dart';
import '../../services/location.dart';
import '../../services/outbox.dart';
import '../../shared/map.dart';
import '../../shared/ui.dart';
import '../../theme/app_theme.dart';
import '../authentication/auth_pages.dart';

Future<void> signOut(BuildContext context, WidgetRef ref) async {
  final n = ref.read(outboxProvider).length;
  if (!await confirm(context, 'Keluar?', n > 0 ? '$n langkah kerja belum tersinkron dan akan HILANG bila Anda keluar sekarang. Sambungkan internet dulu.' : 'Anda perlu memasukkan kata sandi untuk masuk lagi.', yes: 'Keluar', danger: n > 0)) return;
  await ref.read(trackingProvider.notifier).stop();
  await ref.read(sessionProvider.notifier).logout();
}

class ProfilePage extends ConsumerWidget {
  const ProfilePage({super.key});
  Future<void> _edit(BuildContext context, WidgetRef ref, Session me) => openForm<void>(context, 'Ubah profil', _EditProfile(me));
  Future<void> _photo(BuildContext context, WidgetRef ref) async {
    final p = await pickPhoto(context);
    if (p == null) return;
    try {
      final api = ref.read(apiProvider), f = asJson(await api.upload('/files?purpose=profil', p));
      await api.patch('/users/me', {'photoId': f['id']});
      await ref.read(sessionProvider.notifier).reload();
    } catch (e) {
      if (context.mounted) toast(context, '$e', error: true);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(sessionProvider).valueOrNull, prefs = ref.watch(prefsProvider);
    if (me == null) return const SizedBox.shrink();
    final d = me.data, citizen = me.role == 'CITIZEN';
    return SafeArea(child: PageBody(children: [
      Row(children: [
        Stack(children: [Avatar(me.name, d['photoUrl'] as String?, size: 78), Positioned(right: -4, bottom: -4, child: IconButton.filled(tooltip: 'Ganti foto profil', style: IconButton.styleFrom(minimumSize: const Size(34, 34), padding: EdgeInsets.zero), iconSize: 17, onPressed: () => _photo(context, ref), icon: const Icon(Icons.photo_camera_outlined)))]), const Gap(18),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(me.name, style: Theme.of(context).textTheme.headlineSmall), Text('${d['roleName']}${me.org == null ? '' : ', ${me.org!['name']}'}', style: const TextStyle(color: AppColors.muted))])), IconButton(tooltip: 'Ubah profil', onPressed: () => _edit(context, ref, me), icon: const Icon(Icons.edit_outlined)),
      ]), const Gap(16),
      InfoRow(Icons.mail_outline, 'Email', '${d['email']}'), if (d['phone'] != null) InfoRow(Icons.phone_outlined, 'Telepon', '+${d['phone']}'), if (me.employee != null) InfoRow(Icons.badge_outlined, 'ID petugas', '${me.employee!['employeeNo']}, ${me.employee!['position']}'),
      if (d['emailVerified'] != true && (ref.watch(fetchProvider('/config')).valueOrNull as Map?)?['emailEnabled'] == true) Notice('Email belum diverifikasi.', kind: 'warning', action: 'Kirim kode', onAction: () => _verify(context, ref)),
      if (citizen) ...[
        SectionTitle('Alamat', action: 'Tambah', onAction: () => openForm<void>(context, 'Alamat baru', const _AddressForm())),
        for (final a in me.addresses) ListTile(contentPadding: EdgeInsets.zero, leading: Icon(a['isPrimary'] == true ? Icons.home : Icons.place_outlined), title: Text('${a['label']}${a['isPrimary'] == true ? ' (utama)' : ''}', style: const TextStyle(fontWeight: FontWeight.w700)), subtitle: Text('${a['street']}, ${a['village']}${a['lat'] == null ? '\nTitik peta belum ditentukan' : ''}'), trailing: const Icon(Icons.chevron_right), onTap: () => openForm<void>(context, 'Ubah alamat', _AddressForm(address: a))),
        const SectionTitle('Lainnya'), _Item(Icons.savings_outlined, 'Tabungan sampah', () => context.push('/savings')), _Item(Icons.menu_book_outlined, 'Panduan memilah', () => context.push('/guide')), _Item(Icons.forum_outlined, 'Tanya asisten', () => context.push('/assistant')),
      ],
      const SectionTitle('Pengaturan'),
      SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Kurangi gerak'), subtitle: const Text('Mematikan animasi hiasan'), value: prefs.lessMotion, onChanged: (v) => ref.read(prefsProvider.notifier).setLessMotion(v)),
      Fetch('/notifications/preferences', compact: true, (n) => Column(children: [for (final (k, t, s) in [('push', 'Notifikasi di ponsel', 'Saat aplikasi tertutup, bila layanan push aktif'), ('email', 'Notifikasi lewat email', 'Perlu email yang sudah diverifikasi')]) SwitchListTile(contentPadding: EdgeInsets.zero, title: Text(t), subtitle: Text(s), value: (n as Map)[k] == true, onChanged: (v) async { try { await ref.read(apiProvider).patch('/notifications/preferences', {k: v}); ref.invalidate(fetchProvider('/notifications/preferences')); } catch (e) { if (context.mounted) toast(context, '$e', error: true); } })])),
      _Item(Icons.lock_outline, 'Ganti kata sandi', () => context.push('/password')), _Item(Icons.devices_outlined, 'Perangkat yang masuk', () => openForm<void>(context, 'Perangkat yang masuk', const _Sessions())), _Item(Icons.privacy_tip_outlined, 'Kebijakan privasi', () => showPrivacy(context)),
      const Gap(20), OutlinedButton.icon(onPressed: () => signOut(context, ref), icon: const Icon(Icons.logout), label: const Text('Keluar')), if (citizen) TextButton(style: TextButton.styleFrom(foregroundColor: AppColors.danger), onPressed: () => openForm<void>(context, 'Hapus akun', const _DeleteAccount()), child: const Text('Hapus akun dan data saya')),
      const Gap(8), const Text('Waste Intelligence 1.0.0', textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, color: AppColors.muted)),
    ]));
  }

  Future<void> _verify(BuildContext context, WidgetRef ref) async {
    try {
      await ref.read(apiProvider).post('/auth/verify/send');
      if (!context.mounted) return;
      final code = await askText(context, 'Verifikasi email', 'Kode 6 angka dari email', yes: 'Verifikasi');
      if (code == null) return;
      await ref.read(apiProvider).post('/auth/verify', {'code': code});
      await ref.read(sessionProvider.notifier).reload();
    } catch (e) {
      if (context.mounted) toast(context, '$e', error: true);
    }
  }
}

class _Item extends StatelessWidget {
  const _Item(this.icon, this.text, this.onTap);
  final IconData icon;
  final String text;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => ListTile(contentPadding: EdgeInsets.zero, leading: Icon(icon), title: Text(text), trailing: const Icon(Icons.chevron_right, color: AppColors.muted), onTap: onTap);
}

class _EditProfile extends ConsumerStatefulWidget {
  const _EditProfile(this.me);
  final Session me;
  @override
  ConsumerState<_EditProfile> createState() => _EditProfileState();
}

class _EditProfileState extends ConsumerState<_EditProfile> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.me.name), _phone = TextEditingController(text: widget.me.data['phone'] as String? ?? '');
  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Form(key: _form, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Field('Nama lengkap', _name, capital: TextCapitalization.words, validator: minLength(3, 'Nama minimal 3 huruf')), Field('Nomor telepon', _phone, type: TextInputType.phone, validator: validPhone), BusyButton('Simpan', () async { if (!_form.currentState!.validate()) return; await ref.read(apiProvider).patch('/users/me', {'fullName': _name.text.trim(), 'phone': _phone.text.trim()}); await ref.read(sessionProvider.notifier).reload(); if (context.mounted) Navigator.pop(context); })]));
}

class _AddressForm extends ConsumerStatefulWidget {
  const _AddressForm({this.address});
  final Json? address;
  @override
  ConsumerState<_AddressForm> createState() => _AddressFormState();
}

class _AddressFormState extends ConsumerState<_AddressForm> {
  final _form = GlobalKey<FormState>();
  late final a = widget.address;
  late final _label = TextEditingController(text: a?['label'] as String? ?? 'Rumah'), _street = TextEditingController(text: a?['street'] as String? ?? '');
  late String? _village = a?['villageId'] as String?;
  late LatLng? _point = a?['lat'] == null ? null : LatLng((a!['lat'] as num).toDouble(), (a!['lng'] as num).toDouble());
  late bool _primary = a?['isPrimary'] == true;
  @override
  void dispose() {
    _label.dispose();
    _street.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final body = {'label': _label.text.trim(), 'street': _street.text.trim(), 'villageId': _village, if (_point != null) 'lat': _point!.latitude, if (_point != null) 'lng': _point!.longitude, 'isPrimary': _primary}, api = ref.read(apiProvider);
    a == null ? await api.post('/users/me/addresses', body) : await api.patch('/users/me/addresses/${a!['id']}', body);
    await ref.read(sessionProvider.notifier).reload();
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Form(key: _form, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        LocationField(value: _point, onChanged: (p) => setState(() => _point = p)), const Gap(14), Field('Nama alamat', _label, validator: wajib), VillagePicker(district: a?['districtId'] as String?, village: _village, onChanged: (v) => _village = v), Field('Alamat lengkap', _street, lines: 2, validator: minLength(5, 'Alamat minimal 5 huruf')), SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Jadikan alamat utama'), value: _primary, onChanged: a?['isPrimary'] == true ? null : (v) => setState(() => _primary = v)), const Gap(8), BusyButton('Simpan', _save),
        if (a != null && a!['isPrimary'] != true) Padding(padding: const EdgeInsets.only(top: 10), child: BusyButton('Hapus alamat', outlined: true, danger: true, () async { await ref.read(apiProvider).delete('/users/me/addresses/${a!['id']}'); await ref.read(sessionProvider.notifier).reload(); if (context.mounted) Navigator.pop(context); })),
      ]));
}

class _Sessions extends ConsumerWidget {
  const _Sessions();
  @override
  Widget build(BuildContext context, WidgetRef ref) => Fetch('/auth/sessions', lines: 2, (d) => Column(children: [for (final s in asList(d)) ListTile(contentPadding: EdgeInsets.zero, leading: Icon(s['device'] == 'Browser' ? Icons.computer : Icons.smartphone), title: Text('${s['device'] ?? 'Perangkat'}${s['current'] == true ? ' (ini)' : ''}', style: const TextStyle(fontWeight: FontWeight.w700)), subtitle: Text('Terakhir dipakai ${lalu(s['lastUsedAt'] as String)}'), trailing: s['current'] == true ? null : TextButton(onPressed: () async { try { await ref.read(apiProvider).delete('/auth/sessions/${s['id']}'); ref.invalidate(fetchProvider('/auth/sessions')); } catch (e) { if (context.mounted) toast(context, '$e', error: true); } }, child: const Text('Keluarkan')))]));
}

class _DeleteAccount extends ConsumerStatefulWidget {
  const _DeleteAccount();
  @override
  ConsumerState<_DeleteAccount> createState() => _DeleteAccountState();
}

class _DeleteAccountState extends ConsumerState<_DeleteAccount> {
  final _p = TextEditingController();
  @override
  void dispose() {
    _p.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Notice('Nama, kontak, alamat, foto, dan hasil pindai dihapus permanen. Angka layanan tetap ada di laporan wilayah tanpa menunjuk ke Anda. Tindakan ini tidak bisa dibatalkan.', kind: 'danger'), const Gap(16), PasswordField('Kata sandi', _p),
        BusyButton('Hapus akun saya', danger: true, () async { if (_p.text.isEmpty) throw ApiException('Masukkan kata sandi'); await ref.read(apiProvider).post('/users/me/delete', {'password': _p.text}); await ref.read(apiProvider).clear(); if (context.mounted) Navigator.pop(context); ref.invalidate(sessionProvider); }),
      ]);
}
