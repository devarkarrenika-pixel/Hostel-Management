import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../services/auth_service.dart';
import '../../theme/app_theme.dart';

class WardenHistoryScreen extends StatefulWidget {
  const WardenHistoryScreen({super.key});
  @override State<WardenHistoryScreen> createState() => _WardenHistoryScreenState();
}

class _WardenHistoryScreenState extends State<WardenHistoryScreen> {
  List _all = [], _filtered = [];
  String _filter = 'All';
  bool _loading = true;

  @override void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final d = await context.read<AuthService>().get('/api/warden/gatepasses');
      if (mounted) setState(() { _all = (d['gatepasses'] as List?) ?? []; _applyFilter(); _loading = false; });
    } catch(_) { if(mounted) setState(()=>_loading=false); }
  }

  void _applyFilter() {
    _filtered = _filter == 'All' ? _all : _all.where((g) => g['status'] == _filter).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: const Text('Gatepass History'),
        backgroundColor: AppColors.surface,
        bottom: PreferredSize(preferredSize: const Size.fromHeight(52), child: Column(children: [
          const Divider(height: 1, color: AppColors.surfaceBorder),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8), child: Row(children: [
            for (final f in ['All', 'Approved', 'Pending', 'Rejected'])
              Padding(padding: const EdgeInsets.only(right: 8), child: GestureDetector(
                onTap: () => setState(() { _filter = f; _applyFilter(); }),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: BoxDecoration(
                    color: _filter == f ? AppColors.primary : AppColors.surface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: _filter == f ? AppColors.primary : AppColors.surfaceBorder),
                  ),
                  child: Text(f, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _filter == f ? Colors.white : AppColors.textSecondary)),
                ),
              )),
          ])),
        ])),
        actions: [IconButton(icon: const Icon(Icons.refresh_rounded), onPressed: _load)],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _loading
          ? const Center(child: CircularProgressIndicator())
          : _filtered.isEmpty
            ? const Center(child: Text('No records found', style: TextStyle(color: AppColors.textMuted)))
            : ListView.separated(
                padding: const EdgeInsets.all(14),
                itemCount: _filtered.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (_, i) {
                  final g = _filtered[i];
                  final status = g['status'] ?? 'Pending';
                  final (bg, fg) = switch (status.toLowerCase()) {
                    'approved' => (AppColors.successBg, AppColors.success),
                    'rejected' => (AppColors.errorBg,   AppColors.error),
                    _          => (const Color(0xFFFFFBEB), AppColors.warning),
                  };
                  return Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.surfaceBorder)),
                    child: Row(children: [
                      Container(width: 4, height: 60, decoration: BoxDecoration(color: fg, borderRadius: BorderRadius.circular(4))),
                      const SizedBox(width: 14),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          Text(g['gatepass_id'] ?? '', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, fontFamily: 'monospace', color: AppColors.textPrimary)),
                          const Spacer(),
                          Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3), decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
                            child: Text(status, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: fg))),
                        ]),
                        const SizedBox(height: 4),
                        Text(g['name'] ?? '', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textPrimary)),
                        const SizedBox(height: 2),
                        Text('${g["purpose"] ?? ""} · ${g["leave_date"] ?? ""}', style: const TextStyle(fontSize: 11, color: AppColors.textMuted), overflow: TextOverflow.ellipsis),
                        if ((g['denial_reason'] as String? ?? '').isNotEmpty)
                          Padding(padding: const EdgeInsets.only(top: 4), child: Text('Reason: ${g["denial_reason"]}', style: const TextStyle(fontSize: 11, color: AppColors.error))),
                      ])),
                    ]),
                  );
                },
              ),
      ),
    );
  }
}
