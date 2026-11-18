import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import '../services/auth_service.dart';
import '../theme/app_theme.dart';
import '../widgets/app_button.dart';
import '../widgets/app_text_field.dart';
import '../widgets/logo_header.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey  = GlobalKey<FormState>();
  final _idCtrl   = TextEditingController();
  final _passCtrl = TextEditingController();
  String _role    = 'student';
  bool   _obscure = true;
  bool   _loading = false;

  @override
  void dispose() { _idCtrl.dispose(); _passCtrl.dispose(); super.dispose(); }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    final auth = context.read<AuthService>();
    try {
      final res = await auth.login(
        studentId: _idCtrl.text.trim(),
        password:  _passCtrl.text,
        role:      _role,
      );
      if (!mounted) return;
      if (res['ok'] != true) {
        _showError(res['message'] ?? 'Login failed');
      }
    } catch (e) {
      _showError('Connection error. Is the server running?');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: AppColors.error,
      behavior: SnackBarBehavior.floating,
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const LogoHeader(
                  title: 'Welcome back',
                  subtitle: 'Sign in to your DPCOE hostel account',
                ),
                const SizedBox(height: 36),

                // Role selector
                _RoleSelector(
                  selected: _role,
                  onChanged: (v) => setState(() => _role = v),
                ),
                const SizedBox(height: 24),

                AppTextField(
                  controller: _idCtrl,
                  label: _role == 'student' ? 'Student ID / PRN' : 'Username',
                  hint: _role == 'student' ? 'e.g. CE2023001' : 'Enter username',
                  prefixIcon: Icons.person_outline_rounded,
                  textCapitalization: TextCapitalization.characters,
                  validator: (v) => v == null || v.trim().isEmpty ? 'Required' : null,
                ),
                const SizedBox(height: 16),

                AppTextField(
                  controller: _passCtrl,
                  label: 'Password',
                  hint: 'Enter your password',
                  prefixIcon: Icons.lock_outline_rounded,
                  obscureText: _obscure,
                  suffixIcon: IconButton(
                    icon: Icon(_obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 20, color: AppColors.textMuted),
                    onPressed: () => setState(() => _obscure = !_obscure),
                  ),
                  validator: (v) => v == null || v.isEmpty ? 'Required' : null,
                ),
                const SizedBox(height: 10),

                if (_role == 'student')
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () => context.push('/forgot-password'),
                      child: const Text('Forgot Password?'),
                    ),
                  ),
                const SizedBox(height: 20),

                AppButton(
                  label: 'Sign In',
                  loading: _loading,
                  onPressed: _submit,
                  icon: Icons.arrow_forward_rounded,
                  iconAtEnd: true,
                ),
                const SizedBox(height: 28),

                if (_role == 'student') ...[
                  Row(children: [
                    const Expanded(child: Divider()),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Text('New student?', style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
                    ),
                    const Expanded(child: Divider()),
                  ]),
                  const SizedBox(height: 16),
                  OutlinedButton(
                    onPressed: () => context.push('/register'),
                    child: const Text('Create Account'),
                  ),
                ],

                const SizedBox(height: 32),
                Center(
                  child: Text(
                    'Dr. Panjabrao Deshmukh College of Engineering\nAmravati, Maharashtra',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 11, color: AppColors.textMuted, height: 1.6),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RoleSelector extends StatelessWidget {
  const _RoleSelector({required this.selected, required this.onChanged});
  final String selected;
  final ValueChanged<String> onChanged;

  static const _roles = [
    ('student',  'Student',  Icons.school_outlined),
    ('warden',   'Warden',   Icons.admin_panel_settings_outlined),
    ('watchman', 'Watchman', Icons.security_outlined),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.primaryLight,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.primaryBorder),
      ),
      padding: const EdgeInsets.all(4),
      child: Row(
        children: _roles.map((r) {
          final active = selected == r.$1;
          return Expanded(
            child: GestureDetector(
              onTap: () => onChanged(r.$1),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                decoration: BoxDecoration(
                  color: active ? AppColors.primary : Colors.transparent,
                  borderRadius: BorderRadius.circular(9),
                ),
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(r.$3, size: 16, color: active ? Colors.white : AppColors.textMuted),
                    const SizedBox(width: 6),
                    Text(r.$2, style: TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w600,
                      color: active ? Colors.white : AppColors.textMuted,
                    )),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}
