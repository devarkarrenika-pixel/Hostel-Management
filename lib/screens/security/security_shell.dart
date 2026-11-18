import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:provider/provider.dart';

import '../../core/api.dart';
import '../../core/auth_state.dart';
import '../../core/helpers.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../alerts_view.dart';
import '../student/student_shell.dart' show MovementTile;

class SecurityShell extends StatefulWidget {
  const SecurityShell({super.key});

  @override
  State<SecurityShell> createState() => _SecurityShellState();
}

class _SecurityShellState extends State<SecurityShell> {
  int _index = 0;
  static const _titles = ['Gate scanner', 'Movement log', 'Emergency alerts'];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_titles[_index]),
        actions: [
          IconButton(
              tooltip: 'Sign out',
              onPressed: context.read<AuthState>().logout,
              icon: const Icon(Icons.logout)),
        ],
      ),
      // The scanner is only mounted while its tab is visible so the camera is released.
      body: IndexedStack(index: _index, children: [
        _index == 0 ? const _ScannerTab() : const SizedBox.shrink(),
        const _LogsTab(),
        const AlertsView(security: true),
      ]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.qr_code_scanner), label: 'Scan'),
          NavigationDestination(icon: Icon(Icons.list_alt_outlined), selectedIcon: Icon(Icons.list_alt), label: 'Log'),
          NavigationDestination(icon: Icon(Icons.warning_amber_outlined), selectedIcon: Icon(Icons.warning_amber), label: 'Alerts'),
        ],
      ),
    );
  }
}

class _ScannerTab extends StatefulWidget {
  const _ScannerTab();

  @override
  State<_ScannerTab> createState() => _ScannerTabState();
}

class _ScannerTabState extends State<_ScannerTab> {
  MobileScannerController _ctl = _newController();
  final _manual = TextEditingController();
  Map<String, dynamic>? _result;
  bool _busy = false;

  static MobileScannerController _newController() => MobileScannerController(
        detectionSpeed: DetectionSpeed.noDuplicates,
        formats: const [BarcodeFormat.qrCode],
      );

  @override
  void dispose() {
    _ctl.dispose();
    _manual.dispose();
    super.dispose();
  }

  Future<void> _verify(String raw) async {
    if (_busy || raw.trim().isEmpty) return;
    setState(() => _busy = true);
    try {
      final res = await context
          .read<AuthState>()
          .api
          .post('/api/watchman/verify-pass', {'pass_data': raw.trim()});
      if (!mounted) return;
      _ctl.stop();
      setState(() => _result = res);
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _reset() {
    _ctl.dispose();
    _ctl = _newController();
    _manual.clear();
    setState(() => _result = null);
  }

  Future<void> _record(String gatepassId, String type) async {
    setState(() => _busy = true);
    final pos = await tryLocation();
    try {
      final res = await context.read<AuthState>().api.post('/api/watchman/record-movement', {
        'gatepass_id': gatepassId,
        'event_type': type,
        'latitude': pos?.latitude,
        'longitude': pos?.longitude,
      });
      if (!mounted) return;
      toast(context, res['message'] ?? 'Movement recorded.');
      final again = await context
          .read<AuthState>()
          .api
          .post('/api/watchman/verify-pass', {'pass_data': gatepassId});
      if (mounted) setState(() => _result = again);
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (_result == null) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              height: 280,
              child: MobileScanner(
                controller: _ctl,
                onDetect: (capture) {
                  final v = capture.barcodes.isEmpty ? null : capture.barcodes.first.rawValue;
                  if (v != null) _verify(v);
                },
              ),
            ),
          ),
          const SizedBox(height: 8),
          const Text('Point the camera at the student\'s gatepass QR code.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.muted, fontSize: 13)),
          const SectionLabel('Or enter manually'),
          AppField(label: 'Gatepass ID or Student ID', controller: _manual,
              capitalization: TextCapitalization.characters),
          FilledButton(
              onPressed: _busy ? null : () => _verify(_manual.text),
              child: const Text('Verify')),
        ] else
          _ResultView(
            result: _result!,
            busy: _busy,
            onRecord: _record,
            onReset: _reset,
          ),
      ],
    );
  }
}

class _ResultView extends StatelessWidget {
  final Map<String, dynamic> result;
  final bool busy;
  final Future<void> Function(String, String) onRecord;
  final VoidCallback onReset;
  const _ResultView(
      {required this.result, required this.busy, required this.onRecord, required this.onReset});

  @override
  Widget build(BuildContext context) {
    final api = context.read<AuthState>().api;
    final g = Map<String, dynamic>.from(result['gatepass']);
    final approved = g['status'] == 'Approved';
    final state = '${result['current_state']}';
    final history = (result['history'] as List).take(5).toList();
    final gid = '${g['gatepass_id']}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Avatar(name: '${g['name']}', url: api.assetUrl(g['photo_path'] as String?), size: 72),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${g['name']}',
                          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                      Text('${g['student_id']} · Room ${g['room']}',
                          style: const TextStyle(color: AppColors.muted)),
                      const SizedBox(height: 6),
                      StatusChip('${g['status']}'),
                    ],
                  ),
                ),
              ]),
              const Divider(height: 28),
              KeyValue('Gatepass', gid),
              KeyValue('Purpose', '${g['purpose']}'),
              KeyValue('Leave', '${fmtDate(g['leave_date'])}, ${fmtTime('${g['leave_time']}')}'),
              KeyValue('Return by', fmtDate(g['return_date'])),
              KeyValue('Branch', '${g['branch']}'),
              KeyValue('Contact', '${g['contact']}'),
              const Divider(height: 24),
              Row(children: [
                const Text('Current status  ', style: TextStyle(color: AppColors.muted, fontSize: 13)),
                Expanded(
                    child: Text('${result['state_label']}',
                        style: const TextStyle(fontWeight: FontWeight.w600))),
              ]),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (!approved)
          Panel(
            color: const Color(0xFFFEF2F2),
            child: Text(
                'This gatepass is ${'${g['status']}'.toLowerCase()}. Do not allow the student to pass.',
                style: const TextStyle(color: AppColors.danger, fontWeight: FontWeight.w600)),
          )
        else
          Row(children: [
            Expanded(
              child: OutlinedButton(
                onPressed: busy || state == 'LEFT_HOSTEL' ? null : () => onRecord(gid, 'LEFT_HOSTEL'),
                child: const Text('Mark left hostel'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(
                onPressed: busy || state != 'LEFT_HOSTEL' ? null : () => onRecord(gid, 'REACHED_HOSTEL'),
                child: const Text('Mark reached'),
              ),
            ),
          ]),
        if (history.isNotEmpty) ...[
          const SectionLabel('Recent activity'),
          Panel(
            padding: EdgeInsets.zero,
            child: Column(children: [
              for (var i = 0; i < history.length; i++) ...[
                if (i > 0) const Divider(),
                MovementTile({
                  ...Map<String, dynamic>.from(history[i]),
                  'gatepass_id': gid,
                }, showName: false),
              ]
            ]),
          ),
        ],
        const SizedBox(height: 16),
        OutlinedButton.icon(
            onPressed: onReset,
            icon: const Icon(Icons.qr_code_scanner, size: 20),
            label: const Text('Scan next pass')),
      ],
    );
  }
}

class _LogsTab extends StatelessWidget {
  const _LogsTab();

  @override
  Widget build(BuildContext context) {
    final api = context.read<AuthState>().api;
    return Loader<Map<String, dynamic>>(
      load: () async => {
        'stats': await api.get('/api/watchman/stats'),
        'logs': (await api.get('/api/watchman/logs'))['movements'],
      },
      builder: (context, d, reload) {
        final s = d['stats'] as Map<String, dynamic>;
        final logs = (d['logs'] as List).map((e) => Map<String, dynamic>.from(e)).toList();
        Widget stat(String label, Object? v) => Expanded(
              child: Panel(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${v ?? 0}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                  Text(label, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                ]),
              ),
            );
        return ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            Row(children: [
              stat('Today', s['today_movements']),
              const SizedBox(width: 8),
              stat('Left', s['left_today']),
              const SizedBox(width: 8),
              stat('Returned', s['reached_today']),
            ]),
            const SectionLabel('Latest 100 movements'),
            if (logs.isEmpty)
              const EmptyState('No movements recorded yet.')
            else
              Panel(
                padding: EdgeInsets.zero,
                child: Column(children: [
                  for (var i = 0; i < logs.length; i++) ...[
                    if (i > 0) const Divider(),
                    MovementTile(logs[i]),
                  ]
                ]),
              ),
          ],
        );
      },
    );
  }
}
