import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api.dart';
import '../core/auth_state.dart';
import '../core/helpers.dart';
import '../core/theme.dart';
import '../widgets/common.dart';

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _id = TextEditingController();
  final _email = TextEditingController();
  final _code = TextEditingController();
  final _pw = TextEditingController();
  final _form1 = GlobalKey<FormState>();
  final _form2 = GlobalKey<FormState>();
  bool _codeSent = false;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_id, _email, _code, _pw]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _run(Future<void> Function() job) async {
    setState(() => _busy = true);
    try {
      await job();
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _request() async {
    if (!_form1.currentState!.validate()) return;
    await _run(() async {
      final res = await context.read<AuthState>().api.post('/api/forgot-password',
          {'student_id': _id.text.trim(), 'email': _email.text.trim()});
      if (!mounted) return;
      // The server returns the code only when e-mail delivery is not configured.
      if (res['token'] != null) _code.text = '${res['token']}';
      toast(context, res['message'] ?? 'Request submitted.');
      setState(() => _codeSent = true);
    });
  }

  Future<void> _reset() async {
    if (!_form2.currentState!.validate()) return;
    await _run(() async {
      final res = await context.read<AuthState>().api.post('/api/reset-password',
          {'token': _code.text.trim(), 'new_password': _pw.text});
      if (!mounted) return;
      toast(context, res['message'] ?? 'Password updated.');
      Navigator.pop(context);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Reset password')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Form(
            key: _form1,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                    'Enter your Student ID and the email you registered with. A reset code will be sent to you.',
                    style: TextStyle(color: AppColors.muted, height: 1.4)),
                const SizedBox(height: 16),
                AppField(label: 'Student ID / PRN', controller: _id, validator: required),
                AppField(
                  label: 'Registered email',
                  controller: _email,
                  keyboard: TextInputType.emailAddress,
                  validator: (v) => (v ?? '').contains('@') ? null : 'Enter a valid email',
                ),
                _codeSent
                    ? OutlinedButton(
                        onPressed: _busy ? null : _request,
                        child: const Text('Send code again'))
                    : FilledButton(
                        onPressed: _busy ? null : _request,
                        child: const Text('Send reset code')),
              ],
            ),
          ),
          if (_codeSent) ...[
            const Divider(height: 40),
            Form(
              key: _form2,
              child: Column(
                children: [
                  AppField(
                      label: 'Reset code',
                      controller: _code,
                      validator: required,
                      capitalization: TextCapitalization.characters),
                  AppField(
                    label: 'New password',
                    controller: _pw,
                    obscure: true,
                    validator: (v) =>
                        (v ?? '').length >= 6 ? null : 'Use at least 6 characters',
                  ),
                  FilledButton(
                      onPressed: _busy ? null : _reset,
                      child: const Text('Update password')),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
