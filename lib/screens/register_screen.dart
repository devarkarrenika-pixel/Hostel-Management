import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api.dart';
import '../core/auth_state.dart';
import '../core/helpers.dart';
import '../core/theme.dart';
import '../widgets/common.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _c = {
    for (final k in ['name', 'student_id', 'branch', 'room', 'block', 'floor', 'contact', 'email', 'password'])
      k: TextEditingController()
  };
  String? _photo;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    final p = await captureSelfie();
    if (p != null) setState(() => _photo = p);
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    if (_photo == null) {
      toast(context, 'A clear front-facing photo is required.', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      final body = {for (final e in _c.entries) e.key: e.value.text.trim()};
      body['password'] = _c['password']!.text;
      final res = await context
          .read<AuthState>()
          .api
          .post('/api/register', {...body, 'photo': _photo});
      if (!mounted) return;
      toast(context, res['message'] ?? 'Registration successful.');
      Navigator.pop(context);
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Student registration')),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            AppField(
                label: 'Full name',
                controller: _c['name']!,
                validator: required,
                capitalization: TextCapitalization.words),
            AppField(
                label: 'Student ID / PRN',
                controller: _c['student_id']!,
                validator: required),
            AppField(
                label: 'Branch',
                controller: _c['branch']!,
                validator: required,
                capitalization: TextCapitalization.words),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                    child: AppField(
                        label: 'Block', controller: _c['block']!, validator: required)),
                const SizedBox(width: 12),
                Expanded(
                    child: AppField(
                        label: 'Floor', controller: _c['floor']!, validator: required)),
                const SizedBox(width: 12),
                Expanded(
                    child: AppField(
                        label: 'Room', controller: _c['room']!, validator: required)),
              ],
            ),
            AppField(
              label: 'Mobile number',
              controller: _c['contact']!,
              keyboard: TextInputType.phone,
              validator: (v) => RegExp(r'^\d{10}$').hasMatch((v ?? '').trim())
                  ? null
                  : 'Enter a 10-digit number',
            ),
            AppField(
              label: 'Email',
              controller: _c['email']!,
              keyboard: TextInputType.emailAddress,
              validator: (v) =>
                  (v ?? '').contains('@') ? null : 'Enter a valid email address',
            ),
            AppField(
              label: 'Password',
              controller: _c['password']!,
              obscure: true,
              validator: (v) =>
                  (v ?? '').length >= 6 ? null : 'Use at least 6 characters',
            ),
            const Text('Registration photo',
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF334155))),
            const SizedBox(height: 6),
            Panel(
              onTap: _pickPhoto,
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      width: 64,
                      height: 64,
                      color: const Color(0xFFF1F5F9),
                      child: _photo == null
                          ? const Icon(Icons.photo_camera_outlined,
                              color: AppColors.muted)
                          : Image.memory(base64Decode(_photo!.split(',').last),
                              fit: BoxFit.cover),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_photo == null ? 'Take a photo' : 'Retake photo',
                            style: const TextStyle(fontWeight: FontWeight.w600)),
                        const SizedBox(height: 2),
                        const Text(
                            'Face the camera in good light. This is used to verify you at the gate.',
                            style: TextStyle(fontSize: 12.5, color: AppColors.muted)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('Register'),
            ),
          ],
        ),
      ),
    );
  }
}
