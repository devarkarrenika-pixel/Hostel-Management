import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'dart:io';
import 'dart:convert';
import '../../services/auth_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_button.dart';

class MovementScreen extends StatefulWidget {
  const MovementScreen({super.key});
  @override State<MovementScreen> createState() => _MovementScreenState();
}

class _MovementScreenState extends State<MovementScreen> {
  List _approved = [];
  String? _selectedPass;
  bool _loading = false;
  bool _loadingPasses = true;
  File? _photo;
  Position? _pos;

  @override void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() => _loadingPasses = true);
    try {
      final d = await context.read<AuthService>().get('/api/student/gatepasses');
      if (mounted) setState(() {
        _approved = ((d['gatepasses'] as List?) ?? []).where((p) => p['status'] == 'Approved').toList();
        if (_approved.isNotEmpty) _selectedPass = _approved.first['gatepass_id'];
        _loadingPasses = false;
      });
    } catch(_) { if(mounted) setState(()=>_loadingPasses=false); }
  }

  Future<void> _getLocation() async {
    try {
      bool svc = await Geolocator.isLocationServiceEnabled();
      if (!svc) return;
      LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.deniedForever) return;
      _pos = await Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.high);
    } catch(_) {}
  }

  Future<void> _pickPhoto() async {
    final p = await ImagePicker().pickImage(source: ImageSource.camera, imageQuality: 70);
    if (p != null) setState(() => _photo = File(p.path));
  }

  Future<void> _record(String type) async {
    if (_selectedPass == null) { _msg('No approved gatepass selected', error: true); return; }
    setState(() => _loading = true);
    await _getLocation();
    try {
      String? photoB64;
      if (_photo != null) photoB64 = base64Encode(await _photo!.readAsBytes());
      final res = await context.read<AuthService>().post('/api/student/movement', {
        'gatepass_id': _selectedPass,
        'event_type':  type,
        'latitude':    _pos?.latitude,
        'longitude':   _pos?.longitude,
        if (photoB64 != null) 'photo_b64': photoB64,
      });
      if (!mounted) return;
      _msg(res['message'] ?? 'Movement recorded');
      setState(() => _photo = null);
    } catch(e) { _msg('$e', error: true); } finally { if(mounted) setState(()=>_loading=false); }
  }

  void _msg(String m, {bool error = false}) => ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(m), backgroundColor: error ? AppColors.error : AppColors.success, behavior: SnackBarBehavior.floating));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: const Text('Record Movement'),
        backgroundColor: AppColors.surface,
        bottom: PreferredSize(preferredSize: const Size.fromHeight(1), child: Divider(height: 1, color: AppColors.surfaceBorder)),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // Gatepass selector
          _sectionLabel('Select Approved Gatepass'),
          const SizedBox(height: 10),
          if (_loadingPasses)
            const Center(child: CircularProgressIndicator())
          else if (_approved.isEmpty)
            _noPassCard()
          else
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(10), border: Border.all(color: AppColors.surfaceBorder)),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _selectedPass,
                  isExpanded: true,
                  onChanged: (v) => setState(() => _selectedPass = v),
                  items: _approved.map<DropdownMenuItem<String>>((p) => DropdownMenuItem(
                    value: p['gatepass_id'],
                    child: Text('${p['gatepass_id']} – ${p['purpose']}', overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13)),
                  )).toList(),
                ),
              ),
            ),

          const SizedBox(height: 24),
          _sectionLabel('Capture Photo (Optional for Verification)'),
          const SizedBox(height: 10),
          GestureDetector(
            onTap: _pickPhoto,
            child: Container(
              height: 120,
              decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: _photo != null ? AppColors.primary : AppColors.surfaceBorder, width: 1.5), dashed: false),
              child: _photo != null
                ? ClipRRect(borderRadius: BorderRadius.circular(13), child: Image.file(_photo!, fit: BoxFit.cover, width: double.infinity))
                : const Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(Icons.camera_alt_outlined, size: 32, color: AppColors.textMuted),
                    SizedBox(height: 8),
                    Text('Tap to capture selfie', style: TextStyle(fontSize: 13, color: AppColors.textMuted)),
                  ]),
            ),
          ),

          const SizedBox(height: 28),
          _sectionLabel('Record Movement Event'),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: _movementBtn('LEFT_HOSTEL', 'Left Hostel', Icons.logout_rounded, AppColors.warning, loading: _loading)),
            const SizedBox(width: 12),
            Expanded(child: _movementBtn('REACHED_DESTINATION', 'Reached Dest.', Icons.location_on_rounded, AppColors.success, loading: _loading)),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: _movementBtn('LEFT_DESTINATION', 'Left Dest.', Icons.directions_walk_rounded, AppColors.accent, loading: _loading)),
            const SizedBox(width: 12),
            Expanded(child: _movementBtn('RETURNED', 'Returned', Icons.login_rounded, AppColors.primary, loading: _loading)),
          ]),
        ]),
      ),
    );
  }

  Widget _sectionLabel(String s) => Text(s, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.textSecondary));

  Widget _movementBtn(String type, String label, IconData icon, Color color, {bool loading = false}) => ElevatedButton(
    onPressed: loading ? null : () => _record(type),
    style: ElevatedButton.styleFrom(
      backgroundColor: color.withOpacity(0.1), foregroundColor: color,
      side: BorderSide(color: color.withOpacity(0.3)),
      padding: const EdgeInsets.symmetric(vertical: 16),
      elevation: 0,
    ),
    child: loading ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: color)) : Column(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 22, color: color),
      const SizedBox(height: 6),
      Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color), textAlign: TextAlign.center),
    ]),
  );

  Widget _noPassCard() => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(color: const Color(0xFFFFFBEB), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFFDE68A))),
    child: const Row(children: [
      Icon(Icons.warning_amber_rounded, color: AppColors.warning),
      SizedBox(width: 10),
      Expanded(child: Text('No approved gatepass. Apply and get it approved first.', style: TextStyle(fontSize: 13, color: AppColors.warning))),
    ]),
  );
}
