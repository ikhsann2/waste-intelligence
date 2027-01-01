import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/providers.dart';
import '../features/admin/admin_shell.dart';
import '../features/assistant/assistant_page.dart';
import '../features/authentication/auth_pages.dart';
import '../features/dashboard/citizen_shell.dart';
import '../features/notification/notifications_page.dart';
import '../features/onboarding/onboarding_page.dart';
import '../features/pickup/pickup_page.dart';
import '../features/reports/report_pages.dart';
import '../features/waste_bank/bank_pages.dart';
import '../features/waste_scanner/result_page.dart';
import '../features/worker/task_page.dart';
import '../features/worker/worker_shell.dart';
import '../shared/ui.dart';

const _open = ['/login', '/register', '/forgot', '/invitation'];

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier(0);
  ref.listen(sessionProvider, (_, _) => refresh.value++);
  ref.listen(prefsProvider.select((p) => p.onboarded), (_, _) => refresh.value++);
  ref.onDispose(refresh.dispose);
  GoRoute page(String path, Widget Function(GoRouterState s) build) => GoRoute(path: path, pageBuilder: (context, s) => CustomTransitionPage(
        key: s.pageKey, child: build(s), transitionDuration: reduceMotion(context) ? Duration.zero : const Duration(milliseconds: 300),
        transitionsBuilder: (_, a, _, child) { final c = CurvedAnimation(parent: a, curve: Curves.easeOutCubic); return FadeTransition(opacity: c, child: SlideTransition(position: Tween(begin: const Offset(.06, 0), end: Offset.zero).animate(c), child: child)); },
      ));
  return GoRouter(
    initialLocation: '/', refreshListenable: refresh,
    redirect: (_, s) {
      final state = ref.read(sessionProvider), at = s.matchedLocation;
      if ((state.isLoading && !state.hasValue) || state.hasError) return at == '/loading' ? null : '/loading';
      final me = state.valueOrNull;
      if (me == null) { if (!ref.read(prefsProvider).onboarded) return at == '/welcome' ? null : '/welcome'; return _open.contains(at) ? null : '/login'; }
      if (me.mustChangePassword) return at == '/password' ? null : '/password';
      if (at == '/' || at == '/loading' || at == '/welcome' || _open.contains(at)) return me.home;
      if ((at == '/admin' || at == '/home' || at == '/work') && at != me.home) return me.home;
      if (at.startsWith('/task/') && me.role != 'WORKER') return me.home;
      if ((at == '/report/new' || at == '/savings') && me.role != 'CITIZEN') return me.home;
      return null;
    },
    routes: [
      page('/', (_) => const LoadingPage()), page('/loading', (_) => const LoadingPage()), page('/welcome', (_) => const OnboardingPage()), page('/login', (_) => const LoginPage()), page('/register', (_) => const RegisterPage()), page('/forgot', (_) => const ForgotPage()), page('/invitation', (_) => const InvitationPage()), page('/password', (_) => const ChangePasswordPage()),
      page('/home', (_) => const CitizenShell()), page('/work', (_) => const WorkerShell()), page('/admin', (_) => const AdminShell()), page('/pickup/:id', (s) => PickupPage(s.pathParameters['id']!)), page('/task/:id', (s) => TaskPage(s.pathParameters['id']!)), page('/report/new', (_) => const NewReportPage()), page('/report/:id', (s) => ReportPage(s.pathParameters['id']!)),
      page('/banks', (_) => const BanksPage()), page('/bank/:id', (s) => BankPage(s.pathParameters['id']!)), page('/savings', (_) => const SavingsPage()), page('/guide', (_) => const GuidePage()), page('/assistant', (_) => const AssistantPage()), page('/notifications', (_) => const NotificationsPage()),
    ],
  );
});
