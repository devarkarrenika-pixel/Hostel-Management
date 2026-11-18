import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../services/auth_service.dart';
import '../../theme/app_theme.dart';
import '../../theme/constants.dart';
import '../../widgets/logo_header.dart';

class StudentDashboard extends StatefulWidget {
  const StudentDashboard({super.key});
  @override State<StudentDashboard> createState() => _StudentDashboardState();
}

class _StudentDashboardState extends State<StudentDashboard> {
  Map<String, dynamic>? _me;
  List _passes = [];
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final auth = context.read<AuthService>();
      final me = await auth.get('/api/me');
      final gp = await auth.get('/api/student/gatepasses');
      if (mounted) setState(() { _me = me['student']; _passes = (gp['gatepasses'] as List?) ?? []; _loading = false; });
    } catch (_) { if (mounted) setState(() => _loading = false); }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.read<AuthService>();
    final pending  = _passes.where((p) => p['status'] == 'Pending').length;
    final approved = _passes.where((p) => p['status'] == 'Approved').length;
    final recent   = _passes.take(3).toList();

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: RefreshIndicator(
        onRefresh: _load,
        child: CustomScrollView(
          slivers: [
            // ── Header ──────────────────────────────────────────────────────
            SliverAppBar(
              expandedHeight: 180,
              pinned: true,
              backgroundColor: AppColors.primary,
              flexibleSpace: FlexibleSpaceBar(
                background: Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Color(0xFF1E3A8A), Color(0xFF1D4ED8)],
                      begin: Alignment.topLeft, end: Alignment.bottomRight,
                    ),
                  ),
                  child: SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                      child: Row(
                        children: [
                          // Photo
                          _buildPhoto(auth),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text('Good ${_greeting()},', style: TextStyle(fontSize: 13, color: Colors.white.withOpacity(0.7))),
                                Text(_me?['name'] ?? auth.name ?? '—', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Colors.white), overflow: TextOverflow.ellipsis),
                                const SizedBox(height: 4),
                                Text('${_me?['student_id'] ?? ''} · ${_me?['branch'] ?? ''}', style: TextStyle(fontSize: 12, color: Colors.white.withOpacity(0.65))),
                                const SizedBox(height: 6),
                                Row(children: [
                                  _chip(Icons.door_front_door_outlined, 'Rm ${_me?["room"] ?? "—"}'),
                                  if (_me?['block'] != null && (_me!['block'] as String).isNotEmpty) ...[
                                    const SizedBox(width: 6),
                                    _chip(Icons.apartment_outlined, 'Blk ${_me!["block"]}'),
                                  ],
                                ]),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.logout_rounded, color: Colors.white70),
                            onPressed: () async { await auth.logout(); if(context.mounted) context.go('/login'); },
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),

            SliverPadding(
              padding: const EdgeInsets.all(20),
              sliver: SliverList(delegate: SliverChildListDelegate([
                // Stats
                Row(children: [
                  Expanded(child: _stat('Total Passes', _passes.length.toString(), Icons.confirmation_number_outlined, AppColors.primary)),
                  const SizedBox(width: 12),
                  Expanded(child: _stat('Pending', pending.toString(), Icons.pending_outlined, AppColors.warning)),
                  const SizedBox(width: 12),
                  Expanded(child: _stat('Approved', approved.toString(), Icons.check_circle_outline, AppColors.success)),
                ]),
                const SizedBox(height: 28),

                // Quick Actions
                const Text('Quick Actions', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
                const SizedBox(height: 14),
                Row(children: [
                  _quickAction(context, 'Apply Gatepass', Icons.add_circle_outline_rounded, '/student/apply', AppColors.primary),
                  const SizedBox(width: 12),
                  _quickAction(context, 'Record Movement', Icons.transfer_within_a_station, '/student/movement', AppColors.accent),
                  const SizedBox(width: 12),
                  _quickAction(context, 'Emergency SOS', Icons.sos_rounded, '/student/sos', AppColors.error),
                ]),
                const SizedBox(height: 28),

                // Recent passes
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Recent Passes', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
                    TextButton(onPressed: () => context.go('/student/passes'), child: const Text('View All')),
                  ],
                ),
                const SizedBox(height: 10),

                if (_loading)
                  ...List.generate(2, (_) => _shimmerCard())
                else if (recent.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.surfaceBorder)),
                    child: const Center(child: Text('No gatepass requests yet', style: TextStyle(color: AppColors.textMuted))),
                  )
                else
                  ...recent.map((p) => _passCard(p)),
              ])),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPhoto(AuthService auth) {
    final photoPath = _me?['photo_path'];
    final url = photoPath != null ? '${AppConstants.baseUrl}/$photoPath' : null;
    return Container(
      width: 64, height: 72,
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.white.withOpacity(0.3), width: 2)),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: url != null
          ? CachedNetworkImage(imageUrl: url, fit: BoxFit.cover, errorWidget: (_, __, ___) => const Icon(Icons.person, color: Colors.white70, size: 36))
          : const Icon(Icons.person, color: Colors.white70, size: 36),
      ),
    );
  }

  Widget _chip(IconData icon, String label) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(color: Colors.white.withOpacity(0.15), borderRadius: BorderRadius.circular(20)),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 11, color: Colors.white70),
      const SizedBox(width: 4),
      Text(label, style: const TextStyle(fontSize: 11, color: Colors.white, fontWeight: FontWeight.w600)),
    ]),
  );

  Widget _stat(String label, String value, IconData icon, Color color) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.surfaceBorder)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(icon, size: 18, color: color),
      const SizedBox(height: 8),
      Text(value, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: color)),
      Text(label, style: const TextStyle(fontSize: 11, color: AppColors.textMuted, fontWeight: FontWeight.w500)),
    ]),
  );

  Widget _quickAction(BuildContext ctx, String label, IconData icon, String path, Color color) => Expanded(
    child: GestureDetector(
      onTap: () => ctx.go(path),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
        decoration: BoxDecoration(
          color: color.withOpacity(0.08),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withOpacity(0.2)),
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 26, color: color),
          const SizedBox(height: 8),
          Text(label, textAlign: TextAlign.center, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color)),
        ]),
      ),
    ),
  );

  Widget _passCard(Map p) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.surfaceBorder)),
    child: Row(
      children: [
        Container(width: 44, height: 44, decoration: BoxDecoration(color: AppColors.primaryLight, borderRadius: BorderRadius.circular(10)), child: const Icon(Icons.confirmation_number_outlined, color: AppColors.primary)),
        const SizedBox(width: 14),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(p['gatepass_id'] ?? '', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.textPrimary, fontFamily: 'monospace')),
          const SizedBox(height: 2),
          Text(p['purpose'] ?? '', style: const TextStyle(fontSize: 12, color: AppColors.textSecondary), maxLines: 1, overflow: TextOverflow.ellipsis),
        ])),
        _statusBadge(p['status'] ?? ''),
      ],
    ),
  );

  Widget _statusBadge(String s) {
    final (bg, fg) = switch (s.toLowerCase()) {
      'approved' => (AppColors.successBg, AppColors.success),
      'rejected' => (AppColors.errorBg,   AppColors.error),
      _          => (const Color(0xFFFFFBEB), AppColors.warning),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      child: Text(s, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: fg)),
    );
  }

  Widget _shimmerCard() => Container(
    margin: const EdgeInsets.only(bottom: 10), height: 70,
    decoration: BoxDecoration(color: AppColors.surfaceBorder.withOpacity(0.4), borderRadius: BorderRadius.circular(14)),
  );

  String _greeting() { final h = DateTime.now().hour; return h < 12 ? 'Morning' : h < 17 ? 'Afternoon' : 'Evening'; }
}
