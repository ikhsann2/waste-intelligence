import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../config/app_config.dart';
import '../../core/providers.dart';
import '../../services/api.dart';
import '../../shared/logo.dart';
import '../../shared/ui.dart';
import '../../theme/app_theme.dart';

class LoadingPage extends ConsumerWidget {
  const LoadingPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(sessionProvider);
    return Scaffold(body: Center(child: s.hasError ? EmptyState('${s.error}', icon: Icons.cloud_off_outlined, action: 'Coba lagi', onAction: () => ref.invalidate(sessionProvider)) : const CircularProgressIndicator()));
  }
}

/// Kerangka halaman masuk: pita kontur di atas, formulir di bawahnya. Di layar lebar menjadi dua kolom.
class AuthFrame extends StatelessWidget {
  const AuthFrame({super.key, required this.title, required this.subtitle, required this.children, this.back = true});
  final String title, subtitle;
  final List<Widget> children;
  final bool back;
  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final brand = LightStatusBar(child: Container(
      decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [AppColors.dark, Color(0xFF1F7F4D)])),
      child: CustomPaint(painter: const ContourPainter(), child: SafeArea(bottom: false, child: Padding(padding: EdgeInsets.fromLTRB(24, wide ? 40 : 18, 24, wide ? 40 : 54), child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: wide ? MainAxisAlignment.center : MainAxisAlignment.start, mainAxisSize: wide ? MainAxisSize.max : MainAxisSize.min, children: [
        if (back && !wide) IconButton(tooltip: 'Kembali', padding: EdgeInsets.zero, alignment: Alignment.centerLeft, onPressed: () => context.canPop() ? context.pop() : context.go('/login'), icon: const Icon(Icons.arrow_back, color: Colors.white)),
        Row(children: [Logo(size: wide ? 84 : 46, onDark: true), const Gap(12), Flexible(child: FittedBox(child: Wordmark(size: wide ? 34 : 21, onDark: true)))]),
        if (wide) const Padding(padding: EdgeInsets.only(top: 18), child: Text('Smarter Waste. Cleaner Future.', style: TextStyle(color: AppColors.mint, fontSize: 18))),
      ])))),
    ));
    final form = Container(
      decoration: BoxDecoration(color: AppColors.background, borderRadius: wide ? null : const BorderRadius.vertical(top: Radius.circular(28))),
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 32), alignment: wide ? Alignment.center : Alignment.topCenter,
      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 440), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [Text(title, style: Theme.of(context).textTheme.headlineMedium), const Gap(6), Text(subtitle, style: const TextStyle(color: AppColors.muted)), const Gap(22), ...children])),
    );
    if (wide) return Scaffold(body: Row(children: [Expanded(flex: 5, child: brand), Expanded(flex: 6, child: SingleChildScrollView(child: ConstrainedBox(constraints: BoxConstraints(minHeight: MediaQuery.sizeOf(context).height), child: Center(child: form))))]));
    return Scaffold(body: SingleChildScrollView(child: Column(children: [brand, Transform.translate(offset: const Offset(0, -28), child: SizedBox(width: double.infinity, child: form))])));
  }
}

class PasswordField extends StatefulWidget {
  const PasswordField(this.label, this.controller, {super.key, this.isNew = false, this.validator, this.onSubmitted});
  final String label;
  final TextEditingController controller;
  final bool isNew;
  final VoidCallback? onSubmitted;
  final String? Function(String)? validator;
  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _hide = true;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.only(bottom: 14), child: TextFormField(
        controller: widget.controller, obscureText: _hide, textInputAction: widget.onSubmitted == null ? null : TextInputAction.go, onFieldSubmitted: (_) => widget.onSubmitted?.call(), autofillHints: [widget.isNew ? AutofillHints.newPassword : AutofillHints.password], autovalidateMode: AutovalidateMode.onUserInteraction,
        validator: (v) => (widget.validator ?? (widget.isNew ? minLength(10, 'Minimal 10 karakter') : wajib))(v ?? ''),
        decoration: InputDecoration(labelText: widget.label, helperText: widget.isNew ? 'Minimal 10 karakter' : null, suffixIcon: IconButton(tooltip: _hide ? 'Tampilkan kata sandi' : 'Sembunyikan kata sandi', icon: Icon(_hide ? Icons.visibility_outlined : Icons.visibility_off_outlined), onPressed: () => setState(() => _hide = !_hide))),
      ));
}

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});
  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _form = GlobalKey<FormState>(), _button = GlobalKey<BusyButtonState>(), _email = TextEditingController(), _pass = TextEditingController();
  late final _server = TextEditingController(text: ref.read(apiProvider).server);
  @override
  void dispose() {
    for (final c in [_email, _pass, _server]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _login() async {
    if (!_form.currentState!.validate()) return;
    final api = ref.read(apiProvider);
    if (AppConfig.defaultServer.isEmpty) {
      final s = AppConfig.normalizeServer(_server.text);
      if (s == null) throw ApiException('Alamat server harus diawali https://');
      await api.setServer(s);
    }
    await ref.read(sessionProvider.notifier).open('/auth/login', {'email': _email.text.trim(), 'password': _pass.text});
  }

  @override
  Widget build(BuildContext context) => AuthFrame(back: false, title: 'Masuk', subtitle: 'Satu aplikasi untuk warga, petugas, dan pengelola.', children: [
        AutofillGroup(child: Form(key: _form, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (AppConfig.defaultServer.isEmpty) Field('Alamat server', _server, hint: 'Contoh: https://nama-aplikasi.com', type: TextInputType.url, validator: wajib),
          Field('Email atau nomor telepon', _email, type: TextInputType.emailAddress, autofill: const [AutofillHints.username], validator: wajib), PasswordField('Kata sandi', _pass, onSubmitted: () => _button.currentState?.run()),
          Align(alignment: Alignment.centerRight, child: TextButton(onPressed: () => context.push('/forgot'), child: const Text('Lupa kata sandi?'))), const Gap(6),
          BusyButton('Masuk', _login, key: _button),
        ]))),
        const Gap(12), OutlinedButton(onPressed: () => context.push('/register'), child: const Text('Daftar sebagai warga')), const Gap(4), TextButton(onPressed: () => context.push('/invitation'), child: const Text('Punya kode undangan pengelola?')),
      ]);
}

/// Pilihan kecamatan lalu kelurahan, dari data resmi di server.
class VillagePicker extends ConsumerStatefulWidget {
  const VillagePicker({super.key, required this.onChanged, this.district, this.village, this.warn = true});
  final void Function(String? village) onChanged;
  final String? district, village;
  final bool warn;
  @override
  ConsumerState<VillagePicker> createState() => _VillagePickerState();
}

class _VillagePickerState extends ConsumerState<VillagePicker> {
  late String? _d = widget.district, _v = widget.village;
  @override
  Widget build(BuildContext context) => Fetch('/regions/districts', lines: 2, (data) {
        final ds = asList(data), d = ds.where((x) => x['code'] == _d).firstOrNull;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          DropdownButtonFormField<String>(initialValue: d == null ? null : _d, isExpanded: true, decoration: const InputDecoration(labelText: 'Kecamatan'), validator: (v) => v == null ? 'Pilih kecamatan' : null, items: [for (final x in ds) DropdownMenuItem(value: x['code'] as String, child: Text('${x['name']}'))], onChanged: (v) { setState(() { _d = v; _v = null; }); widget.onChanged(null); }),
          if (widget.warn && d != null && d['served'] != true) const Padding(padding: EdgeInsets.only(top: 10), child: Notice('Kecamatan ini belum dilayani pengangkutan. Anda tetap bisa mendaftar dan memakai pemindai AI.', kind: 'warning')), const Gap(14),
          if (_d != null) Fetch('/regions/districts/$_d/villages', lines: 1, (vs) { final list = asList(vs); return DropdownButtonFormField<String>(key: ValueKey(_d), initialValue: list.any((x) => x['code'] == _v) ? _v : null, isExpanded: true, decoration: const InputDecoration(labelText: 'Kelurahan'), validator: (v) => v == null ? 'Pilih kelurahan' : null, items: [for (final x in list) DropdownMenuItem(value: x['code'] as String, child: Text('${x['name']}'))], onChanged: (v) { _v = v; widget.onChanged(v); }); })
          else DropdownButtonFormField<String>(decoration: const InputDecoration(labelText: 'Kelurahan', helperText: 'Pilih kecamatan dulu'), validator: (_) => null, items: const [], onChanged: null),
          const Gap(14),
        ]);
      });
}

class RegisterPage extends ConsumerStatefulWidget {
  const RegisterPage({super.key});
  @override
  ConsumerState<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends ConsumerState<RegisterPage> {
  final _form = GlobalKey<FormState>(), _name = TextEditingController(), _phone = TextEditingController(), _email = TextEditingController(), _pass = TextEditingController(), _addr = TextEditingController();
  String? _village;
  bool _agree = false;
  @override
  void dispose() {
    for (final c in [_name, _phone, _email, _pass, _addr]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) throw ApiException('Periksa kembali isian yang ditandai merah');
    if (!_agree) throw ApiException('Setujui kebijakan privasi untuk melanjutkan');
    await ref.read(sessionProvider.notifier).open('/auth/register', {'fullName': _name.text.trim(), 'phone': _phone.text.trim(), 'email': _email.text.trim(), 'password': _pass.text, 'address': _addr.text.trim(), 'villageId': _village, 'acceptPrivacy': true});
  }

  @override
  Widget build(BuildContext context) => AuthFrame(title: 'Daftar', subtitle: 'Akun warga gratis. Petugas dan pengelola dibuatkan oleh organisasinya.', children: [
        Form(key: _form, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Field('Nama lengkap', _name, capital: TextCapitalization.words, autofill: const [AutofillHints.name], validator: minLength(3, 'Nama minimal 3 huruf')), Field('Nomor telepon', _phone, type: TextInputType.phone, autofill: const [AutofillHints.telephoneNumber], validator: validPhone), Field('Email', _email, type: TextInputType.emailAddress, autofill: const [AutofillHints.email], validator: validEmail),
          PasswordField('Buat kata sandi', _pass, isNew: true), VillagePicker(onChanged: (v) => _village = v), Field('Alamat lengkap', _addr, lines: 2, hint: 'Nama jalan, nomor rumah, RT/RW', capital: TextCapitalization.sentences, validator: minLength(5, 'Alamat minimal 5 huruf')),
          CheckboxListTile(contentPadding: EdgeInsets.zero, controlAffinity: ListTileControlAffinity.leading, value: _agree, onChanged: (v) => setState(() => _agree = v ?? false), title: const Text('Saya setuju data saya dipakai untuk layanan pengangkutan sampah', style: TextStyle(fontSize: 14))),
          Align(alignment: Alignment.centerLeft, child: TextButton(onPressed: () => showPrivacy(context), child: const Text('Baca kebijakan privasi'))), const Gap(8), BusyButton('Buat akun', _submit),
        ])),
      ]);
}

void showPrivacy(BuildContext context) => openForm<void>(context, 'Kebijakan privasi', const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _P('Data yang dikumpulkan', 'Nama, nomor telepon, email, alamat, titik penjemputan, foto sampah, dan riwayat layanan.'), _P('Untuk apa', 'Menjemput sampah, menindaklanjuti laporan, menghubungi Anda, dan menyusun statistik wilayah.'), _P('Siapa yang melihat', 'Pengelola di wilayah Anda. Petugas hanya melihat permintaan yang ditugaskan kepadanya.'),
      _P('Lokasi', 'Lokasi Anda dibaca hanya saat Anda memilih titik. Lokasi petugas dibagikan hanya selama tugas berjalan, dan hanya posisi terakhir yang disimpan.'), _P('Foto', 'Titik GPS tersembunyi di dalam foto dihapus. Foto disimpan terenkripsi. Foto pindai yang tidak dipakai dihapus setelah 30 hari.'),
      _P('Hak Anda', 'Anda bisa mengubah data, mencabut sesi, dan menghapus akun kapan saja dari menu Profil, sesuai UU Nomor 27 Tahun 2022 tentang Pelindungan Data Pribadi.'),
    ]));

class _P extends StatelessWidget {
  const _P(this.t, this.b);
  final String t, b;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.only(bottom: 14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(t, style: const TextStyle(fontWeight: FontWeight.w700)), Text(b, style: const TextStyle(color: AppColors.muted, height: 1.5))]));
}

class ForgotPage extends ConsumerStatefulWidget {
  const ForgotPage({super.key});
  @override
  ConsumerState<ForgotPage> createState() => _ForgotPageState();
}

class _ForgotPageState extends ConsumerState<ForgotPage> {
  final _form = GlobalKey<FormState>(), _email = TextEditingController(), _code = TextEditingController(), _pass = TextEditingController();
  String? _message;
  @override
  void dispose() {
    for (final c in [_email, _code, _pass]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _send() async {
    if (validEmail(_email.text.trim()) != null) throw ApiException('Alamat email tidak valid');
    final r = asJson(await ref.read(apiProvider).post('/auth/forgot-password', {'email': _email.text.trim()}));
    setState(() => _message = r['message'] as String);
  }

  Future<void> _reset() async {
    if (!_form.currentState!.validate()) return;
    await ref.read(apiProvider).post('/auth/reset-password', {'email': _email.text.trim(), 'code': _code.text.trim(), 'newPassword': _pass.text});
    if (!mounted) return;
    toast(context, 'Kata sandi baru tersimpan. Silakan masuk');
    context.go('/login');
  }

  @override
  Widget build(BuildContext context) => AuthFrame(title: 'Atur ulang kata sandi', subtitle: 'Minta kode, lalu buat kata sandi baru.', children: [
        Form(key: _form, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Field('Email', _email, type: TextInputType.emailAddress, validator: validEmail), BusyButton('Minta kode', _send, outlined: true), if (_message != null) Padding(padding: const EdgeInsets.only(top: 12), child: Notice(_message!)), const Gap(22),
          Field('Kode', _code, capital: TextCapitalization.characters, validator: minLength(6, 'Masukkan kode')), PasswordField('Kata sandi baru', _pass, isNew: true), BusyButton('Simpan kata sandi', _reset),
        ])),
      ]);
}

class InvitationPage extends ConsumerStatefulWidget {
  const InvitationPage({super.key});
  @override
  ConsumerState<InvitationPage> createState() => _InvitationPageState();
}

class _InvitationPageState extends ConsumerState<InvitationPage> {
  final _form = GlobalKey<FormState>(), _email = TextEditingController(), _code = TextEditingController(), _name = TextEditingController(), _phone = TextEditingController(), _pass = TextEditingController();
  @override
  void dispose() {
    for (final c in [_email, _code, _name, _phone, _pass]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _go() async {
    if (!_form.currentState!.validate()) return;
    await ref.read(sessionProvider.notifier).open('/auth/invitation/accept', {'email': _email.text.trim(), 'code': _code.text.trim(), 'fullName': _name.text.trim(), 'phone': _phone.text.trim(), 'password': _pass.text});
  }

  @override
  Widget build(BuildContext context) => AuthFrame(title: 'Terima undangan', subtitle: 'Untuk pengelola, pemerintah daerah, dan pengelola bank sampah.', children: [
        Form(key: _form, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Field('Email yang diundang', _email, type: TextInputType.emailAddress, validator: validEmail), Field('Kode undangan', _code, capital: TextCapitalization.characters, validator: minLength(8, 'Kode undangan 12 karakter')), Field('Nama lengkap', _name, capital: TextCapitalization.words, validator: minLength(3, 'Nama minimal 3 huruf')), Field('Nomor telepon', _phone, type: TextInputType.phone, validator: validPhone), PasswordField('Buat kata sandi', _pass, isNew: true), BusyButton('Aktifkan akun', _go)])),
      ]);
}

class ChangePasswordPage extends ConsumerStatefulWidget {
  const ChangePasswordPage({super.key});
  @override
  ConsumerState<ChangePasswordPage> createState() => _ChangePasswordPageState();
}

class _ChangePasswordPageState extends ConsumerState<ChangePasswordPage> {
  final _form = GlobalKey<FormState>(), _old = TextEditingController(), _new = TextEditingController(), _again = TextEditingController();
  @override
  void dispose() {
    for (final c in [_old, _new, _again]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final first = ref.read(sessionProvider).valueOrNull?.mustChangePassword ?? false;
    await ref.read(apiProvider).post('/auth/password', {'currentPassword': _old.text, 'newPassword': _new.text});
    await ref.read(sessionProvider.notifier).reload();
    if (!mounted) return;
    toast(context, 'Kata sandi diganti. Perangkat lain dikeluarkan');
    if (!first && context.canPop()) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final first = ref.watch(sessionProvider).valueOrNull?.mustChangePassword ?? false;
    return AuthFrame(back: !first, title: first ? 'Buat kata sandi Anda' : 'Ganti kata sandi', subtitle: first ? 'Kata sandi awal hanya untuk masuk pertama kali.' : 'Perangkat lain akan dikeluarkan.', children: [
      Form(key: _form, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [PasswordField(first ? 'Kata sandi awal' : 'Kata sandi sekarang', _old), PasswordField('Kata sandi baru', _new, isNew: true), PasswordField('Ulangi kata sandi baru', _again, validator: (v) => v == _new.text ? null : 'Tidak sama'), BusyButton('Simpan', _save), if (first) TextButton(onPressed: () => ref.read(sessionProvider.notifier).logout(), child: const Text('Keluar'))])),
    ]);
  }
}
