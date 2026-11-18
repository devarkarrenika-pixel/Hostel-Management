import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../services/auth_service.dart';
import '../../theme/app_theme.dart';
import '../../theme/constants.dart';

class WardenRequestsScreen extends StatefulWidget {
  const WardenRequestsScreen({super.key});
  @override State<WardenRequestsScreen> createState() => _WardenRequestsScreenState();
}

class _WardenRequestsScreenState extends State<WardenRequestsScreen> {
  List _pending = [];
  bool _loading = true;

  @override void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final d = await context.read<AuthService>().get('/api/warden/gatepasses');
      if (mounted) setState(() {
        _pending = ((d['gatepasses'] as List?) ?? []).where((g) => g['status'] == 'Pending').toList();
        _loading = false;
      });
    } catch(_) { if(mounted) setState(()=>_loading=false); }
  }

  Future<void> _decide(String id, String status, {String reason = ''}) async {
    try {
      await context.read<AuthService>().post('/api/warden/gatepass/$id', {'status': status, 'reason': reason});
      _msg(status == 'Approved' ? 'Gatepass approved ✓' : 'Gatepass rejected', error: status != 'Approved');
      _load();
    } catch(e) { _msg('$e', error: true); }
  }

  void _rejectDialog(String id) {
    final ctrl = TextEditingController();
    showDialog(context: context, builder: (_) => AlertDialog(
      title: const Text('Reason for Rejection', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      content: TextField(controller: ctrl, decoration: const InputDecoration(hintText: 'Enter reason...'), maxLines: 3),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        ElevatedButton(onPressed: () { Navigator.pop(context); _decide(id, 'Rejected', reason: ctrl.text.isNotEmpty ? ctrl.text : 'Not specified'); }, child: const Text('Reject')),
      ],
    ));
  }

  void _msg(String m, {bool error = false}) => ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(m), backgroundColor: error ? AppColors.error : AppColors.success, behavior: SnackBarBehavior.floating));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: Text('Pending Requests${_pending.isNotEmpty ? " (${_pending.length})" : ""}'),
        backgroundColor: AppColors.surface,
        bottom: PreferredSize(preferredSize: const Size.fromHeight(1), child: Divider(height: 1, color: AppColors.surfaceBorder)),
        actions: [IconButton(icon: const Icon(Icons.refresh_rounded), onPressed: _load)],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _loading
          ? const Center(child: CircularProgressIndicator())
          : _pending.isEmpty
            ? _empty()
            : ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: _pending.length,
                separatorBuilder: (_, __) => const SizedBox(height: 12),
                itemBuilder: (_, i) => _RequestCard(gatepass: _pending[i], onApprove: () => _decide(_pending[i]['gatepass_id'], 'Approved'), onReject: () => _rejectDialog(_pending[i]['gatepass_id'])),
              ),
      ),
    );
  }

  Widget _empty() => Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
    Container(width: 72, height: 72, decoration: BoxDecoration(color: AppColors.successBg, borderRadius: BorderRadius.circular(20)), child: const Icon(Icons.check_circle_outline, size: 36, color: AppColors.success)),
    const SizedBox(height: 20),
    const Text('All Clear!', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
    const SizedBox(height: 8),
    const Text('No pending gatepass requests.', style: TextStyle(color: AppColors.textMuted)),
  ]));
}

class _RequestCard extends StatelessWidget {
  const _RequestCard({required this.gatepass, required this.onApprove, required this.onReject});
  final Map gatepass;
  final VoidCallback onApprove, onReject;

  @override
  Widget build(BuildContext context) {
    final g = gatepass;
    final photoPath = g['photo_path'];
    final photoUrl  = photoPath != null ? '${AppConstants.baseUrl}/$photoPath' : null;

    return Container(
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.surfaceBorder)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // Student identity header
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            // Photo
            Container(
              width: 56, height: 66,
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: AppColors.primaryBorder, width: 1.5)),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(9),
                child: photoUrl != null
                  ? CachedNetworkImage(imageUrl: photoUrl, fit: BoxFit.cover, errorWidget: (_, __, ___) => const Icon(Icons.person, color: AppColors.textMuted))
                  : Container(color: AppColors.primaryLight, child: const Icon(Icons.person, color: AppColors.primary, size: 28)),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(g['name'] ?? '—', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
              const SizedBox(height: 2),
              Text(g['student_id'] ?? '', style: const TextStyle(fontSize: 12, color: AppColors.textMuted, fontFamily: 'monospace')),
              const SizedBox(height: 4),
              Wrap(spacing: 6, children: [
                _chip(Icons.school_outlined, g['branch'] ?? ''),
                _chip(Icons.phone_outlined, g['contact'] ?? ''),
              ]),
            ])),
          ]),
        ),

        const Divider(height: 1, color: AppColors.surfaceBorder),

        // Hostel info
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(children: [
            _badge(Icons.door_front_door_outlined, 'Rm ${g["room"] ?? "—"}'),
            if ((g['block'] as String? ?? '').isNotEmpty) ...[const SizedBox(width: 8), _badge(Icons.apartment_outlined, 'Blk ${g["block"]}')],
            if ((g['floor'] as String? ?? '').isNotEmpty) ...[const SizedBox(width: 8), _badge(Icons.layers_outlined, g['floor'])],
          ]),
        ),

        // Gatepass details
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(g['purpose'] ?? '', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.textPrimary)),
            const SizedBox(height: 8),
            Row(children: [
              const Icon(Icons.calendar_today_outlined, size: 13, color: AppColors.textMuted),
              const SizedBox(width: 6),
              Text('${g["leave_date"]} at ${g["leave_time"]}', style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
              const Spacer(),
              Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), decoration: BoxDecoration(color: AppColors.primaryLight, borderRadius: BorderRadius.circular(20)),
                child: Text('${g["days"]} day(s)', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.primary))),
            ]),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: OutlinedButton.icon(
                onPressed: onReject,
                icon: const Icon(Icons.close_rounded, size: 16),
                label: const Text('Reject'),
                style: OutlinedButton.styleFrom(foregroundColor: AppColors.error, side: const BorderSide(color: AppColors.error), padding: const EdgeInsets.symmetric(vertical: 10)),
              )),
              const SizedBox(width: 10),
              Expanded(child: ElevatedButton.icon(
                onPressed: onApprove,
                icon: const Icon(Icons.check_rounded, size: 16),
                label: const Text('Approve'),
                style: ElevatedButton.styleFrom(backgroundColor: AppColors.success, padding: const EdgeInsets.symmetric(vertical: 10), elevation: 0),
              )),
            ]),
          ]),
        ),
      ]),
    );
  }

  Widget _chip(IconData icon, String label) => label.isEmpty ? const SizedBox() : Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
    decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(20), border: Border.all(color: AppColors.surfaceBorder)),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 10, color: AppColors.textMuted),
      const SizedBox(width: 4),
      Text(label, style: const TextStyle(fontSize: 10, color: AppColors.textSecondary, fontWeight: FontWeight.w500)),
    ]),
  );

  Widget _badge(IconData icon, String label) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(8), border: Border.all(color: AppColors.surfaceBorder)),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 12, color: AppColors.primary),
      const SizedBox(width: 5),
      Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.textPrimary)),
    ]),
  );
}
