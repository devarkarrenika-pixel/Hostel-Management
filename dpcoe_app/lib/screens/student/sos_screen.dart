import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:geolocator/geolocator.dart';
import '../../services/auth_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_text_field.dart';

class SosScreen extends StatefulWidget {
  const SosScreen({super.key});
  @override State<SosScreen> createState() => _SosScreenState();
}

class _SosScreenState extends State<SosScreen> {
  final _msgCtrl = TextEditingController();
  bool _loading = false;
  Position? _pos;

  @override void dispose() { _msgCtrl.dispose(); super.dispose(); }

  Future<void> _send() async {
    final msg = _msgCtrl.text.trim();
    if (msg.isEmpty) { _snack('Describe your emergency', error: true); return; }
    setState(() => _loading = true);
    try {
      bool svc = await Geolocator.isLocationServiceEnabled();
      if (svc) {
        LocationPermission perm = await Geolocator.checkPermission();
        if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
        if (perm != LocationPermission.deniedForever) {
          _pos = await Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.high);
        }
      }
      final res = await context.read<AuthService>().post('/api/student/sos', {
        'message':   msg,
        'latitude':  _pos?.latitude,
        'longitude': _pos?.longitude,
      });
      if (!mounted) return;
      if (res['ok'] == true) { _snack('SOS alert sent! Help is on the way.'); _msgCtrl.clear(); }
      else { _snack(res['message'] ?? 'Failed', error: true); }
    } catch(e) { _snack('$e', error: true); } finally { if(mounted) setState(()=>_loading=false); }
  }

  void _snack(String m, {bool error = false}) => ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(m), backgroundColor: error ? AppColors.error : AppColors.success, behavior: SnackBarBehavior.floating));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(title: const Text('Emergency SOS'), backgroundColor: AppColors.surface,
        bottom: PreferredSize(preferredSize: const Size.fromHeight(1), child: Divider(height: 1, color: AppColors.surfaceBorder))),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // Emergency icon
          Center(
            child: Container(
              width: 80, height: 80,
              decoration: BoxDecoration(color: AppColors.errorBg, shape: BoxShape.circle, border: Border.all(color: AppColors.error.withOpacity(0.3), width: 2)),
              child: const Icon(Icons.sos_rounded, size: 42, color: AppColors.error),
            ),
          ),
          const SizedBox(height: 20),
          const Text('Emergency Alert', textAlign: TextAlign.center, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppColors.textPrimary)),
          const SizedBox(height: 8),
          const Text('Your location will be shared with the hostel warden automatically.', textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: AppColors.textMuted, height: 1.5)),
          const SizedBox(height: 32),

          AppTextField(controller: _msgCtrl, label: 'Describe your emergency', hint: 'e.g. Medical emergency, accident, lost...', prefixIcon: Icons.warning_amber_rounded, maxLines: 4),
          const SizedBox(height: 20),
          AppButton(label: 'SEND SOS ALERT', loading: _loading, onPressed: _send, icon: Icons.send_rounded, iconAtEnd: true, danger: true),
          const SizedBox(height: 20),
          _tip('Police', '100', Icons.local_police_outlined),
          const SizedBox(height: 8),
          _tip('Ambulance', '108', Icons.local_hospital_outlined),
          const SizedBox(height: 8),
          _tip('Women Helpline', '1091', Icons.support_agent_outlined),
        ]),
      ),
    );
  }

  Widget _tip(String label, String num, IconData icon) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(10), border: Border.all(color: AppColors.surfaceBorder)),
    child: Row(children: [
      Icon(icon, size: 18, color: AppColors.textMuted),
      const SizedBox(width: 10),
      Text(label, style: const TextStyle(fontSize: 13, color: AppColors.textSecondary)),
      const Spacer(),
      Text(num, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.error)),
    ]),
  );
}
