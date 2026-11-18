import 'package:flutter/material.dart';

import 'api.dart';

enum Role { none, student, warden, security }

final navigatorKey = GlobalKey<NavigatorState>();

class AuthState extends ChangeNotifier {
  final Api api = Api();
  Role role = Role.none;
  Map<String, dynamic>? student;
  bool restoring = true;

  AuthState() {
    api.onUnauthorized = _expire;
  }

  Future<void> restore() async {
    await api.loadPrefs();
    try {
      _applyMe(await api.get('/api/me'));
    } catch (_) {
      role = Role.none;
    }
    restoring = false;
    notifyListeners();
  }

  void _applyMe(Map<String, dynamic> d) {
    switch (d['role']) {
      case 'student':
        role = Role.student;
        student = Map<String, dynamic>.from(d['student'] ?? {});
        break;
      case 'warden':
        role = Role.warden;
        break;
      case 'watchman':
        role = Role.security;
        break;
      default:
        role = Role.none;
    }
  }

  Future<void> login(String roleKey, String id, String password) async {
    final body = roleKey == 'student'
        ? {'role': 'student', 'student_id': id, 'password': password}
        : {
            'role': roleKey == 'security' ? 'watchman' : 'warden',
            'username': id,
            'password': password,
          };
    await api.post('/api/login', body);
    _applyMe(await api.get('/api/me'));
    notifyListeners();
  }

  Future<void> logout() async {
    try {
      await api.post('/api/logout');
    } catch (_) {}
    await _reset();
  }

  void _expire() {
    if (role != Role.none) _reset();
  }

  Future<void> _reset() async {
    await api.clearSession();
    role = Role.none;
    student = null;
    navigatorKey.currentState?.popUntil((r) => r.isFirst);
    notifyListeners();
  }
}
