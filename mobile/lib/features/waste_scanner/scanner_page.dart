import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/providers.dart';
import '../../shared/ui.dart';
import '../../theme/app_theme.dart';
import '../onboarding/onboarding_page.dart';
import 'result_page.dart';

/// Pemindai sampah: kamera langsung, garis pindai, lalu hasil dari AI Engine.
class ScannerPage extends ConsumerStatefulWidget {
  const ScannerPage({super.key});
  @override
  ConsumerState<ScannerPage> createState() => _ScannerPageState();
}

class _ScannerPageState extends ConsumerState<ScannerPage> with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  CameraController? _cam;
  String? _error;
  Uint8List? _shot;
  bool _busy = false, _torch = false, _opening = false;
  int _step = 0;
  Timer? _steps;
  late final _line = AnimationController(vsync: this, duration: const Duration(milliseconds: 1700));
  static const _stages = ['Mengirim foto', 'Mencari benda di foto', 'Mengenali jenis sampah', 'Menyiapkan saran'];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _open();
    // Membangunkan AI Engine lebih awal; hasilnya tidak ditunggu.
    unawaited(ref.read(apiProvider).get('/waste/ai-status').then((_) {}, onError: (_) {}));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.inactive || s == AppLifecycleState.paused) {
      _cam?.dispose();
      _cam = null;
      if (mounted) setState(() {});
    } else if (s == AppLifecycleState.resumed && _cam == null && _shot == null) {
      _open();
    }
  }

  Future<void> _open() async {
    if (_opening) return;
    _opening = true;
    try {
      final all = await availableCameras();
      if (all.isEmpty) throw CameraException('none', 'Kamera tidak ditemukan');
      final c = CameraController(all.firstWhere((x) => x.lensDirection == CameraLensDirection.back, orElse: () => all.first), ResolutionPreset.high, enableAudio: false);
      await c.initialize();
      if (!mounted) return await c.dispose();
      setState(() { _cam = c; _error = null; });
    } on CameraException catch (e) {
      if (mounted) setState(() => _error = e.code.contains('Denied') ? 'Izin kamera belum diberikan. Anda tetap bisa memilih foto dari galeri.' : 'Kamera tidak dapat dibuka. Pilih foto dari galeri.');
    } catch (_) {
      if (mounted) setState(() => _error = 'Kamera tidak tersedia di perangkat ini. Pilih foto dari galeri.');
    } finally {
      _opening = false;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cam?.dispose();
    _steps?.cancel();
    _line.dispose();
    super.dispose();
  }

  Future<void> _snap() async {
    final c = _cam;
    if (c == null || _busy || c.value.isTakingPicture) return;
    try {
      await _analyze(await (await c.takePicture()).readAsBytes());
    } on CameraException {
      if (mounted) toast(context, 'Foto gagal diambil. Coba lagi', error: true);
    }
  }

  Future<void> _gallery() async {
    final f = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1600, maxHeight: 1600, imageQuality: 85);
    if (f != null) await _analyze(await f.readAsBytes());
  }

  Future<void> _analyze(Uint8List bytes) async {
    setState(() { _shot = bytes; _busy = true; _step = 0; });
    if (!reduceMotion(context)) _line.repeat(reverse: true);
    _steps = Timer.periodic(const Duration(milliseconds: 1400), (_) { if (mounted && _step < _stages.length - 1) setState(() => _step++); });
    try {
      final r = asJson(await ref.read(apiProvider).upload('/waste/classify', bytes));
      if (mounted) await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ResultPage(result: r, photo: bytes)));
    } catch (e) {
      if (mounted) toast(context, '$e', error: true);
    }
    _steps?.cancel();
    _line.stop();
    if (mounted) setState(() { _busy = false; _shot = null; });
  }

  @override
  Widget build(BuildContext context) {
    final c = _cam, ready = c != null && c.value.isInitialized;
    return ColoredBox(
      color: const Color(0xFF0B2217),
      child: Stack(fit: StackFit.expand, children: [
        if (_shot != null) Image.memory(_shot!, fit: BoxFit.cover, gaplessPlayback: true) else if (ready) ClipRect(child: FittedBox(fit: BoxFit.cover, child: SizedBox(width: c.value.previewSize?.height ?? 1, height: c.value.previewSize?.width ?? 1, child: CameraPreview(c)))) else if (_error != null) Padding(padding: const EdgeInsets.all(40), child: Center(child: Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, height: 1.5)))) else const Center(child: CircularProgressIndicator(color: AppColors.light)),
        if (_busy) const ColoredBox(color: Color(0x66000000)),
        SafeArea(child: Column(children: [
          Padding(padding: const EdgeInsets.fromLTRB(20, 14, 8, 0), child: Row(children: [const Expanded(child: Text('Scan sampah', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800, shadows: [Shadow(blurRadius: 8)]))), if (ready && !kIsWeb && !_busy) IconButton(tooltip: _torch ? 'Matikan lampu' : 'Nyalakan lampu', color: Colors.white, icon: Icon(_torch ? Icons.flash_on : Icons.flash_off), onPressed: () async { try { await c.setFlashMode(_torch ? FlashMode.off : FlashMode.torch); setState(() => _torch = !_torch); } on CameraException { if (context.mounted) toast(context, 'Lampu tidak tersedia', error: true); } })])),
          Expanded(child: Center(child: AspectRatio(aspectRatio: 1, child: Padding(padding: const EdgeInsets.all(36), child: LayoutBuilder(builder: (_, b) => Stack(children: [
            Positioned.fill(child: CustomPaint(painter: const CornerPainter(AppColors.light, 5))),
            if (_busy) AnimatedBuilder(animation: _line, builder: (_, _) => Positioned(left: 8, right: 8, top: (b.maxHeight - 60) * _line.value, child: Container(height: 60, decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x0043C98B), Color(0x6643C98B)]), border: Border(bottom: BorderSide(color: AppColors.light, width: 2.5)))))),
          ])))))),
          Container(
            width: double.infinity, padding: const EdgeInsets.fromLTRB(24, 18, 24, 22), decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x00000000), Color(0xAA000000)])),
            child: AnimatedSwitcher(duration: const Duration(milliseconds: 250), child: _busy
                ? Column(key: ValueKey(_step), mainAxisSize: MainAxisSize.min, children: [Text(_stages[_step], style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700)), const Gap(4), const Text('Pemindaian pertama bisa lebih lama karena AI perlu dinyalakan.', textAlign: TextAlign.center, style: TextStyle(color: Colors.white70, fontSize: 13))])
                : Column(key: const ValueKey('siap'), mainAxisSize: MainAxisSize.min, children: [
                    const Text('Arahkan ke satu jenis sampah dengan cahaya cukup', textAlign: TextAlign.center, style: TextStyle(color: Colors.white)), const Gap(18),
                    Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      IconButton(tooltip: 'Pilih dari galeri', iconSize: 30, color: Colors.white, onPressed: _gallery, icon: const Icon(Icons.photo_library_outlined)),
                      Semantics(button: true, label: 'Ambil foto', child: GestureDetector(onTap: ready ? _snap : null, child: Container(width: 78, height: 78, padding: const EdgeInsets.all(5), decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 4)), child: DecoratedBox(decoration: BoxDecoration(shape: BoxShape.circle, color: ready ? AppColors.tech : Colors.white24), child: const Icon(Icons.recycling, color: Colors.white, size: 32))))),
                      IconButton(tooltip: 'Tips memotret', iconSize: 30, color: Colors.white, icon: const Icon(Icons.help_outline), onPressed: () => openForm<void>(context, 'Supaya hasilnya tepat', const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [InfoRow(Icons.wb_sunny_outlined, 'Cahaya', 'Foto di tempat terang, hindari bayangan'), InfoRow(Icons.crop_free, 'Jarak', 'Dekatkan sampai benda memenuhi bingkai'), InfoRow(Icons.filter_1, 'Jumlah', 'Satu jenis per foto lebih akurat daripada tumpukan'), Gap(8), Notice('AI bisa keliru. Anda selalu bisa memperbaiki hasilnya.')]))),
                    ]),
                  ])),
          ),
        ])),
      ]),
    );
  }
}
