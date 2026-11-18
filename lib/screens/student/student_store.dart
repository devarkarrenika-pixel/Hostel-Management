import 'package:flutter/foundation.dart';

import '../../core/api.dart';
import '../../models.dart';

class StudentStore extends ChangeNotifier {
  final Api api;
  StudentStore(this.api);

  List<Gatepass> passes = [];
  List<Map<String, dynamic>> movements = [];
  bool loading = true;
  String? error;
  bool _dead = false;

  List<Gatepass> get approved => passes.where((p) => p.approved).toList();

  Future<void> refresh() async {
    loading = true;
    _notify();
    try {
      final a = await api.get('/api/student/gatepasses');
      final b = await api.get('/api/movements');
      passes = (a['gatepasses'] as List)
          .map((e) => Gatepass(Map<String, dynamic>.from(e)))
          .toList();
      movements = (b['movements'] as List)
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      error = null;
    } on ApiException catch (e) {
      error = e.message;
    }
    loading = false;
    _notify();
  }

  void _notify() {
    if (!_dead) notifyListeners();
  }

  @override
  void dispose() {
    _dead = true;
    super.dispose();
  }
}
