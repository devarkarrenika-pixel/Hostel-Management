import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../services/auth_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/logo_header.dart';

class MyGatepassesScreen extends StatefulWidget {
  const MyGatepassesScreen({super.key});
  @override State<MyGatepassesScreen> createState() => _MyGatepassesScreenState();
}

class _MyGatepassesScreenState extends State<MyGatepassesScreen> {
  List _passes = [];
  bool _loading = true;

  @override void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final d = await context.read<AuthService>().get('/api/student/gatepasses');
      if (mounted) setState(() { _passes = (d['gatepasses'] as List?) ?? []; _loading = false; });
    } catch (_) { if (mounted) setState(() => _loading = false); }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: const Text('My Gatepasses'),
        backgroundColor: AppColors.surface,
        bottom: PreferredSize(preferredSize: const Size.fromHeight(1), child: Divider(height: 1, color: AppColors.surfaceBorder)),
        actions: [IconButton(icon: const Icon(Icons.refresh_rounded), onPressed: _load)],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _loading
          ? const Center(child: CircularProgressIndicator())
          : _passes.isEmpty
            ? const EmptyState(icon: Icons.confirmation_number_outlined, title: 'No Gatepasses Yet', subtitle: 'Your gatepass requests will appear here once submitted.')
            : ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: _passes.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (_, i) => _PassTile(pass: _passes[i]),
              ),
      ),
    );
  }
}

class _PassTile extends StatelessWidget {
  const _PassTile({required this.pass});
  final Map pass;

  void _showQR(BuildContext context) {
    showModalBottomSheet(
      context: context, isScrollControlled: true, useRootNavigator: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => Container(
        padding: const EdgeInsets.all(28),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 48, height: 4, margin: const EdgeInsets.only(bottom: 24), decoration: BoxDecoration(color: AppColors.surfaceBorder, borderRadius: BorderRadius.circular(4))),
          const Text('Verification QR Code', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text(pass['gatepass_id'] ?? '', style: const TextStyle(fontSize: 13, color: AppColors.textMuted, fontFamily: 'monospace')),
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.surfaceBorder)),
            child: QrImageView(data: pass['gatepass_id'] ?? '', version: QrVersions.auto, size: 220),
          ),
          const SizedBox(height: 20),
          const Text('Show this QR code to the watchman at the gate', textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: AppColors.textMuted)),
          const SizedBox(height: 20),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final status = pass['status'] ?? 'Pending';
    final (bg, fg) = switch (status.toLowerCase()) {
      'approved' => (AppColors.successBg, AppColors.success),
      'rejected' => (AppColors.errorBg,   AppColors.error),
      _          => (const Color(0xFFFFFBEB), AppColors.warning),
    };
    return Container(
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.surfaceBorder)),
      child: Column(children: [
        // Header
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(color: bg.withOpacity(0.5), borderRadius: const BorderRadius.vertical(top: Radius.circular(14))),
          child: Row(children: [
            Expanded(child: Text(pass['gatepass_id'] ?? '', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, fontFamily: 'monospace'))),
            Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20), border: Border.all(color: fg.withOpacity(0.3))),
              child: Text(status, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: fg))),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(pass['purpose'] ?? '', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.textPrimary)),
            const SizedBox(height: 10),
            Row(children: [
              const Icon(Icons.calendar_today_outlined, size: 13, color: AppColors.textMuted),
              const SizedBox(width: 6),
              Text('${pass['leave_date']} at ${pass['leave_time']}', style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
              const Spacer(),
              Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2), decoration: BoxDecoration(color: AppColors.primaryLight, borderRadius: BorderRadius.circular(20)),
                child: Text('${pass['days']}d', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.primary))),
            ]),
            if (pass['denial_reason'] != null && (pass['denial_reason'] as String).isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: AppColors.errorBg, borderRadius: BorderRadius.circular(8)),
                child: Text('Reason: ${pass['denial_reason']}', style: const TextStyle(fontSize: 12, color: AppColors.error))),
            ],
            if (status == 'Approved') ...[
              const SizedBox(height: 12),
              SizedBox(width: double.infinity, child: OutlinedButton.icon(
                onPressed: () => _showQR(context),
                icon: const Icon(Icons.qr_code_2_rounded, size: 18),
                label: const Text('View QR Code'),
              )),
            ],
          ]),
        ),
      ]),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, required this.subtitle});
  final IconData icon;
  final String title, subtitle;
  @override
  Widget build(BuildContext context) => Center(child: Padding(padding: const EdgeInsets.all(40), child: Column(mainAxisSize: MainAxisSize.min, children: [
    Container(width: 72, height: 72, decoration: BoxDecoration(color: AppColors.primaryLight, borderRadius: BorderRadius.circular(20)), child: Icon(icon, size: 32, color: AppColors.primary)),
    const SizedBox(height: 20),
    Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
    const SizedBox(height: 8),
    Text(subtitle, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: AppColors.textMuted, height: 1.5)),
  ])));
}
