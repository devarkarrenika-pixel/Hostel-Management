import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class ApiException implements Exception {
  final String message;
  final int? status;
  ApiException(this.message, [this.status]);
  @override
  String toString() => message;
}

/// Thin client for the Flask backend. The server uses a cookie session,
/// so the session cookie is captured and replayed on every request.
class Api {
  static const defaultBase = 'https://gatepass.dpcoe.ac.in';

  String baseUrl = defaultBase;
  String? _cookie;
  void Function()? onUnauthorized;
  final http.Client _client = http.Client();

  Future<void> loadPrefs() async {
    final p = await SharedPreferences.getInstance();
    baseUrl = p.getString('base_url') ?? defaultBase;
    _cookie = p.getString('cookie');
  }

  Future<void> setBaseUrl(String url) async {
    var u = url.trim();
    while (u.endsWith('/')) {
      u = u.substring(0, u.length - 1);
    }
    baseUrl = u.isEmpty ? defaultBase : u;
    _cookie = null;
    final p = await SharedPreferences.getInstance();
    await p.setString('base_url', baseUrl);
    await p.remove('cookie');
  }

  Future<void> clearSession() async {
    _cookie = null;
    final p = await SharedPreferences.getInstance();
    await p.remove('cookie');
  }

  String assetUrl(String? relative) =>
      (relative == null || relative.isEmpty) ? '' : '$baseUrl/$relative';

  Future<Map<String, dynamic>> get(String path) => _send('GET', path);
  Future<Map<String, dynamic>> post(String path, [Map<String, dynamic>? body]) =>
      _send('POST', path, body);

  Future<Map<String, dynamic>> _send(String method, String path,
      [Map<String, dynamic>? body]) async {
    final headers = {
      'Content-Type': 'application/json',
      if (_cookie != null) 'Cookie': _cookie!,
    };
    final uri = Uri.parse('$baseUrl$path');
    http.Response res;
    try {
      final req = method == 'GET'
          ? _client.get(uri, headers: headers)
          : _client.post(uri, headers: headers, body: jsonEncode(body ?? {}));
      res = await req.timeout(const Duration(seconds: 25));
    } catch (_) {
      throw ApiException(
          'Unable to reach the server. Check your connection and try again.');
    }

    final setCookie = res.headers['set-cookie'];
    if (setCookie != null && setCookie.contains('session=')) {
      _cookie = setCookie.split(';').first;
      SharedPreferences.getInstance().then((p) => p.setString('cookie', _cookie!));
    }

    Map<String, dynamic> data = {};
    try {
      final decoded = jsonDecode(res.body);
      if (decoded is Map<String, dynamic>) data = decoded;
    } catch (_) {}

    if (res.statusCode == 401 && path != '/api/login') onUnauthorized?.call();
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw ApiException(
          data['message']?.toString() ?? 'Request failed (${res.statusCode})',
          res.statusCode);
    }
    return data;
  }
}
