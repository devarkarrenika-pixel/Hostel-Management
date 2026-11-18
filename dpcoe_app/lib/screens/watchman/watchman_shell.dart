import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../services/auth_service.dart';
import '../../theme/app_theme.dart';

class WatchmanShell extends StatelessWidget {
  const WatchmanShell({super.key, required this.child});
  final Widget child;

  static const _tabs = [
    (path: '/watchman',             icon: Icons.qr_code_scanner_outlined, activeIcon: Icons.qr_code_scanner,     label: 'Scanner'),
    (path: '/watchman/logs',        icon: Icons.list_alt_outlined,         activeIcon: Icons.list_alt_rounded,    label: 'Logs'),
    (path: '/watchman/emergencies', icon: Icons.sos_outlined,              activeIcon: Icons.sos,                 label: 'SOS'),
  ];

  @override
  Widget build(BuildContext context) {
    final loc = GoRouterState.of(context).matchedLocation;
    int idx = _tabs.indexWhere((t) => loc == t.path);
    if (idx < 0) idx = 0;

    return Scaffold(
      body: child,
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(border: Border(top: BorderSide(color: AppColors.surfaceBorder)), color: AppColors.surface),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: List.generate(_tabs.length, (i) {
                final tab = _tabs[i]; final active = i == idx;
                return Expanded(child: InkWell(
                  onTap: () => context.go(tab.path),
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Icon(active ? tab.activeIcon : tab.icon, size: 24, color: active ? AppColors.primary : AppColors.textMuted),
                    const SizedBox(height: 4),
                    Text(tab.label, style: TextStyle(fontSize: 10, fontWeight: active ? FontWeight.w700 : FontWeight.w400, color: active ? AppColors.primary : AppColors.textMuted)),
                  ])),
                ));
              }),
            ),
          ),
        ),
      ),
    );
  }
}
