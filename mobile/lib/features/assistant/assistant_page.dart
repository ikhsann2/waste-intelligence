import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../services/location.dart';
import '../../shared/logo.dart';
import '../../shared/ui.dart';
import '../../theme/app_theme.dart';
import '../admin/admin_shell.dart';
import '../dashboard/citizen_shell.dart';

class AssistantPage extends ConsumerStatefulWidget {
  const AssistantPage({super.key, this.embedded = false});
  final bool embedded;
  @override
  ConsumerState<AssistantPage> createState() => _AssistantPageState();
}

class _AssistantPageState extends ConsumerState<AssistantPage> {
  final _c = TextEditingController(), _scroll = ScrollController(), _chat = <({bool me, String text, List<Json> actions})>[];
  bool _busy = false;
  @override
  void dispose() {
    _c.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _down() => WidgetsBinding.instance.addPostFrameCallback((_) { if (_scroll.hasClients) _scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 250), curve: Curves.easeOut); });
  Future<void> _ask(String q) async {
    q = q.trim();
    if (q.length < 2 || _busy) return;
    _c.clear();
    setState(() { _chat.add((me: true, text: q, actions: const [])); _busy = true; });
    _down();
    Position? at;
    // Lokasi dipakai hanya untuk pertanyaan "terdekat", dan hanya bila izinnya sudah ada.
    if (RegExp('terdekat|dekat|sekitar', caseSensitive: false).hasMatch(q)) at = await readLocation(ask: false).then<Position?>((p) => p, onError: (_) => null);
    try {
      final r = asJson(await ref.read(apiProvider).post('/ai/assistant', {'message': q, if (at != null) 'lat': at.latitude, if (at != null) 'lng': at.longitude}));
      _chat.add((me: false, text: r['answer'] as String, actions: asList(r['actions'])));
    } catch (e) {
      _chat.add((me: false, text: '$e', actions: const []));
    }
    if (mounted) setState(() => _busy = false);
    _down();
  }

  Future<void> _act(Json a) async {
    if (a['type'] == 'navigate') return openNavigation((a['lat'] as num).toDouble(), (a['lng'] as num).toDouble());
    switch (a['page']) {
      case 'task': await context.push('/task/${a['id']}');
      case 'pickup': await context.push('/pickup/${a['id']}');
      case 'banks': await context.push('/banks');
      case 'new-pickup': ref.read(citizenTab.notifier).state = 2; context.go('/home');
      case 'requests': ref.read(adminPage.notifier).state = 'requests'; context.go('/admin');
      case 'reports': ref.read(adminPage.notifier).state = 'reports'; context.go('/admin');
    }
  }

  @override
  Widget build(BuildContext context) {
    final tips = [for (final s in (ref.watch(fetchProvider('/ai/assistant')).valueOrNull as Map?)?['suggestions'] as List? ?? const []) '$s'];
    final body = SafeArea(child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 760), child: Column(children: [
      Expanded(child: ListView(controller: _scroll, padding: const EdgeInsets.all(20), children: [
        if (_chat.isEmpty) ...[const Gap(10), const Center(child: Logo(size: 76)), const Gap(14), Text('Tanya soal sampah', textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall), const Gap(4), const Text('Jawaban memakai panduan dan data yang boleh Anda lihat.', textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted)), const Gap(20), for (final t in tips) Padding(padding: const EdgeInsets.only(bottom: 8), child: OutlinedButton(onPressed: () => _ask(t), child: Text(t, textAlign: TextAlign.center)))],
        for (final m in _chat) Appear(child: Align(alignment: m.me ? Alignment.centerRight : Alignment.centerLeft, child: Container(
              margin: const EdgeInsets.only(bottom: 10), padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12), constraints: const BoxConstraints(maxWidth: 520), decoration: BoxDecoration(color: m.me ? AppColors.action : Colors.white, border: m.me ? null : Border.all(color: AppColors.line), borderRadius: BorderRadius.only(topLeft: const Radius.circular(18), topRight: const Radius.circular(18), bottomLeft: Radius.circular(m.me ? 18 : 4), bottomRight: Radius.circular(m.me ? 4 : 18))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [SelectableText(m.text, style: TextStyle(color: m.me ? Colors.white : AppColors.text, height: 1.5)), for (final a in m.actions) Padding(padding: const EdgeInsets.only(top: 8), child: FilledButton.tonalIcon(onPressed: () => _act(a).catchError((Object e) { if (context.mounted) toast(context, '$e', error: true); }), icon: Icon(a['type'] == 'navigate' ? Icons.navigation_outlined : Icons.arrow_forward, size: 18), label: Text('${a['label']}')))]),
            ))),
        if (_busy) const Align(alignment: Alignment.centerLeft, child: Padding(padding: EdgeInsets.all(8), child: SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 2.5)))),
      ])),
      Padding(padding: const EdgeInsets.fromLTRB(16, 6, 16, 12), child: Row(children: [Expanded(child: TextField(controller: _c, maxLength: 500, minLines: 1, maxLines: 4, textInputAction: TextInputAction.send, onSubmitted: _ask, decoration: const InputDecoration(hintText: 'Tulis pertanyaan', counterText: ''))), const Gap(8), IconButton.filled(tooltip: 'Kirim', style: IconButton.styleFrom(minimumSize: const Size(50, 50)), onPressed: _busy ? null : () => _ask(_c.text), icon: const Icon(Icons.arrow_upward))])),
    ]))));
    return widget.embedded ? body : Scaffold(appBar: AppBar(title: const Text('Asisten')), body: body);
  }
}
