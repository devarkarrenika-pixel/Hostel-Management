import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../services/auth_service.dart';
import '../../theme/app_theme.dart';

class StudentShell extends StatelessWidget {
  const StudentShell({super.key, required this.child});
  final Widget child;

  static const _tabs = [
    (path: '/student',          icon: Icons.home_outlined,         activeIcon: Icons.home_rounded,         label: 'Home'),
    (path: '/student/apply',    icon: Icons.add_circle_outline,    activeIcon: Icons.add_circle_rounded,   label: 'Apply'),
    (path: '/student/passes',   icon: Icons.confirmation_number_outlined, activeIcon: Icons.confirmation_number, label: 'My Passes'),
    (path: '/student/movement', icon: Icons.transfer_within_a_station_outlined, activeIcon: Icons.transfer_within_a_station, label: 'Movement'),
    (path: '/student/sos',      icon: Icons.sos_outlined,          activeIcon: Icons.sos,                  label: 'SOS'),
  ];

  @override
  Widget build(BuildContext context) {
    final loc = GoRouterState.of(context).matchedLocation;
    int idx = _tabs.indexWhere((t) => loc.startsWith(t.path));
    if (idx < 0) idx = 0;

    return Scaffold(
      body: child,
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AppColors.surfaceBorder)),
          color: AppColors.surface,
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: List.generate(_tabs.length, (i) {
                final tab = _tabs[i];
                final active = i == idx;
                return Expanded(
                  child: InkWell(
                    onTap: () => context.go(tab.path),
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(active ? tab.activeIcon : tab.icon, size: 24, color: active ? AppColors.primary : AppColors.textMuted),
                          const SizedBox(height: 4),
                          Text(tab.label, style: TextStyle(fontSize: 10, fontWeight: active ? FontWeight.w700 : FontWeight.w400, color: active ? AppColors.primary : AppColors.textMuted)),
                        ],
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
        ),
      ),
    );
  }
}
