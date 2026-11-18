import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api.dart';
import '../core/auth_state.dart';
import '../core/helpers.dart';
import '../core/theme.dart';
import '../widgets/common.dart';

/// Emergency alert list shared by the warden and security consoles.
class AlertsView extends StatelessWidget {
  final bool security;
  const AlertsView({super.key, required this.security});

  Future<void> _act(BuildContext context, Map<String, dynamic> e, String status,
      Future<void> Function() reload) async {
    final api = context.read<AuthState>().api;
    try {
      if (security) {
        await api.post('/api/watchman/emergency/${e['id']}/status', {'status': status});
      } else {
        await api.post('/api/emergency/${e['id']}/resolve');
      }
      await reload();
    } on ApiException catch (err) {
      if (context.mounted) toast(context, err.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final api = context.read<AuthState>().api;
    return Loader<List<Map<String, dynamic>>>(
      load: () async {
        final d = await api.get(security ? '/api/watchman/emergencies' : '/api/emergencies');
        return (d['emergencies'] as List).map((e) => Map<String, dynamic>.from(e)).toList();
      },
      builder: (context, items, reload) {
        return ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            if (items.isEmpty)
              const EmptyState('No emergency alerts.', icon: Icons.shield_outlined),
            for (final e in items)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Expanded(
                            child: Text('${e['name']}',
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15))),
                        StatusChip('${e['status']}'),
                      ]),
                      const SizedBox(height: 2),
                      Text('Room ${e['room']} · ${e['branch']} · ${fmtDateTime(e['created_at'])}',
                          style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
                      const SizedBox(height: 10),
                      Text('${e['message']}'),
                      const SizedBox(height: 12),
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        _small(Icons.call_outlined, 'Call',
                            () => openExternal('tel:${e['contact']}')),
                        if (e['latitude'] != null && e['longitude'] != null)
                          _small(Icons.place_outlined, 'Location', () => openExternal(
                              'https://www.google.com/maps?q=${e['latitude']},${e['longitude']}')),
                        if (security && e['status'] == 'NEW')
                          _small(Icons.local_police_outlined, 'Dispatch patrol',
                              () => _act(context, e, 'PATROL DISPATCHED', reload)),
                        if (e['status'] != 'RESOLVED')
                          _small(Icons.check_circle_outline, 'Resolve',
                              () => _act(context, e, 'RESOLVED', reload),
                              primary: true),
                      ]),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _small(IconData icon, String label, VoidCallback onTap, {bool primary = false}) {
    return SizedBox(
      height: 36,
      child: OutlinedButton.icon(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 36),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          foregroundColor: primary ? AppColors.success : AppColors.text,
          side: BorderSide(color: primary ? AppColors.success : const Color(0xFFCBD5E1)),
        ),
        icon: Icon(icon, size: 17),
        label: Text(label, style: const TextStyle(fontSize: 13)),
      ),
    );
  }
}
