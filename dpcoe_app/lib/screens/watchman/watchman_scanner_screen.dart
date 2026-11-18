import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:go_router/go_router.dart';
import '../../services/auth_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_button.dart';

class WatchmanScannerScreen extends StatefulWidget {
  const WatchmanScannerScreen({super.key});
  @override State<WatchmanScannerScreen> createState() => _WatchmanScannerScreenState();
}

class _WatchmanScannerScreenState extends State<WatchmanScannerScreen> {
  final _ctrl = MobileScannerController();
  Map? _verified;
  bool _scanning = true;
  bool _loading = false;
  String _selectedType = 'LEFT_HOSTEL';

  static const _types = [
    ('LEFT_HOSTEL', 'Left Hostel', Icons.logout_rounded, AppColors.warning),
    ('REACHED_DESTINATION', 'Reached Dest.', Icons.location_on_rounded, AppColors.success),
    ('LEFT_DESTINATION', 'Left Dest.', Icons.directions_walk_rounded, AppColors.accent),
    ('RETURNED', 'Returned', Icons.login_rounded, AppColors.primary),
  ];

  void _onDetect(BarcodeCapture cap) {
    if (!_scanning) return;
    final code = cap.barcodes.firstOrNull?.rawValue;
    if (code != null && code.startsWith('GP-')) {
      setState(() => _scanning = false);
      _ctrl.stop();
      _verify(code);
    }
  }

  Future<void> _verify(String id) async {
    setState(() => _loading = true);
    try {
      final res = await context.read<AuthService>().get('/api/watchman/verify/$id');
      if (mounted) setState(() { _verified = res; _loading = false; });
    } catch(e) { _msg('$e', error: true); if(mounted) setState(()=>_loading=false); }
  }

  Future<void> _record() async {
    if (_verified == null) return;
    setState(() => _loading = true);
    try {
      final res = await context.read<AuthService>().post('/api/watchman/movement', {
        'gatepass_id': _verified!['gatepass']?['gatepass_id'],
        'event_type':  _selectedType,
      });
      _msg(res['message'] ?? 'Movement recorded');
      _reset();
    } catch(e) { _msg('$e', error: true); } finally { if(mounted) setState(()=>_loading=false); }
  }

  void _reset() { setState(() { _verified = null; _scanning = true; }); _ctrl.start(); }
  void _msg(String m, {bool error = false}) => ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(m), backgroundColor: error ? AppColors.error : AppColors.success, behavior: SnackBarBehavior.floating));

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final auth = context.read<AuthService>();
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: const Text('QR Scanner'),
        backgroundColor: AppColors.surface,
        bottom: PreferredSize(preferredSize: const Size.fromHeight(1), child: Divider(height: 1, color: AppColors.surfaceBorder)),
        actions: [IconButton(icon: const Icon(Icons.logout_rounded), onPressed: () async { await auth.logout(); if(context.mounted) context.go('/login'); })],
      ),
      body: _verified != null ? _verifiedView() : _scannerView(),
    );
  }

  Widget _scannerView() => Column(children: [
    Expanded(
      child: Stack(children: [
        MobileScanner(controller: _ctrl, onDetect: _onDetect),
        // Overlay frame
        Center(
          child: Container(
            width: 220, height: 220,
            decoration: BoxDecoration(
              border: Border.all(color: Colors.white, width: 2.5),
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        ),
        if (_loading) Container(color: Colors.black38, child: const Center(child: CircularProgressIndicator(color: Colors.white))),
      ]),
    ),
    Container(
      padding: const EdgeInsets.all(20),
      decoration: const BoxDecoration(color: AppColors.surface, border: Border(top: BorderSide(color: AppColors.surfaceBorder))),
      child: Column(children: [
        const Text('Point camera at gatepass QR code', style: TextStyle(fontSize: 13, color: AppColors.textSecondary)),
        const SizedBox(height: 14),
        // Manual entry
        OutlinedButton.icon(
          onPressed: _manualEntry,
          icon: const Icon(Icons.keyboard_outlined, size: 18),
          label: const Text('Enter ID Manually'),
        ),
      ]),
    ),
  ]);

  void _manualEntry() {
    final ctrl = TextEditingController();
    showDialog(context: context, builder: (_) => AlertDialog(
      title: const Text('Enter Gatepass ID', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      content: TextField(controller: ctrl, decoration: const InputDecoration(hintText: 'GP-XXXXXXXXXX'), textCapitalization: TextCapitalization.characters),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        ElevatedButton(onPressed: () { Navigator.pop(context); final id = ctrl.text.trim(); if (id.isNotEmpty) _verify(id); }, child: const Text('Verify')),
      ],
    ));
  }

  Widget _verifiedView() {
    final g = _verified?['gatepass'] as Map?;
    final s = _verified?['student'] as Map?;
    final ok = _verified?['ok'] == true;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // Status banner
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: ok ? AppColors.successBg : AppColors.errorBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: ok ? AppColors.successBorder : AppColors.error.withOpacity(0.3)),
          ),
          child: Row(children: [
            Icon(ok ? Icons.check_circle_rounded : Icons.cancel_rounded, color: ok ? AppColors.success : AppColors.error, size: 28),
            const SizedBox(width: 12),
            Expanded(child: Text(ok ? 'Valid Gatepass Verified' : _verified?['message'] ?? 'Invalid', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: ok ? AppColors.success : AppColors.error))),
          ]),
        ),

        if (ok && g != null && s != null) ...[
          const SizedBox(height: 16),
          // Student card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.surfaceBorder)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Student', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.textMuted, letterSpacing: 0.5)),
              const SizedBox(height: 8),
              Text(s['name'] ?? '', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
              Text('${s["student_id"]} · ${s["branch"] ?? ""}', style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
              const Divider(height: 20),
              _row('Pass ID',  g['gatepass_id'] ?? ''),
              _row('Purpose',  g['purpose'] ?? ''),
              _row('Leave',    '${g["leave_date"]} at ${g["leave_time"]}'),
              _row('Return',   g['return_date'] ?? ''),
              _row('Status',   g['status'] ?? ''),
            ]),
          ),
          const SizedBox(height: 20),
          // Movement type selector
          const Text('Movement Type', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.textSecondary)),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: _types.map((t) {
            final active = _selectedType == t.$1;
            return GestureDetector(
              onTap: () => setState(() => _selectedType = t.$1),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: active ? t.$4.withOpacity(0.1) : AppColors.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: active ? t.$4 : AppColors.surfaceBorder, width: active ? 2 : 1),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(t.$3, size: 14, color: active ? t.$4 : AppColors.textMuted),
                  const SizedBox(width: 6),
                  Text(t.$2, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: active ? t.$4 : AppColors.textMuted)),
                ]),
              ),
            );
          }).toList()),
          const SizedBox(height: 20),
          Row(children: [
            Expanded(child: OutlinedButton(onPressed: _reset, child: const Text('← Scan Again'))),
            const SizedBox(width: 10),
            Expanded(child: AppButton(label: 'Record', loading: _loading, onPressed: _record, icon: Icons.check_rounded, iconAtEnd: true)),
          ]),
        ] else ...[
          const SizedBox(height: 20),
          OutlinedButton(onPressed: _reset, child: const Text('← Try Again')),
        ],
      ]),
    );
  }

  Widget _row(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(width: 72, child: Text(label, style: const TextStyle(fontSize: 12, color: AppColors.textMuted))),
      const Text(': ', style: TextStyle(color: AppColors.textMuted)),
      Expanded(child: Text(value, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.textPrimary))),
    ]),
  );
}
