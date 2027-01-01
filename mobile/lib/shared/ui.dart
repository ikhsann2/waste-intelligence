import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/format.dart';
import '../core/providers.dart';
import '../services/files.dart';
import '../theme/app_theme.dart';
import 'logo.dart';

bool reduceMotion(BuildContext context) => MediaQuery.disableAnimationsOf(context);
void toast(BuildContext context, String text, {bool error = false}) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Row(children: [Icon(error ? Icons.error_outline : Icons.check_circle_outline, color: error ? const Color(0xFFFFB4AB) : AppColors.light), const SizedBox(width: 12), Expanded(child: Text(text))])));

class Gap extends StatelessWidget {
  const Gap(this.size, {super.key});
  final double size;
  @override
  Widget build(BuildContext context) => SizedBox(width: size, height: size);
}

const statusColors = {
  'MENUNGGU': AppColors.warning, 'DISETUJUI': AppColors.info, 'DITUGASKAN': AppColors.info, 'MENUJU_LOKASI': AppColors.action, 'TIBA': AppColors.action, 'PROSES': AppColors.action, 'SELESAI': AppColors.dark, 'GAGAL': AppColors.danger, 'JADWAL_ULANG': AppColors.warning, 'DIBATALKAN': AppColors.neutral, 'DITOLAK': AppColors.danger,
  'BARU': AppColors.warning, 'TERVERIFIKASI': AppColors.info, 'DITANGANI': AppColors.action, 'DIAJUKAN': AppColors.warning, 'DITERIMA': AppColors.dark,
};
const statusIcons = {
  'MENUNGGU': Icons.hourglass_empty, 'DISETUJUI': Icons.event_available, 'DITUGASKAN': Icons.badge_outlined, 'MENUJU_LOKASI': Icons.local_shipping_outlined, 'TIBA': Icons.place_outlined, 'PROSES': Icons.recycling, 'SELESAI': Icons.check_circle_outline, 'GAGAL': Icons.error_outline, 'JADWAL_ULANG': Icons.update, 'DIBATALKAN': Icons.block, 'DITOLAK': Icons.cancel_outlined,
  'BARU': Icons.fiber_new_outlined, 'TERVERIFIKASI': Icons.verified_outlined, 'DITANGANI': Icons.cleaning_services_outlined, 'DIAJUKAN': Icons.hourglass_empty, 'DITERIMA': Icons.check_circle_outline,
};

class StatusPill extends StatelessWidget {
  const StatusPill(this.status, this.label, {super.key});
  final String status, label;
  @override
  Widget build(BuildContext context) {
    final c = statusColors[status] ?? AppColors.neutral;
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 4, 10, 4), decoration: BoxDecoration(color: c.withValues(alpha: .11), borderRadius: BorderRadius.circular(99)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(statusIcons[status] ?? Icons.circle_outlined, size: 15, color: c), const Gap(5), Flexible(child: Text(label, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color.lerp(c, AppColors.text, .35))))]),
    );
  }
}

/// Permukaan putih untuk isi yang memang satu kesatuan. Dipakai hemat; daftar cukup memakai garis pemisah.
class Sheet extends StatelessWidget {
  const Sheet({super.key, required this.child, this.padding = const EdgeInsets.all(18), this.color = Colors.white, this.onTap});
  final Widget child;
  final EdgeInsets padding;
  final Color color;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Material(color: color, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: color == Colors.white ? AppColors.line : Colors.transparent)), clipBehavior: Clip.antiAlias, child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)));
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.action, this.onAction, this.top = 26});
  final String text;
  final String? action;
  final VoidCallback? onAction;
  final double top;
  @override
  Widget build(BuildContext context) => Padding(padding: EdgeInsets.only(top: top, bottom: 10), child: Row(children: [Expanded(child: Semantics(header: true, child: Text(text, style: Theme.of(context).textTheme.titleLarge))), if (action != null) TextButton(onPressed: onAction, child: Text(action!))]));
}

class Notice extends StatelessWidget {
  const Notice(this.text, {super.key, this.kind = 'info', this.action, this.onAction});
  final String text, kind;
  final String? action;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) {
    final (c, i) = switch (kind) { 'danger' => (AppColors.danger, Icons.warning_amber_rounded), 'warning' => (AppColors.warning, Icons.info_outline), _ => (AppColors.action, Icons.info_outline) };
    return Container(
      width: double.infinity, padding: const EdgeInsets.fromLTRB(14, 12, 14, 12), decoration: BoxDecoration(color: c.withValues(alpha: .09), borderRadius: BorderRadius.circular(12)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(i, color: c, size: 20), const Gap(10), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(text, style: const TextStyle(height: 1.4)), if (action != null) TextButton(style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 36)), onPressed: onAction, child: Text(action!))]))]),
    );
  }
}

/// Tombol yang menampilkan proses dan tidak bisa ditekan dua kali. Kesalahan langsung tampil sebagai pemberitahuan.
class BusyButton extends StatefulWidget {
  const BusyButton(this.label, this.onPressed, {super.key, this.icon, this.outlined = false, this.danger = false, this.enabled = true});
  final String label;
  final Future<void> Function() onPressed;
  final IconData? icon;
  final bool outlined, danger, enabled;
  @override
  State<BusyButton> createState() => BusyButtonState();
}

class BusyButtonState extends State<BusyButton> {
  bool _busy = false;
  /// Dipakai tombol dan tombol Enter di kolom terakhir.
  Future<void> run() async {
    if (_busy || !widget.enabled) return;
    setState(() => _busy = true);
    try {
      await widget.onPressed();
    } catch (e) {
      if (mounted) toast(context, '$e', error: true);
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final child = AnimatedSwitcher(duration: const Duration(milliseconds: 180), child: _busy ? const SizedBox(key: ValueKey(1), width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white)) : Row(key: const ValueKey(0), mainAxisSize: MainAxisSize.min, children: [if (widget.icon != null) ...[Icon(widget.icon, size: 20), const Gap(8)], Flexible(child: Text(widget.label, textAlign: TextAlign.center))]));
    final tap = _busy || !widget.enabled ? null : run;
    if (widget.outlined) return OutlinedButton(onPressed: tap, style: widget.danger ? OutlinedButton.styleFrom(foregroundColor: AppColors.danger, side: const BorderSide(color: Color(0xFFE7B9B5))) : null, child: _busy ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4)) : child);
    return FilledButton(onPressed: tap, style: _busy ? FilledButton.styleFrom(disabledBackgroundColor: AppColors.action, disabledForegroundColor: Colors.white) : widget.danger ? FilledButton.styleFrom(backgroundColor: AppColors.danger) : null, child: child);
  }
}

/// Muncul dengan pudar dan geser pelan. Dimatikan bila gerak dikurangi.
class Appear extends StatelessWidget {
  const Appear({super.key, required this.child, this.order = 0});
  final Widget child;
  final int order;
  @override
  Widget build(BuildContext context) => reduceMotion(context) ? child : TweenAnimationBuilder<double>(tween: Tween(begin: 0, end: 1), duration: Duration(milliseconds: 340 + 70 * order.clamp(0, 6)), curve: Curves.easeOutCubic, builder: (_, v, c) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 14 * (1 - v)), child: c)), child: child);
}

class CountUp extends StatelessWidget {
  const CountUp(this.value, {super.key, this.style, this.format});
  final num value;
  final TextStyle? style;
  final String Function(num)? format;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(tween: Tween(begin: 0, end: value.toDouble()), duration: reduceMotion(context) ? Duration.zero : const Duration(milliseconds: 700), curve: Curves.easeOutCubic, builder: (_, v, _) => Text(format?.call(value is int ? v.round() : v) ?? angka(v.round()), style: style));
}

class Skeleton extends StatefulWidget {
  const Skeleton({super.key, this.lines = 4, this.height = 64});
  final int lines;
  final double height;
  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300));
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    reduceMotion(context) ? _c.stop() : _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Memuat',
        child: AnimatedBuilder(animation: _c, builder: (_, _) => Column(children: [for (var i = 0; i < widget.lines; i++) Container(height: widget.height, margin: const EdgeInsets.only(bottom: 12), decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), gradient: LinearGradient(begin: Alignment(-3 + 4 * _c.value, 0), end: Alignment(-1 + 4 * _c.value, 0), colors: const [AppColors.mint, AppColors.soft, AppColors.mint])))])),
      );
}

class EmptyState extends StatelessWidget {
  const EmptyState(this.text, {super.key, this.icon = Icons.eco_outlined, this.action, this.onAction});
  final String text;
  final IconData icon;
  final String? action;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 74, height: 74, decoration: const BoxDecoration(color: AppColors.mint, shape: BoxShape.circle), child: Icon(icon, size: 34, color: AppColors.action)), const Gap(16),
          Text(text, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.muted, height: 1.5)), if (action != null) ...[const Gap(16), FilledButton(onPressed: onAction, child: Text(action!))],
        ]),
      );
}

/// Mengambil data dari API: kerangka saat memuat, pesan dan tombol ulang saat gagal, tarik untuk menyegarkan.
class Fetch extends ConsumerWidget {
  const Fetch(this.path, this.builder, {super.key, this.lines = 4, this.compact = false});
  final String path;
  final Widget Function(dynamic data) builder;
  final int lines;
  final bool compact;
  @override
  Widget build(BuildContext context, WidgetRef ref) => ref.watch(fetchProvider(path)).when(
        skipLoadingOnReload: true, skipLoadingOnRefresh: true, data: builder, loading: () => compact ? const SizedBox.shrink() : Skeleton(lines: lines),
        error: (e, _) => compact ? const SizedBox.shrink() : EmptyState('$e', icon: Icons.cloud_off_outlined, action: 'Coba lagi', onAction: () => ref.invalidate(fetchProvider(path))),
      );
}

class PageBody extends ConsumerWidget {
  const PageBody({super.key, required this.children, this.padding = Space.page, this.width = 720});
  final List<Widget> children;
  final EdgeInsets padding;
  final double width;
  @override
  Widget build(BuildContext context, WidgetRef ref) => RefreshIndicator(
        onRefresh: () async { ref.invalidate(fetchProvider); await Future<void>.delayed(const Duration(milliseconds: 500)); },
        child: Align(alignment: Alignment.topCenter, child: ConstrainedBox(constraints: BoxConstraints(maxWidth: width), child: ListView(padding: padding, physics: const AlwaysScrollableScrollPhysics(), children: children))),
      );
}

/// Kepala hijau bergaris kontur untuk halaman utama tiap peran.
class Hero1 extends StatelessWidget {
  const Hero1({super.key, required this.child, this.padding = const EdgeInsets.fromLTRB(20, 14, 20, 26)});
  final Widget child;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => LightStatusBar(child: Container(
        decoration: const BoxDecoration(borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)), gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [AppColors.dark, Color(0xFF1F7F4D)])), clipBehavior: Clip.antiAlias,
        child: CustomPaint(painter: const ContourPainter(), child: SafeArea(bottom: false, child: Padding(padding: padding, child: DefaultTextStyle.merge(style: const TextStyle(color: Colors.white), child: child)))),
      ));
}

/// Ikon baterai dan jam menjadi putih di atas latar gelap.
class LightStatusBar extends StatelessWidget {
  const LightStatusBar({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(value: statusBar(dark: true), child: child);
}

SystemUiOverlayStyle statusBar({bool dark = false}) => SystemUiOverlayStyle(statusBarColor: Colors.transparent, systemStatusBarContrastEnforced: false, statusBarIconBrightness: dark ? Brightness.light : Brightness.dark, statusBarBrightness: dark ? Brightness.dark : Brightness.light, systemNavigationBarColor: Colors.transparent, systemNavigationBarContrastEnforced: false, systemNavigationBarIconBrightness: Brightness.dark);

/// Wadah sampah menurut kategori. Tutupnya terbuka saat dipilih.
class BinIcon extends StatelessWidget {
  const BinIcon(this.category, {super.key, this.size = 44, this.open = false});
  final String category;
  final double size;
  final bool open;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(tween: Tween(end: open ? 1 : 0), duration: reduceMotion(context) ? Duration.zero : const Duration(milliseconds: 320), curve: Curves.easeOutBack, builder: (_, v, _) => CustomPaint(size: Size.square(size), painter: _Bin(AppColors.category[category] ?? AppColors.neutral, v, category)));
}

class _Bin extends CustomPainter {
  _Bin(this.color, this.open, this.category);
  final Color color;
  final double open;
  final String category;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 48);
    final dark = Color.lerp(color, Colors.black, .22)!, w = Paint()..color = Colors.white..style = PaintingStyle.stroke..strokeWidth = 2.4..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round;
    canvas.drawPath(Path()..moveTo(10, 17)..lineTo(38, 17)..lineTo(35.4, 42)..quadraticBezierTo(35.1, 44, 33, 44)..lineTo(15, 44)..quadraticBezierTo(12.9, 44, 12.6, 42)..close(), Paint()..color = color);
    final g = switch (category) {
      'ORGANIK' => Path()..moveTo(18, 36)..cubicTo(17, 27, 23, 23, 31, 24)..cubicTo(31, 32, 26, 37, 19, 35)..moveTo(17.5, 38)..lineTo(25, 30),
      'ANORGANIK' => Path()..moveTo(22, 23)..lineTo(26, 23)..moveTo(22.5, 23)..lineTo(22.5, 26)..lineTo(20, 29)..lineTo(20, 38)..lineTo(28, 38)..lineTo(28, 29)..lineTo(25.500, 26)..lineTo(25.5, 23),
      'B3' => Path()..moveTo(25.5, 22.5)..lineTo(20, 31)..lineTo(24, 31)..lineTo(22.5, 38.5)..lineTo(28, 29.5)..lineTo(24.2, 29.5)..close(),
      _ => Path()..moveTo(20, 25)..lineTo(20.8, 37)..moveTo(24, 25)..lineTo(24, 37)..moveTo(28, 25)..lineTo(27.2, 37),
    };
    canvas
      ..drawPath(g, w)
      ..save()
      ..translate(38, 15)
      ..rotate(.5 * open)
      ..translate(-38, -15 - 2 * open)
      ..drawRRect(RRect.fromLTRBR(7, 10, 41, 15.500, const Radius.circular(2.5)), Paint()..color = dark)
      ..drawRRect(RRect.fromLTRBR(20, 6.5, 28, 10.5, const Radius.circular(2)), Paint()..color = dark)
      ..restore();
  }

  @override
  bool shouldRepaint(_Bin o) => o.open != open || o.color != color;
}

class NetPhoto extends ConsumerWidget {
  const NetPhoto(this.path, {super.key, this.size, this.height, this.radius = 12, this.label = 'Foto'});
  final String? path;
  final double? size, height;
  final double radius;
  final String label;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final url = ref.watch(apiProvider).media(path);
    Widget box(Widget child) => Container(width: size, height: height ?? size, color: AppColors.mint, alignment: Alignment.center, child: child);
    return ClipRRect(borderRadius: BorderRadius.circular(radius), child: url == null ? box(const Icon(Icons.image_outlined, color: AppColors.action)) : GestureDetector(onTap: () => showPhoto(context, url), child: Image.network(url, width: size, height: height ?? size, fit: BoxFit.cover, semanticLabel: label, loadingBuilder: (_, c, p) => p == null ? c : box(const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))), errorBuilder: (_, _, _) => box(const Icon(Icons.broken_image_outlined, color: AppColors.muted)))));
  }
}

void showPhoto(BuildContext context, String url) => showDialog<void>(context: context, builder: (c) => Dialog.fullscreen(backgroundColor: Colors.black, child: Stack(children: [Positioned.fill(child: InteractiveViewer(maxScale: 5, child: Image.network(url, fit: BoxFit.contain))), SafeArea(child: IconButton(tooltip: 'Tutup', icon: const Icon(Icons.close, color: Colors.white), onPressed: () => Navigator.pop(c)))])));

class Avatar extends ConsumerWidget {
  const Avatar(this.name, this.photo, {super.key, this.size = 44});
  final String? name, photo;
  final double size;
  @override
  Widget build(BuildContext context, WidgetRef ref) => photo != null ? NetPhoto(photo, size: size, radius: size, label: 'Foto $name') : ExcludeSemantics(child: Container(width: size, height: size, alignment: Alignment.center, decoration: const BoxDecoration(color: AppColors.mint, shape: BoxShape.circle), child: Text(inisial(name), style: TextStyle(fontSize: size * .36, fontWeight: FontWeight.w800, color: AppColors.dark))));
}

/// Kumpulan foto yang baru diambil, lengkap dengan tombol tambah dan hapus.
class PhotoStrip extends StatelessWidget {
  const PhotoStrip({super.key, required this.photos, required this.onChanged, this.max = 3, this.cameraOnly = false, this.label = 'Tambah foto'});
  final List<Uint8List> photos;
  final ValueChanged<List<Uint8List>> onChanged;
  final int max;
  final bool cameraOnly;
  final String label;
  @override
  Widget build(BuildContext context) => SizedBox(
        height: 104,
        child: ListView(scrollDirection: Axis.horizontal, children: [
          for (final (i, p) in photos.indexed)
            Padding(padding: const EdgeInsets.only(right: 10), child: Stack(children: [
              ClipRRect(borderRadius: BorderRadius.circular(14), child: Image.memory(p, width: 104, height: 104, fit: BoxFit.cover, semanticLabel: 'Foto ${i + 1}')),
              Positioned(right: 4, top: 4, child: IconButton.filled(tooltip: 'Hapus foto', style: IconButton.styleFrom(backgroundColor: Colors.black54, minimumSize: const Size(32, 32), padding: EdgeInsets.zero), iconSize: 18, icon: const Icon(Icons.close, color: Colors.white), onPressed: () => onChanged([...photos]..removeAt(i)))),
            ])),
          if (photos.length < max)
            InkWell(
              borderRadius: BorderRadius.circular(14), onTap: () async { final p = await pickPhoto(context, cameraOnly: cameraOnly); if (p != null) onChanged([...photos, p]); },
              child: Container(width: photos.isEmpty ? 190 : 104, decoration: BoxDecoration(color: AppColors.soft, borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFB9D3C3))), child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [const Icon(Icons.add_a_photo_outlined, color: AppColors.action), const Gap(6), Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))])),
            ),
        ]),
      );
}

/// Alur status sebagai garis waktu.
class Timeline extends StatelessWidget {
  const Timeline(this.items, {super.key});
  final List<Json> items;
  @override
  Widget build(BuildContext context) => Column(children: [
        for (final (i, e) in items.reversed.indexed)
          IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(width: 30, child: Column(children: [
              Container(width: 26, height: 26, decoration: BoxDecoration(color: i == 0 ? statusColors[e['status']] ?? AppColors.action : AppColors.mint, shape: BoxShape.circle), child: Icon(statusIcons[e['status']] ?? Icons.circle, size: 15, color: i == 0 ? Colors.white : AppColors.dark)),
              if (i < items.length - 1) Expanded(child: Container(width: 2, color: AppColors.mint)),
            ])),
            const Gap(12),
            Expanded(child: Padding(padding: const EdgeInsets.only(bottom: 18, top: 2), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${e['text']}', style: TextStyle(fontWeight: i == 0 ? FontWeight.w700 : FontWeight.w600)), Text(waktu(e['at'] as String?), style: const TextStyle(color: AppColors.muted, fontSize: 13)), if (e['note'] != null) Text('${e['note']}', style: const TextStyle(fontSize: 13.5))]))),
          ])),
      ]);
}

/// Batang kemajuan pengangkutan dengan truk kecil yang bergerak.
class PickupProgress extends StatelessWidget {
  const PickupProgress(this.status, {super.key, this.onDark = false});
  final String status;
  final bool onDark;
  static const _steps = ['MENUNGGU', 'DISETUJUI', 'DITUGASKAN', 'MENUJU_LOKASI', 'TIBA', 'PROSES', 'SELESAI'];
  @override
  Widget build(BuildContext context) {
    final i = _steps.indexOf(status), v = i < 0 ? 0.0 : i / (_steps.length - 1), back = onDark ? Colors.white24 : AppColors.mint, front = onDark ? AppColors.light : AppColors.primary;
    return Semantics(label: 'Langkah ${max1(i + 1)} dari ${_steps.length}', child: TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: v), duration: reduceMotion(context) ? Duration.zero : const Duration(milliseconds: 900), curve: Curves.easeInOutCubic,
      builder: (_, x, _) => SizedBox(height: 30, child: LayoutBuilder(builder: (_, c) => Stack(clipBehavior: Clip.none, alignment: Alignment.centerLeft, children: [
        Container(height: 6, decoration: BoxDecoration(color: back, borderRadius: BorderRadius.circular(9))), Container(height: 6, width: c.maxWidth * x, decoration: BoxDecoration(color: front, borderRadius: BorderRadius.circular(9))),
        Positioned(left: ((c.maxWidth - 30) * x).clamp(0, c.maxWidth - 30), child: Container(width: 30, height: 30, decoration: BoxDecoration(color: onDark ? Colors.white : AppColors.action, shape: BoxShape.circle), child: Icon(status == 'SELESAI' ? Icons.check : Icons.local_shipping, size: 17, color: onDark ? AppColors.dark : Colors.white))),
      ]))),
    ));
  }

  static int max1(int v) => v < 1 ? 1 : v;
}

/// Tanda selesai yang digambar dengan goresan.
class SuccessMark extends StatelessWidget {
  const SuccessMark({super.key, this.size = 96});
  final double size;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(tween: Tween(begin: 0, end: 1), duration: reduceMotion(context) ? Duration.zero : const Duration(milliseconds: 750), builder: (_, v, _) => CustomPaint(size: Size.square(size), painter: _Check(v)));
}

class _Check extends CustomPainter {
  _Check(this.t);
  final double t;
  @override
  void paint(Canvas canvas, Size s) {
    final c = s.center(Offset.zero), r = s.width / 2, a = Curves.easeOutBack.transform((t / .5).clamp(0, 1)), m = (Path()..moveTo(s.width * .29, s.height * .52)..lineTo(s.width * .44, s.height * .67)..lineTo(s.width * .72, s.height * .36)).computeMetrics().first;
    canvas
      ..drawCircle(c, r * a, Paint()..color = AppColors.mint)
      ..drawCircle(c, r * .76 * a, Paint()..color = AppColors.primary)
      ..drawPath(m.extractPath(0, m.length * Curves.easeOut.transform(((t - .4) / .6).clamp(0, 1))), Paint()..color = Colors.white..style = PaintingStyle.stroke..strokeWidth = s.width * .075..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round);
  }

  @override
  bool shouldRepaint(_Check o) => o.t != t;
}

Future<void> showSuccess(BuildContext context, String title, String body, {String button = 'Selesai'}) => showDialog<void>(context: context, builder: (c) => AlertDialog(content: Column(mainAxisSize: MainAxisSize.min, children: [const Gap(8), const SuccessMark(), const Gap(18), Text(title, textAlign: TextAlign.center, style: Theme.of(c).textTheme.headlineSmall), const Gap(6), Text(body, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.muted))]), actions: [SizedBox(width: double.infinity, child: FilledButton(onPressed: () => Navigator.pop(c), child: Text(button)))]));

Future<bool> confirm(BuildContext context, String title, String body, {String yes = 'Ya', bool danger = false}) async => await showDialog<bool>(context: context, builder: (c) => AlertDialog(title: Text(title), content: Text(body), actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Kembali')), FilledButton(style: danger ? FilledButton.styleFrom(backgroundColor: AppColors.danger) : null, onPressed: () => Navigator.pop(c, true), child: Text(yes))])) ?? false;

/// Meminta satu teks, misalnya alasan penolakan.
Future<String?> askText(BuildContext context, String title, String label, {String yes = 'Kirim', bool required = true}) {
  final c = TextEditingController();
  return showDialog<String>(context: context, builder: (d) => StatefulBuilder(builder: (d, set) => AlertDialog(title: Text(title), content: TextField(controller: c, autofocus: true, maxLines: 3, maxLength: 300, onChanged: (_) => set(() {}), decoration: InputDecoration(labelText: label)), actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('Kembali')), FilledButton(onPressed: required && c.text.trim().length < 3 ? null : () => Navigator.pop(d, c.text.trim()), child: Text(yes))])));
}

/// Lembar formulir dari bawah; di layar lebar tampil di tengah dengan lebar terbatas.
Future<T?> openForm<T>(BuildContext context, String title, Widget child) => showModalBottomSheet<T>(context: context, isScrollControlled: true, showDragHandle: true, useSafeArea: true, constraints: const BoxConstraints(maxWidth: 620), builder: (c) => Padding(padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.viewInsetsOf(c).bottom + 20), child: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [Text(title, style: Theme.of(c).textTheme.headlineSmall), const Gap(16), child]))));

class Field extends StatelessWidget {
  const Field(this.label, this.controller, {super.key, this.hint, this.type, this.lines = 1, this.validator, this.obscure = false, this.suffix, this.capital = TextCapitalization.none, this.autofill, this.onChanged, this.prefix});
  final String label;
  final TextEditingController controller;
  final String? hint, prefix;
  final TextInputType? type;
  final int lines;
  final String? Function(String)? validator;
  final bool obscure;
  final Widget? suffix;
  final TextCapitalization capital;
  final Iterable<String>? autofill;
  final ValueChanged<String>? onChanged;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.only(bottom: 14), child: TextFormField(controller: controller, keyboardType: type, maxLines: lines, obscureText: obscure, textCapitalization: capital, autofillHints: autofill, onChanged: onChanged, decoration: InputDecoration(labelText: label, helperText: hint, helperMaxLines: 3, errorMaxLines: 3, suffixIcon: suffix, prefixText: prefix), autovalidateMode: AutovalidateMode.onUserInteraction, validator: (v) => validator?.call(v?.trim() ?? '')));
}

String? Function(String) minLength(int n, String message) => (v) => v.length < n ? message : null;
String? wajib(String v) => v.isEmpty ? 'Wajib diisi' : null;
String? validEmail(String v) => RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(v) ? null : 'Alamat email tidak valid';
String? validPhone(String v) => RegExp(r'^(\+?62|0)\d{8,13}$').hasMatch(v.replaceAll(RegExp(r'[\s-]'), '')) ? null : 'Nomor telepon tidak valid, contoh 0812xxxxxxx';

class InfoRow extends StatelessWidget {
  const InfoRow(this.icon, this.label, this.value, {super.key, this.onTap});
  final IconData icon;
  final String label, value;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => InkWell(onTap: onTap, child: Padding(padding: const EdgeInsets.symmetric(vertical: 9), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(icon, size: 20, color: AppColors.action), const Gap(12), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(label, style: const TextStyle(fontSize: 12.5, color: AppColors.muted)), Text(value, style: const TextStyle(fontWeight: FontWeight.w600))])), if (onTap != null) const Icon(Icons.chevron_right, color: AppColors.muted)])));
}

/// Pita di atas halaman selama server tidak terjangkau.
class OfflineBar extends ConsumerWidget {
  const OfflineBar({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final api = ref.watch(apiProvider);
    return ValueListenableBuilder(valueListenable: api.offline, child: child, builder: (context, off, child) {
      final at = api.cachedAt;
      return Column(children: [
        if (off) Material(color: AppColors.text, child: SafeArea(bottom: false, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9), child: Row(children: [const Icon(Icons.cloud_off_outlined, color: Colors.white, size: 20), const Gap(10), Expanded(child: Text('Offline${at == null ? '' : ', data terakhir ${waktu(at.toIso8601String())}'}', style: const TextStyle(color: Colors.white, fontSize: 13.5)))])))),
        Expanded(child: off ? MediaQuery.removePadding(context: context, removeTop: true, child: child!) : child!),
      ]);
    });
  }
}

class BellButton extends ConsumerWidget {
  const BellButton({super.key, required this.onPressed, this.color});
  final VoidCallback onPressed;
  final Color? color;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final n = ref.watch(unreadProvider);
    return IconButton(tooltip: n > 0 ? 'Notifikasi, $n belum dibaca' : 'Notifikasi', onPressed: onPressed, icon: TweenAnimationBuilder<double>(key: ValueKey(n), tween: Tween(begin: n > 0 && !reduceMotion(context) ? .35 : 0, end: 0), duration: const Duration(milliseconds: 900), curve: Curves.elasticOut, builder: (_, v, c) => Transform.rotate(angle: v, child: c), child: Badge(isLabelVisible: n > 0, backgroundColor: AppColors.danger, label: Text('$n'), child: Icon(Icons.notifications_outlined, color: color))));
  }
}
