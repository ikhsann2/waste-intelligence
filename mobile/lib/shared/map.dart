import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart' hide Path;

import '../core/providers.dart';
import '../services/location.dart';
import '../theme/app_theme.dart';
import 'ui.dart';

const makassar = LatLng(-5.1477, 119.4327);

/// Ubin peta; tes menggantinya menjadi kosong supaya tidak memakai internet.
final tilesProvider = FutureProvider<({String url, String credit})?>((ref) async { final c = asJson(await ref.watch(apiProvider).get('/config')); return (url: c['tileUrl'] as String, credit: c['tileCredit'] as String); });

class MapView extends ConsumerWidget {
  const MapView({super.key, required this.markers, this.center, this.fit, this.lines = const [], this.circles = const [], this.controller, this.onMove, this.onTap, this.zoom = 14, this.interactive = true});
  final List<Marker> markers;
  final LatLng? center;

  /// Titik-titik yang harus terlihat semua saat pertama dibuka.
  final List<LatLng>? fit;
  final List<Polyline> lines;
  final List<CircleMarker> circles;
  final MapController? controller;
  final void Function(MapCamera camera, bool gesture)? onMove;
  final void Function(LatLng)? onTap;
  final double zoom;
  final bool interactive;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(tilesProvider).valueOrNull, f = fit != null && fit!.toSet().length > 1 ? CameraFit.coordinates(coordinates: fit!, padding: const EdgeInsets.all(46), maxZoom: 16) : null;
    return ColoredBox(
      color: const Color(0xFFE4EFE7),
      child: FlutterMap(
        mapController: controller,
        options: MapOptions(initialCenter: center ?? fit?.firstOrNull ?? makassar, initialZoom: zoom, initialCameraFit: f, minZoom: 4, maxZoom: 18.5, backgroundColor: const Color(0xFFE4EFE7), onPositionChanged: onMove, onTap: onTap == null ? null : (_, p) => onTap!(p), interactionOptions: InteractionOptions(flags: interactive ? InteractiveFlag.all & ~InteractiveFlag.rotate : InteractiveFlag.none)),
        children: [
          if (t != null) TileLayer(urlTemplate: t.url, userAgentPackageName: 'id.wasteintelligence.waste_intelligence', maxNativeZoom: 19),
          CircleLayer(circles: circles), PolylineLayer(polylines: lines), MarkerLayer(markers: markers),
          if (t != null) Align(alignment: Alignment.bottomRight, child: ColoredBox(color: Colors.white70, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), child: Text('© ${t.credit}', style: const TextStyle(fontSize: 10, color: AppColors.text))))),
        ],
      ),
    );
  }
}

/// Penanda berbentuk tetes dengan ikon; warna dan ikon sama-sama menunjukkan artinya.
Marker pin(LatLng at, IconData icon, Color color, {String? label, VoidCallback? onTap, bool pulse = false, String? number}) => Marker(
      point: at, width: 46, height: 54, alignment: Alignment.topCenter,
      child: Semantics(button: onTap != null, label: label, child: GestureDetector(onTap: onTap, child: Tooltip(message: label ?? '', child: _Pin(icon, color, pulse, number)))),
    );

class _Pin extends StatefulWidget {
  const _Pin(this.icon, this.color, this.pulse, this.number);
  final IconData icon;
  final Color color;
  final bool pulse;
  final String? number;
  @override
  State<_Pin> createState() => _PinState();
}

class _PinState extends State<_Pin> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    widget.pulse && !reduceMotion(context) ? _c.repeat() : _c.stop();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: reduceMotion(context) ? 1 : 0, end: 1), duration: const Duration(milliseconds: 380), curve: Curves.easeOutBack,
        builder: (_, v, _) => Transform.scale(scale: v, alignment: Alignment.bottomCenter, child: AnimatedBuilder(animation: _c, builder: (_, _) => CustomPaint(painter: _PinPaint(widget.color, widget.pulse ? _c.value : 0), child: Align(alignment: const Alignment(0, -.52), child: widget.number != null ? Text(widget.number!, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14)) : Icon(widget.icon, size: 19, color: Colors.white))))),
      );
}

class _PinPaint extends CustomPainter {
  _PinPaint(this.color, this.t);
  final Color color;
  final double t;
  @override
  void paint(Canvas canvas, Size s) {
    final c = Offset(s.width / 2, s.height * .4), r = s.width * .36;
    if (t > 0) canvas.drawCircle(c, r + 12 * t, Paint()..color = color.withValues(alpha: .35 * (1 - t)));
    final p = Path()..addOval(Rect.fromCircle(center: c, radius: r))..addPath(Path()..moveTo(c.dx - r * .62, c.dy + r * .72)..lineTo(c.dx, s.height - 2)..lineTo(c.dx + r * .62, c.dy + r * .72)..close(), Offset.zero);
    canvas
      ..drawPath(p, Paint()..color = Colors.white..style = PaintingStyle.stroke..strokeWidth = 4..strokeJoin = StrokeJoin.round)
      ..drawPath(p, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_PinPaint o) => o.t != t || o.color != color;
}

/// Memilih titik dengan menggeser peta di bawah penanda tetap.
class PickPointPage extends StatefulWidget {
  const PickPointPage({super.key, this.initial, this.title = 'Tentukan titik lokasi'});
  final LatLng? initial;
  final String title;
  @override
  State<PickPointPage> createState() => _PickPointPageState();
}

class _PickPointPageState extends State<PickPointPage> {
  final _map = MapController();
  late LatLng _at = widget.initial ?? makassar;
  bool _moving = false;
  Future<void> _here() async { final p = await readLocation(); _at = LatLng(p.latitude, p.longitude); _map.move(_at, 17); if (mounted) setState(() {}); }
  @override
  void initState() {
    super.initState();
    if (widget.initial == null) WidgetsBinding.instance.addPostFrameCallback((_) => _here().catchError((Object e) { if (mounted) toast(context, '$e', error: true); }));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.title)),
        body: Stack(children: [
          MapView(markers: const [], center: _at, zoom: widget.initial == null ? 13 : 17, controller: _map, onMove: (c, g) { _at = c.center; if (g && !_moving) setState(() => _moving = true); }),
          IgnorePointer(child: Center(child: Padding(padding: const EdgeInsets.only(bottom: 54), child: SizedBox(width: 46, height: 54, child: CustomPaint(painter: _PinPaint(AppColors.danger, 0), child: const Align(alignment: Alignment(0, -.52), child: Icon(Icons.delete_outline, color: Colors.white, size: 19))))))),
          Positioned(right: 16, bottom: 110, child: FloatingActionButton.small(tooltip: 'Lokasi saya', backgroundColor: Colors.white, foregroundColor: AppColors.action, onPressed: () => _here().catchError((Object e) { if (context.mounted) toast(context, '$e', error: true); }), child: const Icon(Icons.my_location))),
          Positioned(left: 16, right: 16, bottom: 24, child: SafeArea(child: FilledButton.icon(onPressed: () => Navigator.pop(context, _at), icon: const Icon(Icons.check), label: const Text('Pakai titik ini')))),
        ]),
      );
}

class LocationField extends StatelessWidget {
  const LocationField({super.key, required this.value, required this.onChanged, this.error});
  final LatLng? value;
  final ValueChanged<LatLng> onChanged;
  final String? error;
  Future<void> _open(BuildContext context) async { final p = await Navigator.of(context).push<LatLng>(MaterialPageRoute(builder: (_) => PickPointPage(initial: value))); if (p != null) onChanged(p); }
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Semantics(button: true, excludeSemantics: true, onTap: () => _open(context), label: value == null ? 'Tentukan titik di peta' : 'Ubah titik di peta', child: InkWell(onTap: () => _open(context), borderRadius: BorderRadius.circular(16), child: ClipRRect(borderRadius: BorderRadius.circular(16), child: SizedBox(height: 150, width: double.infinity, child: value == null
            ? Container(color: AppColors.mint, child: const Column(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(Icons.add_location_alt_outlined, size: 32, color: AppColors.action), Gap(6), Text('Tentukan titik di peta', style: TextStyle(fontWeight: FontWeight.w700))]))
            : IgnorePointer(child: MapView(key: ValueKey(value), markers: [pin(value!, Icons.delete_outline, AppColors.danger)], center: value, zoom: 16, interactive: false)))))),
        if (value != null) TextButton.icon(onPressed: () => _open(context), icon: const Icon(Icons.edit_location_alt_outlined, size: 18), label: const Text('Ubah titik')), if (error != null) Padding(padding: const EdgeInsets.only(top: 6, left: 4), child: Text(error!, style: const TextStyle(color: AppColors.danger, fontSize: 12.5))),
      ]);
}
