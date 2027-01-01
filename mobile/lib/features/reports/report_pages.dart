import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart' hide Path;

import '../../core/format.dart';
import '../../core/providers.dart';
import '../../services/api.dart';
import '../../shared/map.dart';
import '../../shared/ui.dart';
import '../../theme/app_theme.dart';
import '../admin/request_actions.dart';
import '../authentication/auth_pages.dart';

const reportKinds = {'MENUMPUK': ('Sampah menumpuk', Icons.layers_outlined), 'LIAR': ('Sampah liar', Icons.delete_sweep_outlined), 'PEMBUANGAN_ILEGAL': ('Pembuangan ilegal', Icons.gavel_outlined), 'TEMPAT_PENUH': ('Tempat sampah penuh', Icons.delete_outline), 'SUNGAI': ('Sampah di sungai', Icons.water_outlined), 'FASILITAS_UMUM': ('Di fasilitas umum', Icons.park_outlined), 'LAINNYA': ('Lainnya', Icons.more_horiz)};

class NewReportPage extends ConsumerStatefulWidget {
  const NewReportPage({super.key});
  @override
  ConsumerState<NewReportPage> createState() => _NewReportPageState();
}

class _NewReportPageState extends ConsumerState<NewReportPage> {
  final _form = GlobalKey<FormState>(), _desc = TextEditingController(), _addr = TextEditingController(), _uploaded = <Uint8List, String>{};
  List<Uint8List> _photos = [];
  LatLng? _point;
  String _kind = 'MENUMPUK';
  late String? _village = _home?['villageId'] as String?;
  DateTime _when = DateTime.now();
  Json? get _home => ref.read(sessionProvider).valueOrNull?.addresses.firstOrNull;
  @override
  void dispose() {
    _desc.dispose();
    _addr.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_photos.isEmpty) throw ApiException('Lampirkan minimal satu foto');
    if (_point == null) throw ApiException('Tentukan titik lokasi di peta');
    if (!_form.currentState!.validate()) throw ApiException('Lengkapi isian yang ditandai merah');
    final api = ref.read(apiProvider), ids = <String>[];
    for (final p in _photos) {
      ids.add(_uploaded[p] ??= asJson(await api.upload('/files?purpose=laporan', p))['id'] as String);
    }
    final r = asJson(await api.post('/reports', {'kind': _kind, 'description': _desc.text.trim(), if (_addr.text.trim().isNotEmpty) 'address': _addr.text.trim(), 'villageId': _village, 'lat': _point!.latitude, 'lng': _point!.longitude, 'occurredAt': _when.toUtc().toIso8601String(), 'imageIds': ids}));
    ref.invalidate(fetchProvider);
    if (!mounted) return;
    await showSuccess(context, 'Laporan terkirim', 'Terima kasih. ${r['code']} akan diperiksa pengelola, dan Anda diberi kabar tindak lanjutnya.');
    if (mounted) context.pushReplacement('/report/${r['id']}');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Lapor masalah kebersihan')),
        body: Form(key: _form, child: PageBody(children: [
          PhotoStrip(photos: _photos, max: 5, onChanged: (p) => setState(() => _photos = p)), const SectionTitle('Jenis masalah'),
          Wrap(spacing: 8, runSpacing: 8, children: [for (final k in reportKinds.entries) ChoiceChip(avatar: _kind == k.key ? null : Icon(k.value.$2, size: 18, color: AppColors.action), label: Text(k.value.$1), selected: _kind == k.key, onSelected: (_) => setState(() => _kind = k.key))]),
          const SectionTitle('Lokasi'), LocationField(value: _point, onChanged: (p) => setState(() => _point = p)), const Gap(12), VillagePicker(district: _home?['districtId'] as String?, village: _village, onChanged: (v) => _village = v), Field('Patokan', _addr, hint: 'Opsional, misalnya di samping jembatan'),
          Field('Ceritakan kondisinya', _desc, lines: 4, capital: TextCapitalization.sentences, validator: minLength(10, 'Jelaskan minimal 10 huruf')),
          InfoRow(Icons.schedule, 'Waktu kejadian', waktu(_when.toIso8601String()), onTap: () async { final d = await showDatePicker(context: context, initialDate: _when, firstDate: DateTime.now().subtract(const Duration(days: 29)), lastDate: DateTime.now()); if (d != null) setState(() { final n = DateTime.now(); _when = DateUtils.isSameDay(d, n) ? n : DateTime(d.year, d.month, d.day, 12); }); }), const Gap(14),
          const Notice('Hindari wajah orang dan pelat nomor di foto. Laporkan kondisinya, bukan orangnya.'), const Gap(16), BusyButton('Kirim laporan', _send, icon: Icons.send_outlined),
        ])),
      );
}

class ReportPage extends ConsumerWidget {
  const ReportPage(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
        appBar: AppBar(title: const Text('Detail laporan')),
        body: PageBody(children: [Fetch('/reports/$id', lines: 6, (d) {
          final r = asJson(d), at = LatLng((r['lat'] as num).toDouble(), (r['lng'] as num).toDouble()), proof = asList(r['proof']), staff = ref.watch(sessionProvider).valueOrNull?.can('report.manage') ?? false;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(height: 210, child: ListView(scrollDirection: Axis.horizontal, children: [for (final i in asList(r['images'])) Padding(padding: const EdgeInsets.only(right: 10), child: NetPhoto(i['url'] as String?, size: 280, height: 210, radius: 18))])), const Gap(18),
            Text('${r['kindText']}', style: Theme.of(context).textTheme.headlineSmall), Text('${r['code']} · ${waktu(r['occurredAt'] as String)}', style: const TextStyle(color: AppColors.muted)), const Gap(10), Align(alignment: Alignment.centerLeft, child: StatusPill('${r['status']}', '${r['statusText']}')), const Gap(14), Text('${r['description']}', style: const TextStyle(height: 1.55)), if (r['adminNote'] != null) Padding(padding: const EdgeInsets.only(top: 12), child: Notice('Dari pengelola: ${r['adminNote']}')), const Gap(16),
            ClipRRect(borderRadius: BorderRadius.circular(18), child: SizedBox(height: 180, child: MapView(center: at, zoom: 16, markers: [pin(at, Icons.campaign_outlined, AppColors.danger)]))), const Gap(8), InfoRow(Icons.place_outlined, 'Lokasi', [r['address'], r['village'], r['district']].whereType<String>().join(', ')), if (staff && r['reporter'] != null) InfoRow(Icons.person_outline, 'Pelapor', '${(r['reporter'] as Map)['name']}'), if ((r['pickup'] as Map?)?['worker'] != null) InfoRow(Icons.badge_outlined, 'Petugas', '${(r['pickup'] as Map)['worker']}'),
            if (proof.isNotEmpty) ...[const SectionTitle('Bukti penanganan'), Wrap(spacing: 10, runSpacing: 10, children: [for (final i in proof) Column(crossAxisAlignment: CrossAxisAlignment.start, children: [NetPhoto(i['url'] as String?, size: 140), const Gap(4), Text(i['kind'] == 'SESUDAH' ? 'Sesudah' : 'Sebelum', style: const TextStyle(fontSize: 12.5, color: AppColors.muted))])])],
            if (staff) ReportActions(r),
          ]);
        })]),
      );
}
