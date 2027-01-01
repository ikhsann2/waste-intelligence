import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:url_launcher/url_launcher.dart';

import '../../core/format.dart';
import '../../core/providers.dart';
import '../../shared/map.dart';
import '../../shared/ui.dart';
import '../../theme/app_theme.dart';
import '../admin/request_actions.dart';

Future<void> call(BuildContext context, String? phone) async { if (phone == null || !await launchUrl(Uri.parse('tel:+$phone'))) { if (context.mounted) toast(context, 'Aplikasi telepon tidak tersedia', error: true); } }

class PickupPage extends ConsumerWidget {
  const PickupPage(this.id, {super.key});
  final String id;

  Future<void> _act(WidgetRef ref, String path, [Json body = const {}]) async { await ref.read(apiProvider).post('/pickups/$id/$path', body); ref.invalidate(fetchProvider); }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final staff = ref.watch(sessionProvider).valueOrNull?.isStaff ?? false;
    return Scaffold(
      appBar: AppBar(title: const Text('Detail penjemputan')),
      body: PageBody(children: [Fetch('/pickups/$id', lines: 6, (d) {
        final p = asJson(d), can = asJson(p['can']), w = p['worker'] as Map?, live = ref.watch(liveLocationProvider)[id] ?? (w?['location'] as Map?), at = LatLng((p['lat'] as num).toDouble(), (p['lng'] as num).toDouble()), track = live == null || !['MENUJU_LOKASI', if (staff) ...['TIBA', 'PROSES']].contains(p['status']) ? null : LatLng((live['lat'] as num).toDouble(), (live['lng'] as num).toDouble()), images = asList(p['images']);
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [Expanded(child: Text('${p['statusText']}', style: Theme.of(context).textTheme.headlineSmall)), Text('${p['code']}', style: const TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600))]), const Gap(14), PickupProgress('${p['status']}'), if (p['statusNote'] != null) Padding(padding: const EdgeInsets.only(top: 10), child: Notice('${p['statusNote']}', kind: ['GAGAL', 'DITOLAK'].contains(p['status']) ? 'danger' : 'warning')), const Gap(18),
          ClipRRect(borderRadius: BorderRadius.circular(18), child: SizedBox(height: 210, child: MapView(key: ValueKey(track == null), fit: track == null ? [at] : [at, track], zoom: 15.5, markers: [pin(at, Icons.delete_outline, AppColors.danger, label: 'Titik penjemputan'), if (track != null) pin(track, Icons.local_shipping, AppColors.action, label: 'Petugas', pulse: true)]))),
          if (track != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text('Posisi petugas ${lalu(live!['at'] as String?)}. Berhenti dibagikan setelah petugas tiba.', style: const TextStyle(fontSize: 13, color: AppColors.muted))),
          if (w != null) ...[const Gap(16), Row(children: [Avatar(w['name'] as String?, w['photoUrl'] as String?, size: 50), const Gap(14), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${w['name']}', style: const TextStyle(fontWeight: FontWeight.w700)), Text([w['employeeNo'], w['vehicle']].whereType<String>().join(' · '), style: const TextStyle(color: AppColors.muted, fontSize: 13.5))])), if (w['phone'] != null) IconButton.filledTonal(tooltip: 'Telepon petugas', onPressed: () => call(context, w['phone'] as String), icon: const Icon(Icons.call_outlined))])],
          const SectionTitle('Rincian'),
          if (staff) InfoRow(Icons.person_outline, 'Pemohon', '${(p['requester'] as Map)['name']}', onTap: (p['requester'] as Map)['phone'] == null ? null : () => call(context, (p['requester'] as Map)['phone'] as String)),
          InfoRow(Icons.event, p['scheduledDate'] == null ? 'Jadwal yang diminta' : 'Jadwal', p['scheduledDate'] == null ? '${tanggalIso(p['preferredDate'] as String)}, ${p['preferredTime']}' : '${tanggalIso(p['scheduledDate'] as String)}, ${p['scheduledTime']}'), InfoRow(Icons.category_outlined, 'Layanan', '${p['serviceText']}, ${(p['category'] as Map)['name']}'), InfoRow(Icons.place_outlined, 'Alamat', '${p['address']}, ${p['village']}, ${p['district']}'),
          InfoRow(Icons.scale_outlined, p['actualKg'] == null ? 'Perkiraan' : 'Berat timbangan', p['actualKg'] == null ? '${angka(p['volumeLiters'] as num)} liter, sekitar ${berat(p['estimatedKg'] as num)}' : berat(p['actualKg'] as num)), if (p['note'] != null) InfoRow(Icons.notes, 'Catatan', '${p['note']}'),
          if (images.isNotEmpty) ...[const SectionTitle('Foto'), SizedBox(height: 132, child: ListView(scrollDirection: Axis.horizontal, children: [for (final i in images) Padding(padding: const EdgeInsets.only(right: 10), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [NetPhoto(i['url'] as String?, size: 104), const Gap(4), Text(const {'PERMINTAAN': 'Dari warga', 'SEBELUM': 'Sebelum', 'SESUDAH': 'Sesudah', 'KENDALA': 'Kendala'}[i['kind']] ?? '', style: const TextStyle(fontSize: 12.5, color: AppColors.muted))]))]))],
          if (staff) RequestActions(p),
          if (can['rate'] == true) ...[const Gap(20), _Rate((s, c) => _act(ref, 'rating', {'stars': s, if (c.isNotEmpty) 'comment': c}))], if (p['rating'] != null) Padding(padding: const EdgeInsets.only(top: 16), child: InfoRow(Icons.star_outline, staff ? 'Nilai dari warga' : 'Nilai dari Anda', '${(p['rating'] as Map)['stars']} dari 5${(p['rating'] as Map)['comment'] == null ? '' : ', "${(p['rating'] as Map)['comment']}"'}')),
          const SectionTitle('Perjalanan'), Timeline(asList(p['timeline'])),
          if (can['reschedule'] == true) BusyButton('Ajukan jadwal lain', outlined: true, icon: Icons.update, () async { final s = await pickSlot(context); if (s != null) { await _act(ref, 'reschedule', {'date': s.date, 'time': s.time}); if (context.mounted) toast(context, 'Jadwal baru diajukan'); } }),
          if (can['cancel'] == true) ...[const Gap(10), BusyButton('Batalkan permintaan', outlined: true, danger: true, () async { if (await confirm(context, 'Batalkan permintaan?', 'Petugas tidak akan datang. Anda bisa membuat permintaan baru kapan saja.', yes: 'Batalkan', danger: true)) await _act(ref, 'cancel'); })],
          if (!staff && p['org'] is Map && (p['org'] as Map)['phone'] != null) Padding(padding: const EdgeInsets.only(top: 8), child: TextButton.icon(onPressed: () => call(context, '${(p['org'] as Map)['phone']}'.replaceAll(RegExp(r'\D'), '')), icon: const Icon(Icons.support_agent), label: const Text('Hubungi pengelola'))),
        ]);
      })]),
    );
  }
}

Future<({String date, String time})?> pickSlot(BuildContext context) async {
  final d = await showDatePicker(context: context, initialDate: DateTime.now().add(const Duration(days: 1)), firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 60)));
  if (d == null || !context.mounted) return null;
  final t = await showTimePicker(context: context, initialTime: const TimeOfDay(hour: 9, minute: 0), builder: (c, w) => MediaQuery(data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true), child: w!));
  return t == null ? null : (date: ymd(d), time: '${two(t.hour)}:${two(t.minute)}');
}

class _Rate extends StatefulWidget {
  const _Rate(this.onSend);
  final Future<void> Function(int, String) onSend;
  @override
  State<_Rate> createState() => _RateState();
}

class _RateState extends State<_Rate> {
  int _s = 0;
  final _c = TextEditingController();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Sheet(color: AppColors.soft, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('Bagaimana kerja petugas?', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [for (var i = 1; i <= 5; i++) IconButton(tooltip: '$i bintang', iconSize: 38, onPressed: () => setState(() => _s = i), icon: AnimatedScale(scale: i <= _s ? 1.1 : 1, duration: const Duration(milliseconds: 160), child: Icon(i <= _s ? Icons.star_rounded : Icons.star_outline_rounded, color: i <= _s ? const Color(0xFFE09B00) : AppColors.muted)))]),
        if (_s > 0) ...[Field('Komentar (opsional)', _c, lines: 2), BusyButton('Kirim nilai', () => widget.onSend(_s, _c.text.trim()))],
      ]));
}
