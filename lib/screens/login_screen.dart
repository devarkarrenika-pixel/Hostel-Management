import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api.dart';
import '../core/auth_state.dart';
import '../core/helpers.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import 'forgot_password_screen.dart';
import 'register_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _id = TextEditingController();
  final _pw = TextEditingController();
  String _role = 'student';
  bool _busy = false;
  bool _hide = true;

  @override
  void dispose() {
    _id.dispose();
    _pw.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await context.read<AuthState>().login(_role, _id.text.trim(), _pw.text);
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _serverDialog() async {
    final api = context.read<AuthState>().api;
    final c = TextEditingController(text: api.baseUrl);
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Server address'),
        content: TextField(
          controller: c,
          keyboardType: TextInputType.url,
          decoration: const InputDecoration(hintText: Api.defaultBase),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Save')),
        ],
      ),
    );
    if (saved == true) await api.setBaseUrl(c.text);
  }

  @override
  Widget build(BuildContext context) {
    final isStudent = _role == 'student';
    return Scaffold(
      backgroundColor: AppColors.ink,
      body: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: IconButton(
                tooltip: 'Server address',
                onPressed: _serverDialog,
                icon: const Icon(Icons.settings_outlined, color: Color(0xFF94A3B8)),
              ),
            ),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Form(
                        key: _form,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 40,
                                  height: 40,
                                  decoration: BoxDecoration(
                                    color: AppColors.navy,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: const Icon(Icons.verified_user_outlined,
                                      color: Colors.white, size: 22),
                                ),
                                const SizedBox(width: 12),
                                const Expanded(
                                  child: Text('DHOLE PATIL COLLEGE OF ENGINEERING',
                                      style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: 0.6,
                                          color: Color(0xFF2563EB))),
                                ),
                              ],
                            ),
                            const SizedBox(height: 20),
                            const Text('Hostel Gatepass Portal',
                                style: TextStyle(
                                    fontSize: 22, fontWeight: FontWeight.w700)),
                            const SizedBox(height: 4),
                            const Text('Sign in to continue',
                                style: TextStyle(color: AppColors.muted)),
                            const SizedBox(height: 20),
                            SizedBox(
                              width: double.infinity,
                              child: SegmentedButton<String>(
                                showSelectedIcon: false,
                                segments: const [
                                  ButtonSegment(value: 'student', label: Text('Student')),
                                  ButtonSegment(value: 'warden', label: Text('Warden')),
                                  ButtonSegment(value: 'security', label: Text('Security')),
                                ],
                                selected: {_role},
                                onSelectionChanged: (s) => setState(() {
                                  _role = s.first;
                                  _id.clear();
                                }),
                              ),
                            ),
                            const SizedBox(height: 20),
                            AppField(
                              label: isStudent ? 'Student ID / PRN' : 'Username',
                              controller: _id,
                              validator: required,
                              action: TextInputAction.next,
                            ),
                            AppField(
                              label: 'Password',
                              controller: _pw,
                              obscure: _hide,
                              validator: required,
                              suffix: IconButton(
                                icon: Icon(
                                    _hide ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                                    size: 20),
                                onPressed: () => setState(() => _hide = !_hide),
                              ),
                            ),
                            FilledButton(
                              onPressed: _busy ? null : _submit,
                              child: _busy
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2, color: Colors.white))
                                  : const Text('Sign in'),
                            ),
                            if (isStudent) ...[
                              const SizedBox(height: 8),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  TextButton(
                                    onPressed: () => Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                            builder: (_) => const ForgotPasswordScreen())),
                                    child: const Text('Forgot password?'),
                                  ),
                                  TextButton(
                                    onPressed: () => Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                            builder: (_) => const RegisterScreen())),
                                    child: const Text('Create account'),
                                  ),
                                ],
                              ),
                            ],
                            const Divider(height: 28),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                _legal('Privacy Policy', '/privacy'),
                                const Text('  •  ',
                                    style: TextStyle(color: AppColors.muted)),
                                _legal('Terms', '/terms'),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _legal(String label, String path) => InkWell(
        onTap: () => openExternal('${context.read<AuthState>().api.baseUrl}$path'),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Text(label,
              style: const TextStyle(fontSize: 12.5, color: AppColors.muted)),
        ),
      );
}
