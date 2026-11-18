import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import '../../services/auth_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/logo_header.dart';

class WardenDashboard extends StatefulWidget {
  const WardenDashboard({super.key});
  @override State<WardenDashboard> createState() => _WardenDashboardState();
}

class _WardenDashboardState extends State<WardenDashboard> {
  Map? _stats;
  bool _loading = true;

  @override void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final d = await context.read<AuthService>().get('/api/stats');
      if (mounted) setState(() { _stats = d; _loading = false; });
    } catch(_) { if(mounted) setState(()=>_loading=false); }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.read<AuthService>();
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: RefreshIndicator(
        onRefresh: _load,
        child: CustomScrollView(slivers: [
          SliverAppBar(
            pinned: true, expandedHeight: 140,
            backgroundColor: AppColors.primary,
            flexibleSpace: FlexibleSpaceBar(
              background: Container(
                decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0xFF172554), Color(0xFF1E3A8A)], begin: Alignment.topLeft, end: Alignment.bottomRight)),
                child: SafeArea(child: Padding(padding: const EdgeInsets.fromLTRB(20, 16, 20, 20), child: Row(children: [
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                    Text('Warden Dashboard', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Colors.white)),
                    const SizedBox(height: 4),
                    Text('Welcome back, ${auth.name ?? "Warden"}', style: TextStyle(fontSize: 13, color: Colors.white.withOpacity(0.65))),
                  ])),
                  IconButton(icon: const Icon(Icons.logout_rounded, color: Colors.white70), onPressed: () async { await auth.logout(); if(context.mounted) context.go('/login'); }),
                ]))),
              ),
            ),
          ),

          SliverPadding(
            padding: const EdgeInsets.all(20),
            sliver: SliverList(delegate: SliverChildListDelegate([
              if (_loading)
                const Center(child: Padding(padding: EdgeInsets.all(40), child: CircularProgressIndicator()))
              else ...[
                Row(children: [
                  Expanded(child: _stat('Total Students', '${_stats?['total_students'] ?? 0}', Icons.people_outline, AppColors.primary)),
                  const SizedBox(width: 12),
                  Expanded(child: _stat('Pending Requests', '${_stats?['pending_gatepasses'] ?? 0}', Icons.pending_actions_outlined, AppColors.warning)),
                ]),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(child: _stat('Active Passes', '${_stats?['active_gatepasses'] ?? 0}', Icons.confirmation_number_outlined, AppColors.success)),
                  const SizedBox(width: 12),
                  Expanded(child: _stat('Emergencies', '${_stats?['new_emergencies'] ?? 0}', Icons.sos_outlined, AppColors.error)),
                ]),
                const SizedBox(height: 28),

                const Text('Quick Actions', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
                const SizedBox(height: 14),
                _action(context, 'Review Pending Requests', 'Approve or reject gatepass applications', Icons.pending_actions_rounded, '/warden/requests', AppColors.warning),
                const SizedBox(height: 10),
                _action(context, 'Manage Students', 'View all registered hostel students', Icons.people_rounded, '/warden/students', AppColors.primary),
                const SizedBox(height: 10),
                _action(context, 'Gatepass History', 'View all approved & rejected passes', Icons.history_rounded, '/warden/history', AppColors.accent),
              ],
            ])),
          ),
        ]),
      ),
    );
  }

  Widget _stat(String label, String val, IconData icon, Color color) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.surfaceBorder)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(icon, size: 20, color: color),
      const SizedBox(height: 10),
      Text(val, style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: color)),
      Text(label, style: const TextStyle(fontSize: 11, color: AppColors.textMuted, fontWeight: FontWeight.w500)),
    ]),
  );

  Widget _action(BuildContext ctx, String title, String sub, IconData icon, String path, Color color) => GestureDetector(
    onTap: () => ctx.go(path),
    child: Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.surfaceBorder)),
      child: Row(children: [
        Container(width: 44, height: 44, decoration: BoxDecoration(color: color.withOpacity(0.1), borderRadius: BorderRadius.circular(12)), child: Icon(icon, color: color, size: 22)),
        const SizedBox(width: 14),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
          const SizedBox(height: 2),
          Text(sub, style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
        ])),
        const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: AppColors.textMuted),
      ]),
    ),
  );
}
