import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../shared/ui.dart';
import '../../theme/app_theme.dart';
import '../dashboard/citizen_shell.dart';
import '../pickup/new_pickup_page.dart';

class ResultPage extends ConsumerStatefulWidget {
  const ResultPage({super.key, required this.result, this.photo});
  final Json result;
  final Uint8List? photo;
  @override
  ConsumerState<ResultPage> createState() => _ResultPageState();
}

class _ResultPageState extends ConsumerState<ResultPage> {
  late Json r = widget.result;
  Future<void> _correct() async {
    final c = await pickWaste(context, title: 'Jenis yang benar');
    if (c == null) return;
    try {
      final n = asJson(await ref.read(apiProvider).patch('/waste/classification/${r['id']}', {'category': c.category, if (c.item != null) 'item': c.item}));
      if (mounted) setState(() => r = n);
    } catch (e) {
      if (mounted) toast(context, '$e', error: true);
    }
  }

  void _pickup() {
    ref.read(pickupDraft.notifier).state = PickupDraft(classification: r, photo: widget.photo);
    ref.read(citizenTab.notifier).state = 2;
    context.go('/home');
    Navigator.of(context).popUntil((x) => x.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final cat = r['category'] as Map?, item = r['item'] as Map?, code = cat?['code'] as String?, sure = r['message'] == null && cat != null, conf = ((r['confidence'] as num) * 100).round(), objects = asList(r['objects']);
    return Scaffold(
      appBar: AppBar(title: const Text('Hasil pindai')),
      body: PageBody(children: [
        ClipRRect(borderRadius: BorderRadius.circular(20), child: AspectRatio(aspectRatio: 4 / 3, child: _Boxes(photo: widget.photo, path: r['imageUrl'] as String?, objects: objects))), const Gap(20),
        Appear(child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          TweenAnimationBuilder<double>(tween: Tween(begin: reduceMotion(context) ? 1 : 0, end: 1), duration: const Duration(milliseconds: 600), curve: Curves.elasticOut, builder: (_, v, c) => Transform.scale(scale: v, child: c), child: BinIcon(code ?? 'RESIDU', size: 72, open: sure)), const Gap(16),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(cat == null ? 'Belum dikenali' : '${cat['name']}', style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.category[code] ?? AppColors.muted)), Text(item == null ? (cat == null ? 'Pilih kategori secara manual' : 'Jenis rinci belum pasti') : '${item['name']}', style: Theme.of(context).textTheme.headlineMedium)])),
        ])),
        if (r['message'] != null) Padding(padding: const EdgeInsets.only(top: 14), child: Notice('${r['message']}', kind: 'warning')),
        if (r['warning'] != null) Padding(padding: const EdgeInsets.only(top: 12), child: Notice('${r['warning']}', kind: 'danger')),
        if (r['mixed'] == true) const Padding(padding: EdgeInsets.only(top: 12), child: Notice('Ada lebih dari satu jenis sampah di foto ini. Pisahkan dulu sebelum dibuang.', kind: 'warning')),
        const Gap(18),
        if (r['status'] == 'DIKOREKSI') const InfoRow(Icons.edit_outlined, 'Sumber', 'Diperbaiki oleh Anda') else _Confidence(conf),
        if (r['recyclable'] != null) InfoRow(Icons.recycling, 'Potensi daur ulang', '${r['recyclable']}'),
        if (r['sorting'] != null) ...[const SectionTitle('Cara memilah', top: 18), Text('${r['sorting']}', style: const TextStyle(height: 1.55))], if (r['handling'] != null) ...[const SectionTitle('Penanganan', top: 18), Text('${r['handling']}', style: const TextStyle(height: 1.55))], if (r['education'] != null) ...[const SectionTitle('Tahukah Anda', top: 18), Text('${r['education']}', style: const TextStyle(height: 1.55))],
        if (objects.length > 1) ...[const SectionTitle('Benda di foto', top: 18), for (final o in objects) ListTile(contentPadding: EdgeInsets.zero, leading: BinIcon('${o['category'] ?? 'RESIDU'}', size: 34), title: Text('${o['name'] ?? 'Belum pasti'}'), trailing: Text(o['sure'] == true ? '${((o['confidence'] as num) * 100).round()}%' : 'ragu'))],
        const Gap(24), FilledButton.icon(onPressed: cat == null ? null : _pickup, icon: const Icon(Icons.local_shipping_outlined), label: Text(code == 'B3' ? 'Ajukan layanan khusus' : 'Jemput sampah ini')), const Gap(10), OutlinedButton.icon(onPressed: _correct, icon: const Icon(Icons.edit_outlined), label: Text(cat == null ? 'Pilih kategori' : 'Hasilnya salah? Perbaiki')), const Gap(14),
        Text('${r['disclaimer']}', textAlign: TextAlign.center, style: const TextStyle(color: AppColors.muted, fontSize: 13)),
      ]),
    );
  }
}

class _Confidence extends StatelessWidget {
  const _Confidence(this.pct);
  final int pct;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Row(children: [
        const Icon(Icons.speed, size: 20, color: AppColors.action), const Gap(12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('Tingkat keyakinan AI', style: TextStyle(fontSize: 12.5, color: AppColors.muted)), const Gap(5), ClipRRect(borderRadius: BorderRadius.circular(9), child: TweenAnimationBuilder<double>(tween: Tween(begin: 0, end: pct / 100), duration: reduceMotion(context) ? Duration.zero : const Duration(milliseconds: 800), curve: Curves.easeOutCubic, builder: (_, v, _) => LinearProgressIndicator(value: v, minHeight: 8, backgroundColor: AppColors.mint, color: AppColors.primary)))])), const Gap(14),
        CountUp(pct, format: (v) => '${v.round()}%', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
      ]));
}

/// Kotak benda yang ditemukan, digambar di atas foto.
class _Boxes extends ConsumerWidget {
  const _Boxes({this.photo, this.path, required this.objects});
  final Uint8List? photo;
  final String? path;
  final List<Json> objects;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ImageProvider? im = photo != null ? MemoryImage(photo!) : path != null ? NetworkImage(ref.watch(apiProvider).media(path)!) : null;
    if (im == null) return const ColoredBox(color: AppColors.mint, child: Center(child: Text('Foto sudah dihapus sesuai masa simpan')));
    return ColoredBox(color: const Color(0xFF0B2217), child: Center(child: _Sized(image: im, builder: (size) => FittedBox(child: SizedBox.fromSize(size: size, child: Stack(children: [
          Positioned.fill(child: Image(image: im, fit: BoxFit.fill, semanticLabel: 'Foto sampah')),
          for (final o in objects) if (o['box'] != null) Positioned(left: (o['box'] as List)[0] * size.width, top: (o['box'] as List)[1] * size.height, width: ((o['box'] as List)[2] - (o['box'] as List)[0]) * size.width, height: ((o['box'] as List)[3] - (o['box'] as List)[1]) * size.height, child: DecoratedBox(decoration: BoxDecoration(border: Border.all(color: AppColors.category[o['category']] ?? Colors.white, width: size.width / 130), borderRadius: BorderRadius.circular(size.width / 60)))),
        ]))))));
  }
}

class _Sized extends StatefulWidget {
  const _Sized({required this.image, required this.builder});
  final ImageProvider image;
  final Widget Function(Size) builder;
  @override
  State<_Sized> createState() => _SizedState();
}

class _SizedState extends State<_Sized> {
  Size? _s;
  @override
  void initState() {
    super.initState();
    widget.image.resolve(ImageConfiguration.empty).addListener(ImageStreamListener((i, _) { if (mounted) setState(() => _s = Size(i.image.width.toDouble(), i.image.height.toDouble())); }, onError: (_, _) {}));
  }

  @override
  Widget build(BuildContext context) => _s == null ? const SizedBox.expand() : widget.builder(_s!);
}

/// Memilih kategori dan jenis sampah secara manual.
Future<({String category, String? item, String name})?> pickWaste(BuildContext context, {String title = 'Pilih jenis sampah', bool Function(String category)? allow}) => openForm(context, title, Fetch('/waste/categories', (d) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final c in asList((d as Map)['categories']).where((c) => allow?.call(c['code'] as String) ?? true))
            Theme(data: Theme.of(context).copyWith(dividerColor: Colors.transparent), child: ExpansionTile(
              tilePadding: EdgeInsets.zero, leading: BinIcon(c['code'] as String, size: 40), title: Text('${c['name']}', style: const TextStyle(fontWeight: FontWeight.w700)), subtitle: Text('${(c['items'] as List).length} jenis', style: const TextStyle(fontSize: 13)),
              children: [Align(alignment: Alignment.centerLeft, child: Wrap(spacing: 8, runSpacing: 4, children: [ActionChip(label: const Text('Kategori saja'), onPressed: () => Navigator.pop(context, (category: c['code'] as String, item: null, name: c['name'] as String))), for (final i in asList(c['items'])) ActionChip(label: Text('${i['name']}'), onPressed: () => Navigator.pop(context, (category: c['code'] as String, item: i['code'] as String, name: i['name'] as String)))])), const Gap(10)],
            )),
        ])));

class GuidePage extends StatelessWidget {
  const GuidePage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Panduan memilah')),
        body: PageBody(children: [Fetch('/waste/categories', (d) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final c in asList((d as Map)['categories'])) ...[
            const Gap(6), Row(children: [BinIcon(c['code'] as String, size: 54, open: true), const Gap(14), Expanded(child: Text('${c['name']}', style: Theme.of(context).textTheme.headlineSmall))]), const Gap(8), Text('${c['guidance']}', style: const TextStyle(height: 1.5)),
            for (final i in asList(c['items'])) Theme(data: Theme.of(context).copyWith(dividerColor: Colors.transparent), child: ExpansionTile(tilePadding: EdgeInsets.zero, childrenPadding: const EdgeInsets.only(bottom: 12), expandedCrossAxisAlignment: CrossAxisAlignment.start, title: Text('${i['name']}', style: const TextStyle(fontWeight: FontWeight.w600)), subtitle: Text('Daur ulang: ${'${i['recyclable']}'.toLowerCase()}', style: const TextStyle(fontSize: 13)), children: [Text('${i['sorting']}', style: const TextStyle(height: 1.5)), const Gap(6), Text('${i['handling']}', style: const TextStyle(height: 1.5)), const Gap(6), Text('${i['education']}', style: const TextStyle(height: 1.5, color: AppColors.muted))])),
            const Divider(height: 28),
          ],
        ]))]),
      );
}
