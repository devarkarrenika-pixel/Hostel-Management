import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/api.dart';
import '../../core/auth_state.dart';
import '../../core/helpers.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';

class NewGatepassScreen extends StatefulWidget {
  const NewGatepassScreen({super.key});

  @override
  State<NewGatepassScreen> createState() => _NewGatepassScreenState();
}

class _NewGatepassScreenState extends State<NewGatepassScreen> {
  final _form = GlobalKey<FormState>();
  final _purpose = TextEditingController();
  DateTime _date = DateTime.now();
  TimeOfDay _time = TimeOfDay.now();
  int _days = 1;
  bool _busy = false;

  @override
  void dispose() {
    _purpose.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final today = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(today.year, today.month, today.day),
      lastDate: today.add(const Duration(days: 180)),
    );
    if (d != null) setState(() => _date = d);
  }

  Future<void> _pickTime() async {
    final t = await showTimePicker(context: context, initialTime: _time);
    if (t != null) setState(() => _time = t);
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await context.read<AuthState>().api.post('/api/gatepass', {
        'purpose': _purpose.text.trim(),
        'leave_date': DateFormat('yyyy-MM-dd').format(_date),
        'leave_time':
            '${_time.hour.toString().padLeft(2, '0')}:${_time.minute.toString().padLeft(2, '0')}',
        'days': _days,
      });
      if (!mounted) return;
      toast(context, 'Request submitted for warden approval.');
      Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _picker(String label, String value, IconData icon, VoidCallback onTap) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: const TextStyle(
                  fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155))),
          const SizedBox(height: 6),
          InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(color: const Color(0xFFCBD5E1)),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(children: [
                Icon(icon, size: 18, color: AppColors.muted),
                const SizedBox(width: 8),
                Text(value, style: const TextStyle(fontSize: 15)),
              ]),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final returnDate = _date.add(Duration(days: _days));
    return Scaffold(
      appBar: AppBar(title: const Text('New gatepass request')),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            AppField(
              label: 'Purpose of leave',
              controller: _purpose,
              maxLines: 3,
              validator: required,
              capitalization: TextCapitalization.sentences,
            ),
            Row(children: [
              _picker('Leaving on', DateFormat('dd MMM yyyy').format(_date),
                  Icons.calendar_today_outlined, _pickDate),
              const SizedBox(width: 12),
              _picker('Time', _time.format(context), Icons.schedule, _pickTime),
            ]),
            const SizedBox(height: 18),
            const Text('Number of days',
                style: TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155))),
            const SizedBox(height: 6),
            Panel(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Row(children: [
                IconButton(
                    onPressed: _days > 1 ? () => setState(() => _days--) : null,
                    icon: const Icon(Icons.remove)),
                Expanded(
                    child: Text('$_days',
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600))),
                IconButton(
                    onPressed: _days < 30 ? () => setState(() => _days++) : null,
                    icon: const Icon(Icons.add)),
              ]),
            ),
            const SizedBox(height: 12),
            Panel(
              color: const Color(0xFFEFF6FF),
              child: Row(children: [
                const Icon(Icons.event_available_outlined, color: AppColors.navy, size: 20),
                const SizedBox(width: 10),
                Expanded(
                    child: Text('Expected return: ${DateFormat('EEE, dd MMM yyyy').format(returnDate)}',
                        style: const TextStyle(fontWeight: FontWeight.w500))),
              ]),
            ),
            const SizedBox(height: 8),
            const Text(
                'Requests should be submitted at least 4 hours before departure. The campus gate closes at 9:30 PM.',
                style: TextStyle(fontSize: 12.5, color: AppColors.muted, height: 1.4)),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('Submit request'),
            ),
          ],
        ),
      ),
    );
  }
}
