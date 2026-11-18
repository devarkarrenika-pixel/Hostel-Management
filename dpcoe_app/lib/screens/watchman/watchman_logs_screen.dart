import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../services/auth_service.dart';
import '../../theme/app_theme.dart';

class WatchmanLogsScreen extends StatefulWidget {
  const WatchmanLogsScreen({super.key});
  @override State<WatchmanLogsScreen> createState() => _WatchmanLogsScreenState();
}

class _WatchmanLogsScreenState extends State<WatchmanLogsScreen> {
  List _logs = [];
  bool _loading = true;

  @override void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final d = await context.read<AuthService>().get('/api/watchman/logs');
      if (mounted) setState(() { _logs = (d['movements'] as List?) ?? []; _loading = false; });
    } catch(_) { if(mounted) setState(()=>_loading=false); }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: const Text('Movement Logs'),
        backgroundColor: AppColors.surface,
        bottom: PreferredSize(preferredSize: const Size.fromHeight(1), child: Divider(height: 1, color: AppColors.surfaceBorder)),
        actions: [IconButton(icon: const Icon(Icons.refresh_rounded), onPressed: _load)],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _loading
          ? const Center(child: CircularProgressIndicator())
          : _logs.isEmpty
            ? const Center(child: Text('No movement logs recorded', style: TextStyle(color: AppColors.textMuted)))
            : ListView.separated(
                padding: const EdgeInsets.all(14),
                itemCount: _logs.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (_, i) {
                  final m = _logs[i];
                  final type = m['event_type'] ?? '';
                  final (color, icon) = switch (type) {
                    'LEFT_HOSTEL'          => (AppColors.warning, Icons.logout_rounded),
                    'REACHED_DESTINATION'  => (AppColors.success, Icons.location_on_rounded),
                    'LEFT_DESTINATION'     => (AppColors.accent,  Icons.directions_walk_rounded),
                    'RETURNED'             => (AppColors.primary, Icons.login_rounded),
                    _                      => (AppColors.textMuted, Icons.sync_alt_rounded),
                  };
                  return Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.surfaceBorder)),
                    child: Row(children: [
                      Container(width: 40, height: 40, decoration: BoxDecoration(color: color.withOpacity(0.1), borderRadius: BorderRadius.circular(10)), child: Icon(icon, color: color, size: 20)),
                      const SizedBox(width: 12),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(m['student_name'] ?? m['student_id'] ?? '—', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
                        const SizedBox(height: 2),
                        Text('${m["gatepass_id"] ?? ""} · ${type.replaceAll("_", " ")}', style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
                      ])),
                      Text(m['event_time']?.toString().substring(0, 16) ?? '', style: const TextStyle(fontSize: 10, color: AppColors.textMuted)),
                    ]),
                  );
                },
              ),
      ),
    );
  }
}

class WatchmanEmergenciesScreen extends StatefulWidget {
  const WatchmanEmergenciesScreen({super.key});
  @override State<WatchmanEmergenciesScreen> createState() => _WatchmanEmergenciesScreenState();
}

class _WatchmanEmergenciesScreenState extends State<WatchmanEmergenciesScreen> {
  List _alerts = [];
  bool _loading = true;

  @override void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final d = await context.read<AuthService>().get('/api/watchman/emergencies');
      if (mounted) setState(() { _alerts = (d['emergencies'] as List?) ?? []; _loading = false; });
    } catch(_) { if(mounted) setState(()=>_loading=false); }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: const Text('SOS Alerts'),
        backgroundColor: AppColors.surface,
        bottom: PreferredSize(preferredSize: const Size.fromHeight(1), child: Divider(height: 1, color: AppColors.surfaceBorder)),
        actions: [IconButton(icon: const Icon(Icons.refresh_rounded), onPressed: _load)],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _loading
          ? const Center(child: CircularProgressIndicator())
          : _alerts.isEmpty
            ? const Center(child: Padding(padding: EdgeInsets.all(40), child: Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.check_circle_outline, size: 64, color: AppColors.success),
                SizedBox(height: 16),
                Text('No Active SOS Alerts', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                SizedBox(height: 8),
                Text('All clear — no emergency reports.', style: TextStyle(color: AppColors.textMuted)),
              ])))
            : ListView.separated(
                padding: const EdgeInsets.all(14),
                itemCount: _alerts.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (_, i) {
                  final a = _alerts[i];
                  final isNew = a['status'] == 'NEW';
                  return Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: isNew ? AppColors.error.withOpacity(0.4) : AppColors.surfaceBorder, width: isNew ? 2 : 1),
                    ),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Container(
                        width: 40, height: 40,
                        decoration: BoxDecoration(color: isNew ? AppColors.errorBg : AppColors.bg, shape: BoxShape.circle),
                        child: Icon(Icons.sos_rounded, color: isNew ? AppColors.error : AppColors.textMuted, size: 20),
                      ),
                      const SizedBox(width: 12),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          Text(a['student_id'] ?? '—', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
                          const SizedBox(width: 8),
                          if (isNew) Container(padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2), decoration: BoxDecoration(color: AppColors.errorBg, borderRadius: BorderRadius.circular(20)),
                            child: const Text('NEW', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.error))),
                        ]),
                        const SizedBox(height: 4),
                        Text(a['message'] ?? '', style: const TextStyle(fontSize: 13, color: AppColors.textSecondary, height: 1.4)),
                        const SizedBox(height: 6),
                        Text(a['created_at']?.toString().substring(0, 16) ?? '', style: const TextStyle(fontSize: 11, color: AppColors.textMuted)),
                      ])),
                    ]),
                  );
                },
              ),
      ),
    );
  }
}
