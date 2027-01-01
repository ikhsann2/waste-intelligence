import 'dart:math';

import 'package:flutter/material.dart';

import '../core/format.dart';
import '../theme/app_theme.dart';
import 'ui.dart';

/// Batas atas sumbu yang enak dibaca: 1, 2, atau 5 kali pangkat sepuluh.
double niceMax(double v) {
  if (v <= 4) return 4;
  final p = pow(10, (log(v) / ln10).floor()).toDouble();
  for (final m in [1, 2, 2.5, 5, 10]) {
    if (v <= m * p) return m * p;
  }
  return 10 * p;
}

/// Grafik batang satu seri. Sentuh atau arahkan kursor ke batang untuk melihat angkanya.
class BarChart extends StatefulWidget {
  const BarChart({super.key, required this.labels, required this.values, required this.unit, this.color = AppColors.primary, this.low, this.high, this.height = 190});
  final List<String> labels;
  final List<double> values;
  final List<double>? low, high;
  final String unit;
  final Color color;
  final double height;
  @override
  State<BarChart> createState() => _BarChartState();
}

class _BarChartState extends State<BarChart> {
  int? _at;
  void _pick(Offset p, double w) { final i = ((p.dx - 38) / (w - 38) * widget.values.length).floor(); setState(() => _at = i < 0 || i >= widget.values.length ? null : i); }
  @override
  Widget build(BuildContext context) {
    if (widget.values.isEmpty) return const Padding(padding: EdgeInsets.all(20), child: Text('Belum ada data', style: TextStyle(color: AppColors.muted)));
    final top = niceMax([...widget.values, ...?widget.high].reduce(max)), i = _at;
    return Semantics(
      label: 'Grafik ${widget.unit}: ${[for (var k = 0; k < widget.values.length; k++) if (widget.values[k] > 0) '${widget.labels[k]} ${angka(widget.values[k], 1)}'].take(31).join(', ')}',
      child: ExcludeSemantics(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(height: 22, child: Text(i == null ? widget.unit : '${widget.labels[i]}: ${angka(widget.values[i], 1)} ${widget.unit}${widget.low == null ? '' : ' (kisaran ${angka(widget.low![i], 1)} sampai ${angka(widget.high![i], 1)})'}', style: TextStyle(fontSize: 13, color: i == null ? AppColors.muted : AppColors.text, fontWeight: i == null ? FontWeight.w400 : FontWeight.w700))),
        LayoutBuilder(builder: (_, c) => MouseRegion(
              onHover: (e) => _pick(e.localPosition, c.maxWidth), onExit: (_) => setState(() => _at = null),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque, onTapDown: (d) => _pick(d.localPosition, c.maxWidth), onHorizontalDragUpdate: (d) => _pick(d.localPosition, c.maxWidth),
                child: TweenAnimationBuilder<double>(tween: Tween(begin: 0, end: 1), duration: reduceMotion(context) ? Duration.zero : const Duration(milliseconds: 650), curve: Curves.easeOutCubic, builder: (_, t, _) => CustomPaint(size: Size(c.maxWidth, widget.height), painter: _Bars(widget, top, t, i, MediaQuery.textScalerOf(context)))),
              ),
            )),
      ])),
    );
  }
}

class _Bars extends CustomPainter {
  _Bars(this.w, this.top, this.t, this.at, this.scale);
  final BarChart w;
  final double top, t;
  final int? at;
  final TextScaler scale;
  @override
  void paint(Canvas canvas, Size s) {
    const left = 38.0, bottom = 24.0;
    final h = s.height - bottom - 6, n = w.values.length, step = (s.width - left) / n, bar = min(28.0, max(2.0, step - 2 - min(6, step * .25)));
    void text(String v, Offset o, {TextAlign align = TextAlign.left, double width = 60}) { final p = TextPainter(text: TextSpan(text: v, style: const TextStyle(fontSize: 11, color: AppColors.muted, fontFamily: 'PlusJakartaSans')), textAlign: align, textDirection: TextDirection.ltr, textScaler: scale.clamp(maxScaleFactor: 1.3), maxLines: 1)..layout(minWidth: width, maxWidth: width); p.paint(canvas, o); }
    for (var k = 0; k <= 2; k++) { final y = 6 + h - h * k / 2; canvas.drawLine(Offset(left, y), Offset(s.width, y), Paint()..color = AppColors.line); text(angka(top * k / 2, top < 5 ? 1 : 0), Offset(0, y - 7), align: TextAlign.right, width: left - 8); }
    final every = max(1, (n / (s.width / 62)).ceil());
    for (var i = 0; i < n; i++) {
      final x = left + step * i + (step - bar) / 2, v = h * (w.values[i] / top) * t;
      if (v > 0) canvas.drawRRect(RRect.fromRectAndCorners(Rect.fromLTWH(x, 6 + h - v, bar, v), topLeft: Radius.circular(min(4, bar / 2)), topRight: Radius.circular(min(4, bar / 2))), Paint()..color = at == null || at == i ? w.color : w.color.withValues(alpha: .35));
      if (w.high != null) { final lx = x + bar / 2, p = Paint()..color = AppColors.text..strokeWidth = 1.5; canvas.drawLine(Offset(lx, 6 + h - h * w.high![i] / top * t), Offset(lx, 6 + h - h * w.low![i] / top * t), p); }
      if (i % every == 0) text(w.labels[i], Offset(left + step * i + step / 2 - 30, s.height - bottom + 6), align: TextAlign.center);
    }
  }

  @override
  bool shouldRepaint(_Bars o) => o.t != t || o.at != at || o.w != w || o.top != top;
}

/// Peringkat mendatar dengan nama dan angka tertulis langsung, jadi tidak bergantung pada warna.
class RankBars extends StatelessWidget {
  const RankBars(this.rows, {super.key, this.format, this.color = AppColors.primary});
  final List<({String label, double value, Color? color})> rows;
  final String Function(num)? format;
  final Color color;
  @override
  Widget build(BuildContext context) {
    final top = rows.fold<double>(0, (a, r) => max(a, r.value));
    return Column(children: [
      for (final r in rows)
        Padding(padding: const EdgeInsets.symmetric(vertical: 7), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [Expanded(child: Text(r.label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14))), Text(format?.call(r.value) ?? angka(r.value), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14))]), const Gap(5),
          TweenAnimationBuilder<double>(tween: Tween(begin: 0, end: top == 0 ? 0 : r.value / top), duration: reduceMotion(context) ? Duration.zero : const Duration(milliseconds: 650), curve: Curves.easeOutCubic, builder: (_, v, _) => LayoutBuilder(builder: (_, c) => Stack(children: [Container(height: 8, decoration: BoxDecoration(color: AppColors.soft, borderRadius: BorderRadius.circular(4))), Container(height: 8, width: c.maxWidth * v, decoration: BoxDecoration(color: r.color ?? color, borderRadius: BorderRadius.circular(4)))]))),
        ])),
    ]);
  }
}

class Stat extends StatelessWidget {
  const Stat(this.label, this.value, {super.key, this.format, this.icon, this.onTap, this.alert = false});
  final String label;
  final num value;
  final String Function(num)? format;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool alert;
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap, borderRadius: BorderRadius.circular(12),
        child: Padding(padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [if (icon != null) ...[Icon(icon, size: 16, color: alert ? AppColors.danger : AppColors.action), const Gap(6)], Flexible(child: Text(label, style: const TextStyle(fontSize: 12.5, color: AppColors.muted), maxLines: 2))]), const Gap(3),
          FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: CountUp(value, format: format, style: TextStyle(fontSize: 25, height: 1.15, fontWeight: FontWeight.w800, letterSpacing: -.6, color: alert && value > 0 ? AppColors.danger : AppColors.text))),
        ])),
      );
}

/// Kisi angka yang menyesuaikan lebar layar.
class StatGrid extends StatelessWidget {
  const StatGrid(this.children, {super.key, this.min = 132});
  final List<Widget> children;
  final double min;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (_, c) { final n = max(2, (c.maxWidth / min).floor()).clamp(2, 7), w = (c.maxWidth - 12 * (n - 1)) / n; return Wrap(spacing: 12, runSpacing: 4, children: [for (final x in children) SizedBox(width: w, child: x)]); });
}
