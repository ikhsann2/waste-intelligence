import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/providers.dart';
import 'routing/router.dart';
import 'services/api.dart';
import 'services/location.dart';
import 'services/outbox.dart';
import 'shared/logo.dart';
import 'shared/ui.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Hanya di build uji: galat dicatat lengkap supaya emulator bisa menemukannya.
  if (const bool.fromEnvironment('CATAT_GALAT')) FlutterError.onError = (d) => debugPrint('GALAT ${d.library}: ${d.exceptionAsString()}\n${d.stack.toString().split('\n').take(14).join('\n')}');
  final api = Api(), prefs = await SharedPreferences.getInstance();
  await api.load();
  runApp(ProviderScope(overrides: [apiProvider.overrideWithValue(api), prefsProvider.overrideWith(() => DevicePrefs((onboarded: prefs.getBool('onboarded') ?? false, lessMotion: prefs.getBool('lessMotion') ?? false)))], child: const WasteApp()));
}

class WasteApp extends ConsumerStatefulWidget {
  const WasteApp({super.key, this.splash = true});
  final bool splash;
  @override
  ConsumerState<WasteApp> createState() => _WasteAppState();
}

class _WasteAppState extends ConsumerState<WasteApp> {
  late bool _splash = widget.splash;
  @override
  Widget build(BuildContext context) {
    // Antrean dan pelacakan petugas tetap hidup di halaman mana pun.
    ref.watch(outboxProvider);
    ref.watch(trackingProvider);
    final less = ref.watch(prefsProvider.select((p) => p.lessMotion));
    return MaterialApp.router(
      title: 'Waste Intelligence', debugShowCheckedModeBanner: false, theme: buildTheme(), scaffoldMessengerKey: messengerKey, locale: const Locale('id'), supportedLocales: const [Locale('id')], localizationsDelegates: GlobalMaterialLocalizations.delegates, routerConfig: ref.watch(routerProvider),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: less || MediaQuery.disableAnimationsOf(context)),
        child: AnnotatedRegion<SystemUiOverlayStyle>(value: statusBar(), child: Stack(children: [?child, if (_splash) Positioned.fill(child: BlockSemantics(child: AbsorbPointer(child: SplashOverlay(ready: !ref.watch(sessionProvider).isLoading, onDone: () => setState(() => _splash = false)))))])),
      ),
    );
  }
}
