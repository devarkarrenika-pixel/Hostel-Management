import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../services/auth_service.dart';
import '../../theme/app_theme.dart';
import '../../theme/constants.dart';

class WardenStudentsScreen extends StatefulWidget {
  const WardenStudentsScreen({super.key});
  @override State<WardenStudentsScreen> createState() => _WardenStudentsScreenState();
}

class _WardenStudentsScreenState extends State<WardenStudentsScreen> {
  List _all = [], _filtered = [];
  final _search = TextEditingController();
  bool _loading = true;

  @override void initState() { super.initState(); _load(); _search.addListener(_filter); }
  @override void dispose() { _search.dispose(); super.dispose(); }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final d = await context.read<AuthService>().get('/api/warden/students');
      if (mounted) setState(() { _all = _filtered = (d['students'] as List?) ?? []; _loading = false; });
    } catch(_) { if(mounted) setState(()=>_loading=false); }
  }

  void _filter() {
    final q = _search.text.toLowerCase();
    setState(() => _filtered = q.isEmpty ? _all : _all.where((s) => '${s["name"]} ${s["student_id"]} ${s["room"]} ${s["branch"]}'.toLowerCase().contains(q)).toList());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: Text('Students (${_filtered.length})'),
        backgroundColor: AppColors.surface,
        bottom: PreferredSize(preferredSize: const Size.fromHeight(60), child: Column(children: [
          const Divider(height: 1, color: AppColors.surfaceBorder),
          Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 8), child: TextField(
            controller: _search,
            decoration: InputDecoration(
              hintText: 'Search by name, ID, room, branch…',
              prefixIcon: const Icon(Icons.search_rounded, size: 20),
              suffixIcon: _search.text.isNotEmpty ? IconButton(icon: const Icon(Icons.clear, size: 18), onPressed: () { _search.clear(); _filter(); }) : null,
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            ),
          )),
        ])),
        actions: [IconButton(icon: const Icon(Icons.refresh_rounded), onPressed: _load)],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _loading
          ? const Center(child: CircularProgressIndicator())
          : _filtered.isEmpty
            ? const Center(child: Text('No students found', style: TextStyle(color: AppColors.textMuted)))
            : ListView.separated(
                padding: const EdgeInsets.all(14),
                itemCount: _filtered.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (_, i) => _StudentTile(student: _filtered[i]),
              ),
      ),
    );
  }
}

class _StudentTile extends StatelessWidget {
  const _StudentTile({required this.student});
  final Map student;

  @override
  Widget build(BuildContext context) {
    final s = student;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.surfaceBorder)),
      child: Row(children: [
        Container(
          width: 50, height: 58,
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: AppColors.primaryBorder)),
          child: ClipRRect(borderRadius: BorderRadius.circular(9), child: Container(color: AppColors.primaryLight, child: const Icon(Icons.person, color: AppColors.primary, size: 26))),
        ),
        const SizedBox(width: 14),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(s['name'] ?? '', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
          const SizedBox(height: 2),
          Text(s['student_id'] ?? '', style: const TextStyle(fontSize: 12, color: AppColors.textMuted, fontFamily: 'monospace')),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 4, children: [
            _chip('Rm ${s["room"] ?? "—"}'),
            if ((s['block'] as String? ?? '').isNotEmpty) _chip('Blk ${s["block"]}'),
            if ((s['floor'] as String? ?? '').isNotEmpty) _chip(s['floor']),
            _chip(s['branch'] ?? '', primary: true),
          ]),
        ])),
        const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
      ]),
    );
  }

  Widget _chip(String label, {bool primary = false}) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: primary ? AppColors.primaryLight : AppColors.bg,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: primary ? AppColors.primaryBorder : AppColors.surfaceBorder),
    ),
    child: Text(label, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: primary ? AppColors.primary : AppColors.textSecondary)),
  );
}
