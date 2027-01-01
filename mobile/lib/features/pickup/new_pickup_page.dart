import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart' hide Path;

import '../../core/format.dart';
import '../../core/providers.dart';
import '../../services/api.dart';
import '../../services/outbox.dart';
import '../../shared/map.dart';
import '../../shared/ui.dart';
import '../../theme/app_theme.dart';
import '../authentication/auth_pages.dart';
import '../dashboard/citizen_shell.dart';
import '../waste_scanner/result_page.dart';

class PickupDraft {
  const PickupDraft({this.classification, this.photo});
  final Json? classification;
  final Uint8List? photo;
}

final pickupDraft = StateProvider<PickupDraft?>((_) => null);

const services = [
  ('RUMAH_TANGGA', 'Rumah tangga', Icons.home_outlined, 'RESIDU'), ('ORGANIK', 'Organik', Icons.eco_outlined, 'ORGANIK'), ('ANORGANIK', 'Anorganik', Icons.inventory_2_outlined, 'ANORGANIK'), ('DAUR_ULANG', 'Daur ulang', Icons.recycling, 'ANORGANIK'), ('JUMLAH_BESAR', 'Jumlah besar', Icons.local_shipping_outlined, 'RESIDU'), ('KHUSUS', 'B3 / khusus', Icons.warning_amber_rounded, 'B3'),
];

class NewPickupPage extends ConsumerStatefulWidget {
  const NewPickupPage({super.key});
  @override
  ConsumerState<NewPickupPage> createState() => _NewPickupPageState();
}

class _NewPickupPageState extends ConsumerState<NewPickupPage> {
  final _form = GlobalKey<FormState>(), _addr = TextEditingController(), _note = TextEditingController(), _key = newKey();
  String _service = 'RUMAH_TANGGA', _category = 'RESIDU', _container = 'kresek_besar', _time = '09:00';
  int _count = 1;
  DateTime _date = DateTime.now().add(const Duration(days: 1));
  List<Uint8List> _photos = [];
  final _uploaded = <Uint8List, String>{};
  Json? _scan, _volume;
  LatLng? _point;
  String? _village, _district, _pointError;
  Timer? _wait;

  @override
  void initState() {
    super.initState();
    final d = ref.read(pickupDraft), home = ref.read(sessionProvider).valueOrNull?.addresses.firstOrNull;
    if (d?.classification != null) {
      _scan = d!.classification;
      _category = ((_scan!['category'] as Map?)?['code'] ?? 'RESIDU') as String;
      _service = _category == 'B3' ? 'KHUSUS' : _category == 'RESIDU' ? 'RUMAH_TANGGA' : _category;
    }
    if (home != null) _useAddress(home);
    WidgetsBinding.instance.addPostFrameCallback((_) { ref.read(pickupDraft.notifier).state = null; _estimate(); });
  }

  void _useAddress(Json a) {
    _addr.text = a['street'] as String;
    _village = a['villageId'] as String;
    _district = a['districtId'] as String;
    _point = a['lat'] == null ? null : LatLng((a['lat'] as num).toDouble(), (a['lng'] as num).toDouble());
  }

  @override
  void dispose() {
    _wait?.cancel();
    _addr.dispose();
    _note.dispose();
    super.dispose();
  }

  void _estimate() {
    _wait?.cancel();
    _wait = Timer(const Duration(milliseconds: 350), () async {
      try {
        final v = asJson(await ref.read(apiProvider).post('/waste/volume', {'category': _category, 'container': _container, 'count': _count}));
        if (mounted) setState(() => _volume = v);
      } on ApiException {
        if (mounted) setState(() => _volume = null);
      }
    });
  }

  Future<void> _send() async {
    final ok = _form.currentState!.validate();
    setState(() => _pointError = _point == null ? 'Tentukan titik penjemputan di peta' : null);
    if (!ok || _point == null) throw ApiException('Lengkapi isian yang ditandai merah');
    if (_volume == null) throw ApiException('Perkiraan volume belum tersedia. Coba sebentar lagi');
    final api = ref.read(apiProvider), ids = <String>[if (_scan?['imageId'] != null) _scan!['imageId'] as String];
    for (final p in _photos) {
      ids.add(_uploaded[p] ??= asJson(await api.upload('/files?purpose=permintaan', p))['id'] as String);
    }
    final r = asJson(await api.post('/pickups', {
      'serviceType': _service, 'category': _category, if (_scan != null) 'classificationId': _scan!['id'], 'imageIds': ids, 'volumeLiters': _volume!['liters'], 'lat': _point!.latitude, 'lng': _point!.longitude, 'address': _addr.text.trim(), 'villageId': _village, if (_note.text.trim().isNotEmpty) 'note': _note.text.trim(), 'date': ymd(_date), 'time': _time, 'clientKey': _key,
    }));
    ref.invalidate(fetchProvider);
    if (!mounted) return;
    await showSuccess(context, 'Permintaan terkirim', '${r['code']} menunggu persetujuan pengelola. Anda akan diberi kabar.', button: 'Lihat permintaan');
    if (!mounted) return;
    ref.read(citizenTab.notifier).state = 0;
    unawaited(context.push('/pickup/${r['id']}'));
  }

  @override
  Widget build(BuildContext context) {
    final addresses = ref.watch(sessionProvider).valueOrNull?.addresses ?? const [], v = _volume;
    return SafeArea(child: Form(key: _form, child: PageBody(children: [
      Text('Jemput sampah', style: Theme.of(context).textTheme.headlineMedium),
      if (_scan != null) Padding(padding: const EdgeInsets.only(top: 14), child: Sheet(padding: const EdgeInsets.all(12), child: Row(children: [NetPhoto(_scan!['imageUrl'] as String?, size: 58), const Gap(12), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('Dari hasil pindai', style: TextStyle(fontSize: 12.5, color: AppColors.muted)), Text('${(_scan!['item'] as Map?)?['name'] ?? (_scan!['category'] as Map?)?['name'] ?? '-'}', style: const TextStyle(fontWeight: FontWeight.w700))])), IconButton(tooltip: 'Lepas hasil pindai', icon: const Icon(Icons.close), onPressed: () => setState(() => _scan = null))]))),
      const SectionTitle('Jenis layanan', top: 20),
      Wrap(spacing: 8, runSpacing: 8, children: [for (final s in services) ChoiceChip(avatar: _service == s.$1 ? null : Icon(s.$3, size: 18, color: AppColors.action), label: Text(s.$2), selected: _service == s.$1, onSelected: (_) { setState(() { _service = s.$1; if (_scan == null || s.$1 == 'KHUSUS' || _category == 'B3') _category = s.$4; }); _estimate(); })]),
      const Gap(12),
      InkWell(borderRadius: BorderRadius.circular(14), onTap: () async { final c = await pickWaste(context, allow: (x) => (x == 'B3') == (_service == 'KHUSUS')); if (c != null) { setState(() => _category = c.category); _estimate(); } }, child: Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Row(children: [BinIcon(_category, size: 44, open: true), const Gap(12), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('Kategori sampah', style: TextStyle(fontSize: 12.5, color: AppColors.muted)), Text(const {'ORGANIK': 'Organik', 'ANORGANIK': 'Anorganik', 'RESIDU': 'Residu', 'B3': 'B3 dan limbah khusus'}[_category]!, style: const TextStyle(fontWeight: FontWeight.w700))])), const Text('Ubah', style: TextStyle(color: AppColors.action, fontWeight: FontWeight.w700))]))),
      if (_service == 'KHUSUS') const Padding(padding: EdgeInsets.only(top: 8), child: Notice('Simpan limbah B3 terpisah dan jangan dicampur. Jangan membuka, memecahkan, atau membakarnya.', kind: 'danger')),
      const SectionTitle('Perkiraan volume'),
      Fetch('/waste/categories', lines: 1, (d) => DropdownButtonFormField<String>(initialValue: _container, isExpanded: true, decoration: const InputDecoration(labelText: 'Wadah'), items: [for (final c in asList((d as Map)['containers'])) DropdownMenuItem(value: c['code'] as String, child: Text('${c['name']} (${angka(c['liters'] as num)} liter)'))], onChanged: (x) { setState(() => _container = x!); _estimate(); })), const Gap(12),
      Row(children: [const Expanded(child: Text('Jumlah wadah', style: TextStyle(fontWeight: FontWeight.w600))), IconButton.outlined(tooltip: 'Kurangi', onPressed: _count > 1 ? () { setState(() => _count--); _estimate(); } : null, icon: const Icon(Icons.remove)), SizedBox(width: 48, child: Text('$_count', textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800))), IconButton.outlined(tooltip: 'Tambah', onPressed: _count < 200 ? () { setState(() => _count++); _estimate(); } : null, icon: const Icon(Icons.add))]),
      if (v != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text('Sekitar ${angka(v['liters'] as num, 1)} liter (${angka(v['min'] as num)} sampai ${angka(v['max'] as num)}), kira-kira ${berat(v['kg'] as num)}. Ini perkiraan, bukan hasil timbangan.', style: const TextStyle(color: AppColors.muted, fontSize: 13.5))),
      const SectionTitle('Foto sampah'), PhotoStrip(photos: _photos, onChanged: (p) => setState(() => _photos = p), max: 3),
      const SectionTitle('Lokasi penjemputan'),
      if (addresses.length > 1) Padding(padding: const EdgeInsets.only(bottom: 12), child: Wrap(spacing: 8, children: [for (final a in addresses) ActionChip(avatar: const Icon(Icons.place_outlined, size: 18), label: Text('${a['label']}'), onPressed: () => setState(() => _useAddress(a)))])),
      LocationField(value: _point, error: _pointError, onChanged: (p) => setState(() { _point = p; _pointError = null; })), const Gap(12), VillagePicker(key: ValueKey('$_district'), district: _district, village: _village, onChanged: (x) => _village = x),
      Field('Alamat', _addr, lines: 2, capital: TextCapitalization.sentences, validator: minLength(5, 'Alamat minimal 5 huruf')),
      const SectionTitle('Waktu', top: 12),
      SizedBox(height: 78, child: ListView(scrollDirection: Axis.horizontal, children: [for (var i = 0; i < 14; i++) _Day(DateTime.now().add(Duration(days: i)), ymd(DateTime.now().add(Duration(days: i))) == ymd(_date), (d) => setState(() => _date = d))])), const Gap(12),
      Wrap(spacing: 8, runSpacing: 8, children: [for (final t in const ['07:00', '09:00', '11:00', '13:00', '15:00', '17:00']) ChoiceChip(label: Text(t.replaceAll(':', '.')), selected: _time == t, onSelected: (_) => setState(() => _time = t))]), const Gap(18),
      Field('Catatan untuk petugas', _note, lines: 2, hint: 'Opsional, misalnya patokan rumah'), const Gap(8), BusyButton('Kirim permintaan', _send, icon: Icons.send_outlined),
    ])));
  }
}

class _Day extends StatelessWidget {
  const _Day(this.d, this.on, this.onTap);
  final DateTime d;
  final bool on;
  final ValueChanged<DateTime> onTap;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.only(right: 8), child: Semantics(selected: on, button: true, label: tanggal(d), excludeSemantics: true, onTap: () => onTap(d), child: InkWell(borderRadius: BorderRadius.circular(14), onTap: () => onTap(d), child: AnimatedContainer(duration: const Duration(milliseconds: 180), width: 58, decoration: BoxDecoration(color: on ? AppColors.action : Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: on ? AppColors.action : AppColors.line)), child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [Text(hari[d.weekday - 1].substring(0, 3), style: TextStyle(fontSize: 12.5, color: on ? AppColors.mint : AppColors.muted)), Text('${d.day}', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: on ? Colors.white : AppColors.text)), Text(bulan[d.month - 1].substring(0, 3), style: TextStyle(fontSize: 11.5, color: on ? AppColors.mint : AppColors.muted))])))));
}
