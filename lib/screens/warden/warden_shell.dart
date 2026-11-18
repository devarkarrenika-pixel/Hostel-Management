import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api.dart';
import '../../core/auth_state.dart';
import '../../core/helpers.dart';
import '../../core/theme.dart';
import '../../models.dart';
import '../../widgets/common.dart';
import '../alerts_view.dart';
import '../student/student_shell.dart' show MovementTile;

class WardenShell extends StatefulWidget {
  const WardenShell({super.key});

  @override
  State<WardenShell> createState() => _WardenShellState();
}

class _WardenShellState extends State<WardenShell> {
  int _index = 0;
  static const _titles = ['Overview', 'Gatepass requests', 'Residents', 'Emergency alerts'];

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
      body: IndexedStack(index: _index, children: const [
        _Overview(),
        _Requests(),
        _Residents(),
        AlertsView(security: false),
      ]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.dashboard_outlined), selectedIcon: Icon(Icons.dashboard), label: 'Overview'),
          NavigationDestination(icon: Icon(Icons.fact_check_outlined), selectedIcon: Icon(Icons.fact_check), label: 'Requests'),
          NavigationDestination(icon: Icon(Icons.groups_outlined), selectedIcon: Icon(Icons.groups), label: 'Residents'),
          NavigationDestination(icon: Icon(Icons.warning_amber_outlined), selectedIcon: Icon(Icons.warning_amber), label: 'Alerts'),
        ],
      ),
    );
  }
}

class _Overview extends StatelessWidget {
  const _Overview();

  @override
  Widget build(BuildContext context) {
    final api = context.read<AuthState>().api;
    return Loader<Map<String, dynamic>>(
      load: () async {
        final s = await api.get('/api/stats');
        final m = await api.get('/api/movements');
        return {'stats': s, 'movements': m['movements']};
      },
      builder: (context, d, reload) {
        final s = d['stats'] as Map<String, dynamic>;
        final moves = (d['movements'] as List).take(8).toList();
        Widget stat(String label, Object? v, {Color? color}) => Panel(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${v ?? 0}',
                      style: TextStyle(
                          fontSize: 26, fontWeight: FontWeight.w700, color: color ?? AppColors.text)),
                  const SizedBox(height: 2),
                  Text(label, style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                ],
              ),
            );
        return ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 1.9,
              children: [
                stat('Residents', s['students']),
                stat('Total requests', s['total']),
                stat('Awaiting approval', s['pending'], color: AppColors.warning),
                stat('Approved', s['approved'], color: AppColors.success),
                stat('Rejected', s['rejected']),
                stat('Open alerts', s['emergencies'],
                    color: (s['emergencies'] ?? 0) > 0 ? AppColors.danger : null),
              ],
            ),
            const SectionLabel('Latest gate movements'),
            if (moves.isEmpty)
              const EmptyState('No movements recorded yet.')
            else
              Panel(
                padding: EdgeInsets.zero,
                child: Column(children: [
                  for (var i = 0; i < moves.length; i++) ...[
                    if (i > 0) const Divider(),
                    MovementTile(Map<String, dynamic>.from(moves[i])),
                  ]
                ]),
              ),
          ],
        );
      },
    );
  }
}

class _Requests extends StatefulWidget {
  const _Requests();

  @override
  State<_Requests> createState() => _RequestsState();
}

class _RequestsState extends State<_Requests> {
  String _filter = 'Pending';
  static const _filters = ['Pending', 'Approved', 'Rejected', 'All'];

  Future<void> _decide(Gatepass g, String status, Future<void> Function() reload) async {
    String? reason;
    if (status == 'Rejected') {
      final c = TextEditingController();
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Reject request'),
          content: TextField(
            controller: c,
            maxLines: 2,
            decoration: const InputDecoration(
                hintText: 'Reason shown to the student', border: OutlineInputBorder()),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                style: TextButton.styleFrom(foregroundColor: AppColors.danger),
                child: const Text('Reject')),
          ],
        ),
      );
      if (ok != true) return;
      reason = c.text.trim().isEmpty ? 'Not specified' : c.text.trim();
    }
    try {
      await context
          .read<AuthState>()
          .api
          .post('/api/warden/gatepass/${g.id}', {'status': status, 'reason': reason});
      await reload();
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final api = context.read<AuthState>().api;
    return Loader<List<Gatepass>>(
      load: () async {
        final d = await api.get('/api/warden/gatepasses');
        return (d['gatepasses'] as List).map((e) => Gatepass(Map<String, dynamic>.from(e))).toList();
      },
      builder: (context, all, reload) {
        final list = _filter == 'All' ? all : all.where((g) => g.status == _filter).toList();
        return ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (final f in _filters)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(f == 'All' ? 'All (${all.length})' : '$f (${all.where((g) => g.status == f).length})'),
                      selected: _filter == f,
                      onSelected: (_) => setState(() => _filter = f),
                      showCheckmark: false,
                      selectedColor: const Color(0xFFEFF6FF),
                      side: BorderSide(color: _filter == f ? AppColors.navy : AppColors.border),
                    ),
                  ),
              ]),
            ),
            const SizedBox(height: 12),
            if (list.isEmpty) const EmptyState('Nothing to show here.'),
            for (final g in list)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Avatar(name: g.name, url: api.assetUrl(g.photo), size: 44),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(g.name,
                                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                              Text('${g.studentId} · Room ${g.room} · ${g.branch}',
                                  style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
                            ],
                          ),
                        ),
                        StatusChip(g.status),
                      ]),
                      const Divider(height: 24),
                      Text(g.purpose),
                      const SizedBox(height: 8),
                      Text(
                          '${fmtDate(g.leaveDate)} · ${fmtTime(g.leaveTime)} · ${g.days} day(s)\nReturn by ${fmtDate(g.returnDate)}',
                          style: const TextStyle(color: AppColors.muted, fontSize: 13, height: 1.45)),
                      if (g.pending) ...[
                        const SizedBox(height: 14),
                        Row(children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => _decide(g, 'Rejected', reload),
                              style: OutlinedButton.styleFrom(
                                  foregroundColor: AppColors.danger,
                                  side: const BorderSide(color: AppColors.danger)),
                              child: const Text('Reject'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                              child: FilledButton(
                                  onPressed: () => _decide(g, 'Approved', reload),
                                  child: const Text('Approve'))),
                        ]),
                      ],
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _Residents extends StatefulWidget {
  const _Residents();

  @override
  State<_Residents> createState() => _ResidentsState();
}

class _ResidentsState extends State<_Residents> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final api = context.read<AuthState>().api;
    return Loader<List<Map<String, dynamic>>>(
      load: () async {
        final d = await api.get('/api/warden/students');
        return (d['students'] as List).map((e) => Map<String, dynamic>.from(e)).toList();
      },
      builder: (context, all, reload) {
        final q = _q.toLowerCase();
        final list = all
            .where((s) =>
                q.isEmpty ||
                '${s['name']} ${s['student_id']} ${s['room']}'.toLowerCase().contains(q))
            .toList();
        return ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            TextField(
              onChanged: (v) => setState(() => _q = v),
              decoration: InputDecoration(
                hintText: 'Search by name, ID or room',
                prefixIcon: const Icon(Icons.search, size: 20),
                isDense: true,
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: const BorderSide(color: AppColors.border)),
              ),
            ),
            const SizedBox(height: 12),
            if (list.isEmpty) const EmptyState('No residents found.'),
            if (list.isNotEmpty)
              Panel(
                padding: EdgeInsets.zero,
                child: Column(children: [
                  for (var i = 0; i < list.length; i++) ...[
                    if (i > 0) const Divider(),
                    ListTile(
                      leading: Avatar(name: '${list[i]['name']}', size: 40),
                      title: Text('${list[i]['name']}',
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text(
                          '${list[i]['student_id']} · Block ${list[i]['block']} · Room ${list[i]['room']}\n${list[i]['branch']}',
                          style: const TextStyle(fontSize: 12.5)),
                      isThreeLine: true,
                      trailing: IconButton(
                        icon: const Icon(Icons.call_outlined, size: 20),
                        onPressed: () => openExternal('tel:${list[i]['contact']}'),
                      ),
                    ),
                  ]
                ]),
              ),
          ],
        );
      },
    );
  }
}
