import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../services/auth_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_text_field.dart';

class ApplyGatepassScreen extends StatefulWidget {
  const ApplyGatepassScreen({super.key});
  @override State<ApplyGatepassScreen> createState() => _ApplyGatepassScreenState();
}

class _ApplyGatepassScreenState extends State<ApplyGatepassScreen> {
  final _formKey     = GlobalKey<FormState>();
  final _purposeCtrl = TextEditingController();
  final _daysCtrl    = TextEditingController();
  DateTime? _leaveDate;
  TimeOfDay? _leaveTime;
  bool _loading = false;

  @override void dispose() { _purposeCtrl.dispose(); _daysCtrl.dispose(); super.dispose(); }

  Future<void> _pickDate() async {
    final d = await showDatePicker(context: context, initialDate: DateTime.now().add(const Duration(days: 1)), firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 90)));
    if (d != null) setState(() => _leaveDate = d);
  }

  Future<void> _pickTime() async {
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.now());
    if (t != null) setState(() => _leaveTime = t);
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_leaveDate == null) { _msg('Select leave date', error: true); return; }
    if (_leaveTime == null) { _msg('Select leave time', error: true); return; }
    setState(() => _loading = true);
    try {
      final res = await context.read<AuthService>().post('/api/gatepass', {
        'purpose':    _purposeCtrl.text.trim(),
        'leave_date': DateFormat('yyyy-MM-dd').format(_leaveDate!),
        'leave_time': _leaveTime!.format(context),
        'days':       int.tryParse(_daysCtrl.text) ?? 1,
      });
      if (!mounted) return;
      if (res['ok'] == true) { _msg('Gatepass submitted!'); context.go('/student/passes'); }
      else { _msg(res['message'] ?? 'Failed', error: true); }
    } catch(e) { _msg('$e', error: true); } finally { if(mounted) setState(()=>_loading=false); }
  }

  void _msg(String m, {bool error = false}) => ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(m), backgroundColor: error ? AppColors.error : AppColors.success, behavior: SnackBarBehavior.floating));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: const Text('Apply Gatepass'),
        backgroundColor: AppColors.surface,
        bottom: PreferredSize(preferredSize: const Size.fromHeight(1), child: Divider(height: 1, color: AppColors.surfaceBorder)),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _infoCard(),
              const SizedBox(height: 20),
              AppTextField(
                controller: _purposeCtrl, label: 'Purpose of Leave', prefixIcon: Icons.edit_note_rounded,
                hint: 'e.g. Family function, medical, personal work', maxLines: 3,
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
              const SizedBox(height: 16),

              Row(children: [
                Expanded(child: _pickerTile('Leave Date', _leaveDate != null ? DateFormat('dd MMM yyyy').format(_leaveDate!) : null, Icons.calendar_today_outlined, _pickDate)),
                const SizedBox(width: 12),
                Expanded(child: _pickerTile('Leave Time', _leaveTime?.format(context), Icons.access_time_rounded, _pickTime)),
              ]),
              const SizedBox(height: 16),

              AppTextField(
                controller: _daysCtrl, label: 'Number of Days', prefixIcon: Icons.today_outlined,
                keyboardType: TextInputType.number,
                validator: (v) {
                  final n = int.tryParse(v ?? '');
                  return (n == null || n < 1) ? 'Enter valid days (≥1)' : null;
                },
              ),
              const SizedBox(height: 28),
              AppButton(label: 'Submit Request', loading: _loading, onPressed: _submit, icon: Icons.send_rounded, iconAtEnd: true),
            ],
          ),
        ),
      ),
    );
  }

  Widget _infoCard() => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(color: AppColors.primaryLight, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.primaryBorder)),
    child: Row(children: [
      const Icon(Icons.info_outline_rounded, size: 18, color: AppColors.primary),
      const SizedBox(width: 10),
      const Expanded(child: Text('Submit requests at least 24 hours before departure. Approval required from the warden.', style: TextStyle(fontSize: 12, color: AppColors.primary, height: 1.5))),
    ]),
  );

  Widget _pickerTile(String label, String? value, IconData icon, VoidCallback onTap) => GestureDetector(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface, borderRadius: BorderRadius.circular(10),
        border: Border.all(color: value != null ? AppColors.primary : AppColors.surfaceBorder),
      ),
      child: Row(children: [
        Icon(icon, size: 18, color: value != null ? AppColors.primary : AppColors.textMuted),
        const SizedBox(width: 10),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(fontSize: 11, color: AppColors.textMuted, fontWeight: FontWeight.w500)),
          const SizedBox(height: 2),
          Text(value ?? 'Tap to select', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: value != null ? AppColors.textPrimary : AppColors.textMuted)),
        ])),
      ]),
    ),
  );
}
