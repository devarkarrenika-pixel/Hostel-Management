import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../services/auth_service.dart';
import '../../theme/app_theme.dart';

class WardenShell extends StatelessWidget {
  const WardenShell({super.key, required this.child});
  final Widget child;

  static const _tabs = [
    (path: '/warden',          icon: Icons.dashboard_outlined,        activeIcon: Icons.dashboard_rounded,     label: 'Dashboard'),
    (path: '/warden/requests', icon: Icons.pending_actions_outlined,  activeIcon: Icons.pending_actions,       label: 'Requests'),
    (path: '/warden/students', icon: Icons.people_outline_rounded,    activeIcon: Icons.people_rounded,        label: 'Students'),
    (path: '/warden/history',  icon: Icons.history_rounded,           activeIcon: Icons.history_rounded,       label: 'History'),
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
