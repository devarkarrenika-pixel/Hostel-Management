import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import '../services/auth_service.dart';
import '../theme/app_theme.dart';
import '../widgets/app_button.dart';
import '../widgets/app_text_field.dart';
import '../widgets/logo_header.dart';

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});
  @override State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _idCtrl    = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _tokenCtrl = TextEditingController();
  final _newPwCtrl = TextEditingController();
  final _confCtrl  = TextEditingController();
  bool _loading = false;
  bool _step2   = false;
  String? _devToken;

  @override void dispose() { for (final c in [_idCtrl,_emailCtrl,_tokenCtrl,_newPwCtrl,_confCtrl]) c.dispose(); super.dispose(); }

  void _msg(String m, {bool error = false}) => ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(m), backgroundColor: error ? AppColors.error : AppColors.success, behavior: SnackBarBehavior.floating));

  Future<void> _requestCode() async {
    if (_idCtrl.text.trim().isEmpty || _emailCtrl.text.trim().isEmpty) { _msg('Fill all fields', error: true); return; }
    setState(() => _loading = true);
    try {
      final res = await context.read<AuthService>().post('/api/forgot-password', {'student_id': _idCtrl.text.trim(), 'email': _emailCtrl.text.trim()});
      if (res['ok'] == true) {
        setState(() { _step2 = true; _devToken = res['token']; if (_devToken != null) _tokenCtrl.text = _devToken!; });
        _msg(res['message'] ?? 'Code sent!');
      } else { _msg(res['message'] ?? 'Failed', error: true); }
    } catch(e) { _msg('$e', error: true); } finally { if(mounted) setState(()=>_loading=false); }
  }

  Future<void> _resetPassword() async {
    if (_newPwCtrl.text != _confCtrl.text) { _msg('Passwords do not match', error: true); return; }
    if (_newPwCtrl.text.length < 6) { _msg('Min 6 characters', error: true); return; }
    setState(() => _loading = true);
    try {
      final res = await context.read<AuthService>().post('/api/reset-password', {'token': _tokenCtrl.text.trim().toUpperCase(), 'new_password': _newPwCtrl.text});
      if (res['ok'] == true) { _msg(res['message'] ?? 'Password reset!'); context.go('/login'); }
      else { _msg(res['message'] ?? 'Failed', error: true); }
    } catch(e) { _msg('$e', error: true); } finally { if(mounted) setState(()=>_loading=false); }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(leading: BackButton(onPressed: () => context.pop())),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const LogoHeader(title: 'Reset Password', subtitle: 'Enter your Student ID and registered email'),
            const SizedBox(height: 32),
            if (!_step2) ...[
              AppTextField(controller: _idCtrl, label: 'Student ID / PRN', prefixIcon: Icons.badge_outlined, textCapitalization: TextCapitalization.characters),
              const SizedBox(height: 16),
              AppTextField(controller: _emailCtrl, label: 'Registered Email', prefixIcon: Icons.email_outlined, keyboardType: TextInputType.emailAddress),
              const SizedBox(height: 24),
              AppButton(label: 'Send Reset Code', loading: _loading, onPressed: _requestCode, icon: Icons.send_outlined, iconAtEnd: true),
            ] else ...[
              if (_devToken != null)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: const Color(0xFFFFFBEB), borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFFFDE68A))),
                  child: Row(children: [
                    const Icon(Icons.info_outline, color: Color(0xFFD97706), size: 18),
                    const SizedBox(width: 10),
                    Expanded(child: SelectableText('Dev mode — your reset code: $_devToken', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF92400E)))),
                  ]),
                ),
              if (_devToken != null) const SizedBox(height: 16),
              AppTextField(controller: _tokenCtrl, label: 'Reset Code', prefixIcon: Icons.key_outlined, textCapitalization: TextCapitalization.characters),
              const SizedBox(height: 14),
              AppTextField(controller: _newPwCtrl, label: 'New Password', prefixIcon: Icons.lock_outline_rounded, obscureText: true),
              const SizedBox(height: 14),
              AppTextField(controller: _confCtrl, label: 'Confirm Password', prefixIcon: Icons.lock_outline_rounded, obscureText: true),
              const SizedBox(height: 24),
              AppButton(label: 'Reset Password', loading: _loading, onPressed: _resetPassword, icon: Icons.check_rounded, iconAtEnd: true),
              const SizedBox(height: 14),
              OutlinedButton(onPressed: () => setState(() => _step2 = false), child: const Text('← Back')),
            ],
          ],
        ),
      ),
    );
  }
}
