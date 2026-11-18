import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'dart:io';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../services/auth_service.dart';
import '../theme/app_theme.dart';
import '../theme/constants.dart';
import '../widgets/app_button.dart';
import '../widgets/app_text_field.dart';
import '../widgets/logo_header.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});
  @override State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey  = GlobalKey<FormState>();
  final _idCtrl   = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _roomCtrl = TextEditingController();
  final _blkCtrl  = TextEditingController();
  final _flrCtrl  = TextEditingController();
  final _branchCtrl = TextEditingController();
  final _contactCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passCtrl  = TextEditingController();
  File? _photo;
  bool _loading = false;

  @override
  void dispose() {
    for (final c in [_idCtrl,_nameCtrl,_roomCtrl,_blkCtrl,_flrCtrl,_branchCtrl,_contactCtrl,_emailCtrl,_passCtrl]) c.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    final p = await ImagePicker().pickImage(source: ImageSource.camera, imageQuality: 80);
    if (p != null) setState(() => _photo = File(p.path));
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_photo == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please capture your photo'), backgroundColor: AppColors.error));
      return;
    }
    setState(() => _loading = true);
    try {
      final auth = context.read<AuthService>();
      final bytes = await _photo!.readAsBytes();
      final b64   = base64Encode(bytes);
      final res = await auth.register({
        'student_id': _idCtrl.text.trim(),
        'name':       _nameCtrl.text.trim(),
        'room':       _roomCtrl.text.trim(),
        'block':      _blkCtrl.text.trim(),
        'floor':      _flrCtrl.text.trim(),
        'branch':     _branchCtrl.text.trim(),
        'contact':    _contactCtrl.text.trim(),
        'email':      _emailCtrl.text.trim(),
        'password':   _passCtrl.text,
        'photo_b64':  b64,
      });
      if (!mounted) return;
      if (res['ok'] == true) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Registration successful! Please log in.'), backgroundColor: AppColors.success));
        context.go('/login');
      } else {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(res['message'] ?? 'Registration failed'), backgroundColor: AppColors.error));
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e'), backgroundColor: AppColors.error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(leading: BackButton(onPressed: () => context.pop())),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const LogoHeader(title: 'Create Account', subtitle: 'Register as a hostel student'),
              const SizedBox(height: 28),

              // Photo capture
              GestureDetector(
                onTap: _pickPhoto,
                child: Center(
                  child: Container(
                    width: 96, height: 110,
                    decoration: BoxDecoration(
                      color: AppColors.primaryLight,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: _photo == null ? AppColors.primaryBorder : AppColors.primary, width: 2),
                    ),
                    child: _photo != null
                        ? ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.file(_photo!, fit: BoxFit.cover, width: 96, height: 110))
                        : const Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                            Icon(Icons.camera_alt_outlined, size: 32, color: AppColors.primary),
                            SizedBox(height: 6),
                            Text('Tap to capture\nPhoto', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: AppColors.primary, fontWeight: FontWeight.w600)),
                          ]),
                  ),
                ),
              ),
              const SizedBox(height: 24),

              _field(_idCtrl, 'Student ID / PRN', Icons.badge_outlined, caps: TextCapitalization.characters),
              _field(_nameCtrl, 'Full Name', Icons.person_outline_rounded, caps: TextCapitalization.words),
              Row(children: [
                Expanded(child: _field(_roomCtrl, 'Room No.', Icons.door_front_door_outlined)),
                const SizedBox(width: 12),
                Expanded(child: _field(_blkCtrl, 'Block', Icons.apartment_outlined, required: false)),
              ]),
              Row(children: [
                Expanded(child: _field(_flrCtrl, 'Floor', Icons.layers_outlined, required: false)),
                const SizedBox(width: 12),
                Expanded(child: _field(_branchCtrl, 'Branch', Icons.school_outlined, caps: TextCapitalization.words)),
              ]),
              _field(_contactCtrl, 'Contact Number', Icons.phone_outlined, type: TextInputType.phone),
              _field(_emailCtrl, 'Email Address', Icons.email_outlined, type: TextInputType.emailAddress),
              _field(_passCtrl, 'Password (min 6 chars)', Icons.lock_outline_rounded, obscure: true),
              const SizedBox(height: 24),

              AppButton(label: 'Create Account', loading: _loading, onPressed: _submit, icon: Icons.check_rounded, iconAtEnd: true),
              const SizedBox(height: 20),
              Center(child: TextButton(onPressed: () => context.go('/login'), child: const Text('Already have an account? Sign In'))),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _field(TextEditingController c, String label, IconData icon, {
    TextInputType? type, bool obscure = false, bool required = true,
    TextCapitalization caps = TextCapitalization.none,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: AppTextField(
        controller: c, label: label, prefixIcon: icon,
        keyboardType: type, obscureText: obscure, textCapitalization: caps,
        validator: required ? (v) => (v == null || v.trim().isEmpty) ? 'Required' : null : null,
      ),
    );
  }
}
