import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/api.dart';
import '../../core/auth_state.dart';
import '../../core/helpers.dart';
import '../../core/theme.dart';
import '../../models.dart';
import '../../widgets/common.dart';
import 'new_gatepass_screen.dart';
import 'student_store.dart';

class StudentShell extends StatefulWidget {
  const StudentShell({super.key});

  @override
  State<StudentShell> createState() => _StudentShellState();
}

class _StudentShellState extends State<StudentShell> {
  late final StudentStore _store;
  int _index = 0;
  static const _titles = ['Home', 'My gatepasses', 'Gate check', 'Profile'];

  @override
  void initState() {
    super.initState();
    _store = StudentStore(context.read<AuthState>().api)..refresh();
  }

  @override
  void dispose() {
    _store.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider.value(
      value: _store,
      child: Scaffold(
        appBar: AppBar(title: Text(_titles[_index])),
        body: IndexedStack(index: _index, children: [
          _HomeTab(onGo: (i) => setState(() => _index = i)),
          const _PassesTab(),
          const _GateTab(),
          const _ProfileTab(),
        ]),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: (i) => setState(() => _index = i),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
            NavigationDestination(icon: Icon(Icons.description_outlined), selectedIcon: Icon(Icons.description), label: 'Passes'),
            NavigationDestination(icon: Icon(Icons.door_front_door_outlined), selectedIcon: Icon(Icons.door_front_door), label: 'Gate'),
            NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Profile'),
          ],
        ),
      ),
    );
  }
}

Future<void> _newRequest(BuildContext context) async {
  final store = context.read<StudentStore>();
  final created = await Navigator.push<bool>(
      context, MaterialPageRoute(builder: (_) => const NewGatepassScreen()));
  if (created == true) store.refresh();
}

// ---------------------------------------------------------------- Home
class _HomeTab extends StatelessWidget {
  final void Function(int) onGo;
  const _HomeTab({required this.onGo});

  Future<void> _sos(BuildContext context) async {
    final msg = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Send emergency alert'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
                'Your details and current location will be sent to the warden and security desk immediately. Use this only in a real emergency.',
                style: TextStyle(color: AppColors.muted, fontSize: 13.5, height: 1.4)),
            const SizedBox(height: 12),
            TextField(
              controller: msg,
              maxLines: 2,
              decoration: const InputDecoration(
                  hintText: 'What is happening? (optional)',
                  border: OutlineInputBorder()),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            child: const Text('Send alert'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final api = context.read<AuthState>().api;
    final pos = await tryLocation();
    try {
      final res = await api.post('/api/emergency', {
        'message': msg.text.trim().isEmpty ? 'Student triggered an emergency alert.' : msg.text.trim(),
        'latitude': pos?.latitude,
        'longitude': pos?.longitude,
      });
      if (context.mounted) toast(context, res['message'] ?? 'Alert sent.');
    } on ApiException catch (e) {
      if (context.mounted) toast(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<StudentStore>();
    final user = context.watch<AuthState>().student ?? {};
    final active = store.approved.isEmpty ? null : store.approved.first;
    final recent = store.passes.take(3).toList();

    return RefreshIndicator(
      onRefresh: store.refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          Text('Hello, ${('${user['name'] ?? ''}').split(' ').first}',
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
          const SizedBox(height: 2),
          Text(
              'Block ${user['block'] ?? '-'} · Room ${user['room'] ?? '-'} · ${user['branch'] ?? ''}',
              style: const TextStyle(color: AppColors.muted)),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: () => _newRequest(context),
                icon: const Icon(Icons.add, size: 20),
                label: const Text('New request'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _sos(context),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.danger,
                  side: const BorderSide(color: AppColors.danger),
                ),
                icon: const Icon(Icons.warning_amber_rounded, size: 20),
                label: const Text('Emergency'),
              ),
            ),
          ]),
          const SectionLabel('Current approved pass'),
          if (store.loading && store.passes.isEmpty)
            const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator(strokeWidth: 2.5)))
          else if (active == null)
            const Panel(child: EmptyState('No approved gatepass right now.', icon: Icons.verified_outlined))
          else
            _PassCard(active, showQr: true),
          SectionLabel('Recent requests',
              trailing: TextButton(onPressed: () => onGo(1), child: const Text('View all'))),
          if (recent.isEmpty)
            const Panel(child: EmptyState('You have not submitted any requests.'))
          else
            ...recent.map((p) => Padding(
                padding: const EdgeInsets.only(bottom: 10), child: _PassCard(p))),
        ],
      ),
    );
  }
}

// -------------------------------------------------------------- Passes
class _PassCard extends StatelessWidget {
  final Gatepass pass;
  final bool showQr;
  const _PassCard(this.pass, {this.showQr = false});

  @override
  Widget build(BuildContext context) {
    return Panel(
      onTap: pass.approved ? () => showPassQr(context, pass) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(
                child: Text(pass.id,
                    style: const TextStyle(fontWeight: FontWeight.w700, letterSpacing: 0.3))),
            StatusChip(pass.status),
          ]),
          const SizedBox(height: 8),
          Text(pass.purpose, maxLines: 2, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 8),
          Text(
              '${fmtDate(pass.leaveDate)} · ${fmtTime(pass.leaveTime)} · ${pass.days} day${pass.days == 1 ? '' : 's'}\nReturn by ${fmtDate(pass.returnDate)}',
              style: const TextStyle(color: AppColors.muted, fontSize: 13, height: 1.45)),
          if (pass.status == 'Rejected' && (pass.denialReason ?? '').isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('Reason: ${pass.denialReason}',
                style: const TextStyle(color: AppColors.danger, fontSize: 13)),
          ],
          if (pass.approved) ...[
            const SizedBox(height: 10),
            Row(children: const [
              Icon(Icons.qr_code_2, size: 18, color: AppColors.navy),
              SizedBox(width: 6),
              Text('Tap to show QR code',
                  style: TextStyle(color: AppColors.navy, fontWeight: FontWeight.w600, fontSize: 13)),
            ]),
          ],
        ],
      ),
    );
  }
}

void showPassQr(BuildContext context, Gatepass g) {
  final user = context.read<AuthState>().student ?? {};
  final payload = jsonEncode({
    'gatepass_id': g.id,
    'student_id': g.studentId,
    'name': g.name.isEmpty ? user['name'] : g.name,
    'room': g.room.isEmpty ? user['room'] : g.room,
    'leave_date': g.leaveDate,
    'days': g.days,
    'status': g.status,
  });
  showModalBottomSheet(
    context: context,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(12))),
    builder: (_) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Gatepass QR code',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            const Text('Show this to security at the main gate.',
                style: TextStyle(color: AppColors.muted, fontSize: 13)),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                  border: Border.all(color: AppColors.border),
                  borderRadius: BorderRadius.circular(8)),
              child: QrImageView(data: payload, size: 220, backgroundColor: Colors.white),
            ),
            const SizedBox(height: 14),
            Text(g.id,
                style: const TextStyle(fontWeight: FontWeight.w700, letterSpacing: 0.5)),
            const SizedBox(height: 2),
            Text('Leave ${fmtDate(g.leaveDate)} · ${g.days} day(s)',
                style: const TextStyle(color: AppColors.muted, fontSize: 13)),
          ],
        ),
      ),
    ),
  );
}

class _PassesTab extends StatelessWidget {
  const _PassesTab();

  @override
  Widget build(BuildContext context) {
    final store = context.watch<StudentStore>();
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _newRequest(context),
        backgroundColor: AppColors.navy,
        foregroundColor: Colors.white,
        elevation: 1,
        icon: const Icon(Icons.add),
        label: const Text('New request'),
      ),
      body: RefreshIndicator(
        onRefresh: store.refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
          children: [
            if (store.passes.isEmpty)
              const EmptyState('No gatepass requests yet.')
            else
              ...store.passes.map((p) =>
                  Padding(padding: const EdgeInsets.only(bottom: 10), child: _PassCard(p))),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- Gate
class _GateTab extends StatefulWidget {
  const _GateTab();

  @override
  State<_GateTab> createState() => _GateTabState();
}

class _GateTabState extends State<_GateTab> {
  String? _passId;
  String _event = 'EXIT';
  bool _busy = false;

  Future<void> _verify() async {
    final store = context.read<StudentStore>();
    final api = context.read<AuthState>().api;
    final id = _passId ?? (store.approved.isNotEmpty ? store.approved.first.id : null);
    if (id == null) return;
    final photo = await captureSelfie();
    if (photo == null || !mounted) return;
    setState(() => _busy = true);
    final pos = await tryLocation();
    try {
      final res = await api.post('/api/movement', {
        'event_type': _event,
        'gatepass_id': id,
        'photo': photo,
        'latitude': pos?.latitude,
        'longitude': pos?.longitude,
      });
      if (mounted) {
        toast(context, '${res['message']}${res['photo_verified'] == true ? ' Face verified.' : ''}');
      }
      store.refresh();
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<StudentStore>();
    final approved = store.approved;
    final selected = approved.any((p) => p.id == _passId)
        ? _passId
        : (approved.isEmpty ? null : approved.first.id);

    return RefreshIndicator(
      onRefresh: store.refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          Panel(
            child: approved.isEmpty
                ? const EmptyState('You need an approved gatepass to record gate movement.',
                    icon: Icons.lock_outline)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Gatepass',
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155))),
                      const SizedBox(height: 6),
                      DropdownButtonFormField<String>(
                        value: selected,
                        isExpanded: true,
                        decoration: InputDecoration(
                          isDense: true,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        items: approved
                            .map((p) => DropdownMenuItem(
                                value: p.id,
                                child: Text('${p.id} · ${fmtDate(p.leaveDate)}',
                                    overflow: TextOverflow.ellipsis)))
                            .toList(),
                        onChanged: (v) => setState(() => _passId = v),
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: SegmentedButton<String>(
                          showSelectedIcon: false,
                          segments: const [
                            ButtonSegment(value: 'EXIT', label: Text('Leaving')),
                            ButtonSegment(value: 'ENTRY', label: Text('Returning')),
                          ],
                          selected: {_event},
                          onSelectionChanged: (s) => setState(() => _event = s.first),
                        ),
                      ),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: _busy ? null : _verify,
                        icon: _busy
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : const Icon(Icons.face_retouching_natural, size: 20),
                        label: const Text('Verify face and record'),
                      ),
                      const SizedBox(height: 10),
                      const Text(
                          'A front-camera photo and your location are sent to confirm you are at the gate.',
                          style: TextStyle(color: AppColors.muted, fontSize: 12.5)),
                    ],
                  ),
          ),
          const SectionLabel('Movement history'),
          if (store.movements.isEmpty)
            const EmptyState('No movements recorded yet.')
          else
            Panel(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (var i = 0; i < store.movements.length; i++) ...[
                    if (i > 0) const Divider(),
                    MovementTile(store.movements[i], showName: false),
                  ]
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class MovementTile extends StatelessWidget {
  final Map<String, dynamic> m;
  final bool showName;
  const MovementTile(this.m, {super.key, this.showName = true});

  @override
  Widget build(BuildContext context) {
    final remark = '${m['remark'] ?? ''}';
    return ListTile(
      dense: true,
      title: Row(children: [
        StatusChip('${m['event_type']}'),
        const SizedBox(width: 8),
        Expanded(
            child: Text(showName ? '${m['name'] ?? ''}' : '${m['gatepass_id']}',
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14))),
      ]),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(
            [
              fmtDateTime(m['event_time']),
              if (showName && '${m['room'] ?? ''}'.isNotEmpty) 'Room ${m['room']}',
              if (remark.isNotEmpty) remark,
            ].join(' · '),
            style: const TextStyle(fontSize: 12.5)),
      ),
      trailing: m['photo_verified'] == 1
          ? const Tooltip(
              message: 'Verified',
              child: Icon(Icons.verified, size: 18, color: AppColors.success))
          : null,
    );
  }
}

// ------------------------------------------------------------- Profile
class _ProfileTab extends StatelessWidget {
  const _ProfileTab();

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthState>();
    final u = auth.student ?? {};
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Panel(
          child: Column(
            children: [
              Row(children: [
                Avatar(
                    name: '${u['name'] ?? ''}',
                    url: auth.api.assetUrl(u['photo_path'] as String?),
                    size: 60),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${u['name'] ?? ''}',
                          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                      Text('${u['student_id'] ?? ''}',
                          style: const TextStyle(color: AppColors.muted)),
                    ],
                  ),
                ),
              ]),
              const Divider(height: 28),
              KeyValue('Branch', '${u['branch'] ?? ''}'),
              KeyValue('Block / Floor', '${u['block'] ?? ''} / ${u['floor'] ?? ''}'),
              KeyValue('Room', '${u['room'] ?? ''}'),
              KeyValue('Mobile', '${u['contact'] ?? ''}'),
              KeyValue('Email', '${u['email'] ?? ''}'),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Panel(
          padding: EdgeInsets.zero,
          child: Column(children: [
            ListTile(
              title: const Text('Privacy policy'),
              trailing: const Icon(Icons.open_in_new, size: 18),
              onTap: () => openExternal('${auth.api.baseUrl}/privacy'),
            ),
            const Divider(),
            ListTile(
              title: const Text('Terms and conditions'),
              trailing: const Icon(Icons.open_in_new, size: 18),
              onTap: () => openExternal('${auth.api.baseUrl}/terms'),
            ),
          ]),
        ),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: auth.logout,
          icon: const Icon(Icons.logout, size: 20),
          label: const Text('Sign out'),
        ),
      ],
    );
  }
}
