import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../shared/logo.dart';
import '../../shared/ui.dart';
import '../../theme/app_theme.dart';

class OnboardingPage extends ConsumerStatefulWidget {
  const OnboardingPage({super.key});
  @override
  ConsumerState<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends ConsumerState<OnboardingPage> {
  final _c = PageController();
  int _i = 0;
  static const _pages = [
    ('Kelola sampah lebih cerdas dengan teknologi AI', 'Foto sampahnya, lalu lihat jenis, cara memilah, dan apakah bisa didaur ulang.'),
    ('Jadwalkan pengangkutan sampah dengan mudah', 'Pilih tanggal dan titik jemput, lalu pantau petugas sampai sampah terangkut.'),
    ('Wujudkan lingkungan bersih dan berkelanjutan', 'Laporkan sampah liar, tabung di bank sampah, dan lihat tindak lanjutnya.'),
  ];
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _done() => ref.read(prefsProvider.notifier).finishOnboarding();
  @override
  Widget build(BuildContext context) {
    final last = _i == _pages.length - 1;
    return Scaffold(
      body: AnimatedContainer(
        duration: const Duration(milliseconds: 500),
        decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [const [Color(0xFFE7F9EC), Color(0xFFF5FFF7), Color(0xFFDDF7E5)][_i], Colors.white])),
        child: SafeArea(child: Column(children: [
          Padding(padding: const EdgeInsets.fromLTRB(20, 8, 8, 0), child: Row(children: [const Logo(size: 34), const Gap(8), const Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Wordmark(size: 16))), TextButton(onPressed: _done, child: const Text('Lewati'))])),
          Expanded(child: PageView.builder(controller: _c, itemCount: _pages.length, onPageChanged: (i) => setState(() => _i = i), itemBuilder: (context, i) => SingleChildScrollView(padding: const EdgeInsets.symmetric(horizontal: 28), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(height: (MediaQuery.sizeOf(context).height * .42).clamp(220, 420), child: Center(child: [const _ScanScene(), const _TruckScene(), const _GrowScene()][i])),
            Text(_pages[i].$1, style: Theme.of(context).textTheme.headlineMedium), const Gap(12), Text(_pages[i].$2, style: const TextStyle(fontSize: 16, height: 1.5, color: AppColors.muted)),
          ])))),
          Padding(padding: const EdgeInsets.fromLTRB(28, 12, 28, 24), child: Row(children: [
            for (var i = 0; i < _pages.length; i++) AnimatedContainer(duration: const Duration(milliseconds: 280), margin: const EdgeInsets.only(right: 7), width: i == _i ? 28 : 9, height: 9, decoration: BoxDecoration(color: i == _i ? AppColors.primary : AppColors.light, borderRadius: BorderRadius.circular(9))),
            const Gap(8), Expanded(child: Align(alignment: Alignment.centerRight, child: FilledButton(onPressed: last ? _done : () => _c.nextPage(duration: const Duration(milliseconds: 380), curve: Curves.easeOutCubic), child: FittedBox(fit: BoxFit.scaleDown, child: Text(last ? 'Mulai Sekarang' : 'Berikutnya'))))),
          ])),
        ])),
      ),
    );
  }
}

/// Putaran waktu untuk ilustrasi; diam bila gerak dikurangi.
class _Loop extends StatefulWidget {
  const _Loop(this.builder, {this.seconds = 4});
  final Widget Function(double t) builder;
  final int seconds;
  @override
  State<_Loop> createState() => _LoopState();
}

class _LoopState extends State<_Loop> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: Duration(seconds: widget.seconds));
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    reduceMotion(context) ? (_c..stop()..value = .5) : _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(animation: _c, builder: (_, _) => widget.builder(_c.value));
}

class _ScanScene extends StatelessWidget {
  const _ScanScene();
  @override
  Widget build(BuildContext context) => _Loop((t) {
        final y = t < .5 ? t * 2 : 2 - t * 2;
        return SizedBox(width: 230, height: 230, child: Stack(alignment: Alignment.center, children: [
          Container(decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(34), border: Border.all(color: AppColors.light, width: 2))),
          const BinIcon('ANORGANIK', size: 104), CustomPaint(size: const Size(178, 178), painter: const CornerPainter(AppColors.primary)),
          Positioned(top: 26 + 172 * y, left: 26, right: 26, child: Container(height: 3, decoration: BoxDecoration(borderRadius: BorderRadius.circular(9), gradient: const LinearGradient(colors: [Color(0x0043C98B), AppColors.tech, Color(0x0043C98B)])))),
        ]));
      });
}

class CornerPainter extends CustomPainter {
  const CornerPainter(this.color, [this.width = 5]);
  final Color color;
  final double width;
  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = width..strokeCap = StrokeCap.round, l = s.shortestSide * .16, r = s.shortestSide * .08;
    for (final (x, y) in [(0, 0), (1, 0), (1, 1), (0, 1)]) {
      canvas
        ..save()
        ..translate(x * s.width, y * s.height)
        ..scale(x == 0 ? 1 : -1, y == 0 ? 1 : -1)
        ..drawPath(Path()..moveTo(0, l)..lineTo(0, r)..quadraticBezierTo(0, 0, r, 0)..lineTo(l, 0), p)
        ..restore();
    }
  }

  @override
  bool shouldRepaint(CornerPainter o) => o.color != color;
}

class _TruckScene extends StatelessWidget {
  const _TruckScene();
  @override
  Widget build(BuildContext context) => _Loop((t) => SizedBox(width: 300, height: 210, child: CustomPaint(painter: _Road(t))), seconds: 5);
}

class _Road extends CustomPainter {
  _Road(this.t);
  final double t;
  @override
  void paint(Canvas canvas, Size s) {
    final path = Path()..moveTo(18, s.height - 30)..cubicTo(s.width * .55, s.height - 10, s.width * .2, s.height * .42, s.width * .58, s.height * .45)..cubicTo(s.width * .85, s.height * .47, s.width * .72, s.height * .12, s.width - 26, 30), m = path.computeMetrics().first;
    canvas
      ..drawPath(path, Paint()..color = Colors.white..style = PaintingStyle.stroke..strokeWidth = 30..strokeCap = StrokeCap.round)
      ..drawPath(m.extractPath(0, m.length * t), Paint()..color = AppColors.light..style = PaintingStyle.stroke..strokeWidth = 30..strokeCap = StrokeCap.round);
    for (var d = 8.0; d < m.length; d += 22) {
      canvas.drawPath(m.extractPath(d, d + 9), Paint()..color = AppColors.primary..style = PaintingStyle.stroke..strokeWidth = 2.5..strokeCap = StrokeCap.round);
    }
    for (final f in [.34, .66, 1.0]) {
      final p = m.getTangentForOffset(m.length * f * .999)!.position, done = t >= f - .02;
      canvas
        ..drawCircle(p, 15, Paint()..color = done ? AppColors.primary : Colors.white)
        ..drawCircle(p, 15, Paint()..color = AppColors.primary..style = PaintingStyle.stroke..strokeWidth = 3);
      if (done) canvas.drawPath(Path()..moveTo(p.dx - 5, p.dy)..lineTo(p.dx - 1, p.dy + 4)..lineTo(p.dx + 6, p.dy - 4), Paint()..color = Colors.white..style = PaintingStyle.stroke..strokeWidth = 3..strokeCap = StrokeCap.round);
    }
    final g = m.getTangentForOffset(m.length * t.clamp(.001, .999))!.position, icon = TextPainter(text: TextSpan(text: String.fromCharCode(Icons.local_shipping.codePoint), style: TextStyle(fontFamily: Icons.local_shipping.fontFamily, fontSize: 26, color: Colors.white)), textDirection: TextDirection.ltr)..layout();
    canvas.drawCircle(g, 23, Paint()..color = AppColors.dark);
    icon.paint(canvas, g - const Offset(13, 13));
  }

  @override
  bool shouldRepaint(_Road o) => o.t != t;
}

class _GrowScene extends StatelessWidget {
  const _GrowScene();
  @override
  Widget build(BuildContext context) => _Loop((t) => Stack(alignment: Alignment.center, children: [
        SizedBox(width: 280, height: 240, child: CustomPaint(painter: ContourPainter(color: const Color(0x332E9D63), shift: t * 6.283, seed: 3))), Logo(size: 176, t: t < .55 ? t / .55 : 1),
      ]), seconds: 6);
}
