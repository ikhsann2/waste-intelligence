import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'ui.dart';

/// Lambang Waste Intelligence: lingkaran daur ulang yang berujung daun, dengan huruf W dari simpul jaringan.
/// Digambar dengan koordinat yang sama dengan brand/logo-utama.svg. [t] 0..1 menggambar lambang bertahap.
class LogoPainter extends CustomPainter {
  LogoPainter({this.t = 1, this.ring, this.mark = AppColors.dark, this.leaf = AppColors.tech, this.vein = AppColors.soft});
  final double t;
  final Color? ring;
  final Color mark, leaf, vein;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 120, size.height / 120);
    double seg(double a, double b) => ((t - a) / (b - a)).clamp(0.0, 1.0);
    final r = Paint()..style = PaintingStyle.stroke..strokeWidth = 10..strokeCap = StrokeCap.round;
    ring == null ? r.shader = const LinearGradient(begin: Alignment.bottomLeft, end: Alignment.topRight, colors: [AppColors.primary, AppColors.tech]).createShader(const Rect.fromLTWH(0, 0, 120, 120)) : r.color = ring!;
    const start = -.262, sweep = 5.24;
    final a = Curves.easeInOutCubic.transform(seg(0, .55));
    if (a > 0) canvas.drawArc(Rect.fromCircle(center: const Offset(60, 62), radius: 42), start, sweep * a, false, r);

    const pts = [Offset(39, 49), Offset(49.5, 77), Offset(60, 55), Offset(70.5, 77), Offset(81, 49)];
    final w = Path()..moveTo(39, 49);
    for (final p in pts.skip(1)) {
      w.lineTo(p.dx, p.dy);
    }
    final m = w.computeMetrics().first, k = Curves.easeInOut.transform(seg(.35, .8));
    if (k > 0) canvas.drawPath(m.extractPath(0, m.length * k), Paint()..color = mark..style = PaintingStyle.stroke..strokeWidth = 6.5..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round);
    for (final (i, p) in [pts[0], pts[2], pts[4]].indexed) {
      final s = Curves.easeOutBack.transform(seg(.35 + i * .18, .55 + i * .18));
      if (s > 0) canvas.drawCircle(p, 6.6 * s, Paint()..color = mark);
    }

    final l = Curves.easeOutBack.transform(seg(.6, 1));
    if (l <= 0) return;
    canvas
      ..save()
      ..translate(70, 26)
      ..rotate((1 - l) * -.9)
      ..scale(l)
      ..translate(-70, -26)
      ..drawPath(Path()..moveTo(69, 24)..cubicTo(70, 6, 88, -1, 112, 4)..cubicTo(114, 26, 101, 41, 82, 37)..cubicTo(75, 35.5, 69.5, 31, 69, 24)..close(), Paint()..color = leaf)
      ..drawPath(Path()..moveTo(71, 27)..cubicTo(83, 24, 94, 17, 103, 11), Paint()..color = vein..style = PaintingStyle.stroke..strokeWidth = 3..strokeCap = StrokeCap.round)
      ..restore();
  }

  @override
  bool shouldRepaint(LogoPainter o) => o.t != t || o.ring != ring || o.mark != mark;
}

class Logo extends StatelessWidget {
  const Logo({super.key, this.size = 48, this.onDark = false, this.t = 1});
  final double size, t;
  final bool onDark;
  @override
  Widget build(BuildContext context) => Semantics(label: 'Waste Intelligence', image: true, child: CustomPaint(size: Size.square(size), painter: onDark ? LogoPainter(t: t, ring: Colors.white, mark: Colors.white, leaf: AppColors.light, vein: AppColors.dark) : LogoPainter(t: t)));
}

class Wordmark extends StatelessWidget {
  const Wordmark({super.key, this.size = 20, this.onDark = false});
  final double size;
  final bool onDark;
  @override
  Widget build(BuildContext context) => Text.rich(TextSpan(children: [TextSpan(text: 'Waste ', style: TextStyle(color: onDark ? Colors.white : AppColors.text)), TextSpan(text: 'Intelligence', style: TextStyle(color: onDark ? AppColors.light : AppColors.action))]), style: TextStyle(fontSize: size, fontWeight: FontWeight.w800, letterSpacing: -size * .03));
}

/// Garis kontur seperti peta topografi: ciri khas latar aplikasi ini.
class ContourPainter extends CustomPainter {
  const ContourPainter({this.color = const Color(0x1AFFFFFF), this.shift = 0, this.seed = 1});
  final Color color;
  final double shift;
  final int seed;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    final p = Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = 1.3;
    for (final (cx, cy, n) in [(size.width * .88, size.height * .1, 9), (size.width * .05, size.height * 1.05, 7)]) {
      for (var i = 1; i <= n; i++) {
        final path = Path(), base = i * 26.0;
        for (var k = 0; k <= 72; k++) {
          final a = k / 72 * 2 * pi, r = base * (1 + .13 * sin(3 * a + seed + i * .35 + shift) + .07 * sin(5 * a - i * .5 - shift));
          final o = Offset(cx + r * cos(a), cy + r * .8 * sin(a));
          k == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
        }
        canvas.drawPath(path, p);
      }
    }
  }

  @override
  bool shouldRepaint(ContourPainter o) => o.shift != shift || o.color != color;
}

/// Pembuka aplikasi. Tampil sekali saat aplikasi dijalankan, dan selesai lebih cepat bila gerak dikurangi.
class SplashOverlay extends StatefulWidget {
  const SplashOverlay({super.key, required this.ready, required this.onDone});
  final bool ready;
  final VoidCallback onDone;
  @override
  State<SplashOverlay> createState() => _SplashOverlayState();
}

class _SplashOverlayState extends State<SplashOverlay> with TickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2100));
  late final _float = AnimationController(vsync: this, duration: const Duration(seconds: 6));
  late final _out = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (reduceMotion(context)) {
      _c.value = 1;
      _out.duration = const Duration(milliseconds: 120);
      WidgetsBinding.instance.addPostFrameCallback((_) => _leave());
    } else {
      _float.repeat();
      _c.forward().whenComplete(_leave);
    }
  }

  @override
  void didUpdateWidget(SplashOverlay old) {
    super.didUpdateWidget(old);
    if (widget.ready && !old.ready) _leave();
  }

  void _leave() {
    if (mounted && widget.ready && _c.isCompleted && !_out.isAnimating && !_out.isCompleted) _out.forward().whenComplete(widget.onDone);
  }

  @override
  void dispose() {
    _c.dispose();
    _float.dispose();
    _out.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: Listenable.merge([_c, _float, _out]),
        builder: (context, _) {
          double at(double a, double b, [Curve c = Curves.easeOutCubic]) => c.transform(((_c.value - a) / (b - a)).clamp(0.0, 1.0));
          final name = at(.45, .75), tag = at(.62, .9);
          return Opacity(
            opacity: 1 - _out.value,
            child: Material(
              child: Container(
                decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFF5FFF7), Color(0xFFBCECCB)])),
                child: CustomPaint(
                  painter: _Drift(_float.value, at(0, .5)),
                  child: Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Stack(alignment: Alignment.center, children: [
                        Container(width: 210, height: 210, decoration: BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [Colors.white.withValues(alpha: .95 * at(.1, .6)), Colors.white.withValues(alpha: 0)]))),
                        Transform.scale(scale: (.82 + .18 * at(0, .5, Curves.easeOutBack)) * (1 + .06 * _out.value), child: Logo(size: 132, t: (_c.value / .72).clamp(0.0, 1.0))),
                      ]),
                      Opacity(opacity: name, child: Transform.translate(offset: Offset(0, 14 * (1 - name)), child: const Wordmark(size: 29))),
                      const SizedBox(height: 6),
                      Opacity(opacity: tag, child: Transform.translate(offset: Offset(0, 10 * (1 - tag)), child: const Text('Smarter Waste. Cleaner Future.', style: TextStyle(color: AppColors.dark, fontWeight: FontWeight.w600)))),
                      const SizedBox(height: 34),
                      Semantics(label: 'Memuat', child: SizedBox(width: 120, child: ClipRRect(borderRadius: BorderRadius.circular(9), child: LinearProgressIndicator(minHeight: 4, value: _c.isCompleted && !widget.ready ? null : _c.value, backgroundColor: Colors.white70, color: AppColors.primary)))),
                    ]),
                  ),
                ),
              ),
            ),
          );
        },
      );
}

/// Serbuk daun yang melayang, diburamkan searah geraknya. Hanya hiasan.
class _Drift extends CustomPainter {
  _Drift(this.t, this.alpha);
  final double t, alpha;
  @override
  void paint(Canvas canvas, Size size) {
    final r = Random(4);
    for (var i = 0; i < 16; i++) {
      final depth = .4 + r.nextDouble() * .6, y = (r.nextDouble() + t * (i.isEven ? 1 : 2)) % 1.0, x = r.nextDouble() + .04 * sin(2 * pi * (t + i / 16));
      canvas
        ..save()
        ..translate(x * size.width, (1.05 - y * 1.1) * size.height)
        ..rotate(i + 2 * pi * t * (i.isEven ? 1 : -1));
      final s = 9 * depth + 3;
      canvas
        ..drawPath(Path()..moveTo(-s, 0)..quadraticBezierTo(0, -s * .9, s, 0)..quadraticBezierTo(0, s * .9, -s, 0), Paint()..color = (i % 3 == 0 ? AppColors.tech : AppColors.primary).withValues(alpha: .28 * depth * alpha)..imageFilter = ui.ImageFilter.blur(sigmaX: 2.4 * (1 - depth) + .4, sigmaY: .3))
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_Drift o) => o.t != t || o.alpha != alpha;
}
