import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';

import '../core/providers.dart';
import '../shared/ui.dart';

const _native = MethodChannel('wi/berkas');
const mimePdf = 'application/pdf', mimeXlsx = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

/// Mengunduh laporan ke folder Download, lalu menawarkan buka atau bagikan.
Future<void> saveFile(BuildContext context, WidgetRef ref, String path, String name, String mime) async {
  try {
    final bytes = await ref.read(apiProvider).download(path);
    if (kIsWeb) {
      await XFile.fromData(bytes, mimeType: mime, name: name).saveTo(name);
      if (context.mounted) toast(context, 'Terunduh: $name');
      return;
    }
    String? uri;
    try {
      uri = await _native.invokeMethod<String>('simpan', {'nama': name, 'jenis': mime, 'isi': bytes});
    } on MissingPluginException {
      uri = null;
    } on PlatformException {
      uri = null;
    }
    if (uri == null) return await _share(bytes, name, mime);
    if (!context.mounted) return;
    final next = await showDialog<String>(context: context, builder: (c) => AlertDialog(
          icon: const Icon(Icons.download_done), title: const Text('Tersimpan di folder Download'), content: Text(name, textAlign: TextAlign.center),
          actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Tutup')), TextButton(onPressed: () => Navigator.pop(c, 'bagikan'), child: const Text('Bagikan')), FilledButton(onPressed: () => Navigator.pop(c, 'buka'), child: const Text('Buka'))],
        ));
    if (next == 'bagikan') await _share(bytes, name, mime);
    if (next == 'buka') {
      try {
        await _native.invokeMethod<void>('buka', {'uri': uri, 'jenis': mime});
      } on PlatformException {
        if (context.mounted) toast(context, 'Belum ada aplikasi untuk membuka berkas ini', error: true);
      }
    }
  } catch (e) {
    if (context.mounted) toast(context, '$e', error: true);
  }
}

Future<void> _share(Uint8List bytes, String name, String mime) => SharePlus.instance.share(ShareParams(files: [XFile.fromData(bytes, mimeType: mime, name: name)], fileNameOverrides: [name]));

/// Mengambil foto dari kamera atau galeri, diperkecil di ponsel supaya hemat kuota.
Future<Uint8List?> pickPhoto(BuildContext context, {bool cameraOnly = false}) async {
  final source = cameraOnly
      ? ImageSource.camera
      : await showModalBottomSheet<ImageSource>(context: context, showDragHandle: true, builder: (c) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
            ListTile(leading: const Icon(Icons.photo_camera_outlined), title: const Text('Ambil foto'), onTap: () => Navigator.pop(c, ImageSource.camera)),
            ListTile(leading: const Icon(Icons.photo_library_outlined), title: const Text('Pilih dari galeri'), onTap: () => Navigator.pop(c, ImageSource.gallery)),
            const SizedBox(height: 8),
          ])));
  if (source == null) return null;
  try {
    final f = await ImagePicker().pickImage(source: source, maxWidth: 1600, maxHeight: 1600, imageQuality: 82);
    return await f?.readAsBytes();
  } on PlatformException catch (e) {
    if (context.mounted) toast(context, e.code.contains('denied') ? 'Izin kamera ditolak. Aktifkan lewat pengaturan ponsel' : 'Kamera tidak dapat dibuka', error: true);
    return null;
  }
}
