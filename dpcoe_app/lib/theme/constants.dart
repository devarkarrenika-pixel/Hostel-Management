// ─── App-wide constants ──────────────────────────────────────────────────────
class AppConstants {
  // Change to your Flask server URL when testing on a real device
  // For Android emulator: http://10.0.2.2:5000
  // For iOS simulator:    http://localhost:5000
  // For real device:      http://<your-local-IP>:5000
  static const String baseUrl = 'http://10.0.2.2:5000';

  static const Duration connectTimeout = Duration(seconds: 15);
  static const Duration receiveTimeout = Duration(seconds: 20);

  // Roles
  static const String roleStudent  = 'student';
  static const String roleWarden   = 'warden';
  static const String roleWatchman = 'watchman';

  // SharedPrefs keys
  static const String prefRole      = 'user_role';
  static const String prefStudentId = 'student_id';
  static const String prefName      = 'user_name';

  AppConstants._();
}
