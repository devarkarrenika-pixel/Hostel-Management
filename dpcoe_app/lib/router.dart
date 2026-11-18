import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'services/auth_service.dart';
import 'screens/splash_screen.dart';
import 'screens/login_screen.dart';
import 'screens/register_screen.dart';
import 'screens/forgot_password_screen.dart';
import 'screens/student/student_shell.dart';
import 'screens/student/student_dashboard.dart';
import 'screens/student/apply_gatepass_screen.dart';
import 'screens/student/my_gatepasses_screen.dart';
import 'screens/student/movement_screen.dart';
import 'screens/student/sos_screen.dart';
import 'screens/warden/warden_shell.dart';
import 'screens/warden/warden_dashboard.dart';
import 'screens/warden/warden_requests_screen.dart';
import 'screens/warden/warden_students_screen.dart';
import 'screens/warden/warden_history_screen.dart';
import 'screens/watchman/watchman_shell.dart';
import 'screens/watchman/watchman_scanner_screen.dart';
import 'screens/watchman/watchman_logs_screen.dart';

final _rootKey = GlobalKey<NavigatorState>();

GoRouter appRouter(AuthService auth) => GoRouter(
  navigatorKey: _rootKey,
  initialLocation: '/splash',
  refreshListenable: auth,
  redirect: (ctx, state) {
    final loggedIn = auth.isLoggedIn;
    final loc = state.matchedLocation;
    final publicRoutes = ['/splash', '/login', '/register', '/forgot-password'];
    final isPublic = publicRoutes.any((r) => loc.startsWith(r));

    if (!loggedIn && !isPublic) return '/login';
    if (loggedIn && (loc == '/login' || loc == '/register')) {
      return _homeForRole(auth.role);
    }
    return null;
  },
  routes: [
    GoRoute(path: '/splash',           builder: (_, __) => const SplashScreen()),
    GoRoute(path: '/login',            builder: (_, __) => const LoginScreen()),
    GoRoute(path: '/register',         builder: (_, __) => const RegisterScreen()),
    GoRoute(path: '/forgot-password',  builder: (_, __) => const ForgotPasswordScreen()),

    // ── Student shell ─────────────────────────────────────────────────────
    ShellRoute(
      builder: (_, __, child) => StudentShell(child: child),
      routes: [
        GoRoute(path: '/student',          builder: (_, __) => const StudentDashboard()),
        GoRoute(path: '/student/apply',    builder: (_, __) => const ApplyGatepassScreen()),
        GoRoute(path: '/student/passes',   builder: (_, __) => const MyGatepassesScreen()),
        GoRoute(path: '/student/movement', builder: (_, __) => const MovementScreen()),
        GoRoute(path: '/student/sos',      builder: (_, __) => const SosScreen()),
      ],
    ),

    // ── Warden shell ──────────────────────────────────────────────────────
    ShellRoute(
      builder: (_, __, child) => WardenShell(child: child),
      routes: [
        GoRoute(path: '/warden',           builder: (_, __) => const WardenDashboard()),
        GoRoute(path: '/warden/requests',  builder: (_, __) => const WardenRequestsScreen()),
        GoRoute(path: '/warden/students',  builder: (_, __) => const WardenStudentsScreen()),
        GoRoute(path: '/warden/history',   builder: (_, __) => const WardenHistoryScreen()),
      ],
    ),

    // ── Watchman shell ────────────────────────────────────────────────────
    ShellRoute(
      builder: (_, __, child) => WatchmanShell(child: child),
      routes: [
        GoRoute(path: '/watchman',              builder: (_, __) => const WatchmanScannerScreen()),
        GoRoute(path: '/watchman/logs',         builder: (_, __) => const WatchmanLogsScreen()),
        GoRoute(path: '/watchman/emergencies',  builder: (_, __) => const WatchmanEmergenciesScreen()),
      ],
    ),
  ],
);

String _homeForRole(String? role) {
  return switch (role) {
    'warden'   => '/warden',
    'watchman' => '/watchman',
    _          => '/student',
  };
}
