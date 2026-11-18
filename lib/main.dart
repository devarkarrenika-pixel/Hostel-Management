import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/auth_state.dart';
import 'core/theme.dart';
import 'screens/login_screen.dart';
import 'screens/security/security_shell.dart';
import 'screens/student/student_shell.dart';
import 'screens/warden/warden_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final auth = AuthState();
  await auth.restore();
  runApp(ChangeNotifierProvider.value(value: auth, child: const GatepassApp()));
}

class GatepassApp extends StatelessWidget {
  const GatepassApp({super.key});

  @override
  Widget build(BuildContext context) {
    final role = context.select<AuthState, Role>((a) => a.role);
    return MaterialApp(
      title: 'DPCOE Gatepass',
      debugShowCheckedModeBanner: false,
      navigatorKey: navigatorKey,
      theme: buildTheme(),
      home: switch (role) {
        Role.student => const StudentShell(),
        Role.warden => const WardenShell(),
        Role.security => const SecurityShell(),
        Role.none => const LoginScreen(),
      },
    );
  }
}
