import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../theme/constants.dart';

class AuthService extends ChangeNotifier {
  String? _role;
  String? _studentId;
  String? _name;
  Map<String, dynamic>? _profile;
  bool _loading = false;
  String? _cookieHeader;

  String? get role       => _role;
  String? get studentId  => _studentId;
  String? get name       => _name;
  bool   get isLoggedIn  => _role != null;
  bool   get loading     => _loading;
  Map<String, dynamic>? get profile => _profile;
  String get baseUrl     => AppConstants.baseUrl;

  // ── HTTP helpers ────────────────────────────────────────────────────────────
  Map<String, String> get _headers => {
    'Content-Type': 'application/json',
    if (_cookieHeader != null) 'Cookie': _cookieHeader!,
  };

  void _saveCookie(http.Response res) {
    final raw = res.headers['set-cookie'];
    if (raw != null) {
      _cookieHeader = raw.split(';').first;
    }
  }

  Future<Map<String, dynamic>> _post(String path, Map body) async {
    final res = await http.post(
      Uri.parse('${AppConstants.baseUrl}$path'),
      headers: _headers,
      body: jsonEncode(body),
    ).timeout(AppConstants.connectTimeout);
    _saveCookie(res);
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> _get(String path) async {
    final res = await http.get(
      Uri.parse('${AppConstants.baseUrl}$path'),
      headers: _headers,
    ).timeout(AppConstants.connectTimeout);
    _saveCookie(res);
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  // ── Auth ────────────────────────────────────────────────────────────────────
  Future<void> tryRestoreSession() async {
    final prefs = await SharedPreferences.getInstance();
    _role      = prefs.getString(AppConstants.prefRole);
    _studentId = prefs.getString(AppConstants.prefStudentId);
    _name      = prefs.getString(AppConstants.prefName);
    if (_role != null) notifyListeners();
  }

  Future<Map<String, dynamic>> login({
    required String studentId,
    required String password,
    required String role,
  }) async {
    _loading = true; notifyListeners();
    try {
      final data = await _post('/api/login', {
        'student_id': studentId,
        'password': password,
        'role': role,
      });
      if (data['ok'] == true) {
        _role      = role;
        _studentId = studentId;
        _name      = data['name'] ?? studentId;
        _profile   = data;
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(AppConstants.prefRole,      _role!);
        await prefs.setString(AppConstants.prefStudentId, _studentId!);
        await prefs.setString(AppConstants.prefName,      _name!);
        notifyListeners();
      }
      return data;
    } finally {
      _loading = false; notifyListeners();
    }
  }

  Future<Map<String, dynamic>> register(Map<String, dynamic> body) async {
    _loading = true; notifyListeners();
    try {
      return await _post('/api/register', body);
    } finally {
      _loading = false; notifyListeners();
    }
  }

  Future<void> logout() async {
    await _post('/api/logout', {});
    _role = _studentId = _name = _profile = _cookieHeader = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    notifyListeners();
  }

  // ── API helpers exposed to screens ─────────────────────────────────────────
  Future<Map<String, dynamic>> get(String path)              => _get(path);
  Future<Map<String, dynamic>> post(String path, Map body)   => _post(path, body);
}
