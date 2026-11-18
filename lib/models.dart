class Gatepass {
  final Map<String, dynamic> j;
  Gatepass(this.j);

  String get id => '${j['gatepass_id']}';
  String get studentId => '${j['student_id'] ?? ''}';
  String get purpose => '${j['purpose'] ?? ''}';
  String get leaveDate => '${j['leave_date'] ?? ''}';
  String get leaveTime => '${j['leave_time'] ?? ''}';
  int get days => (j['days'] as num?)?.toInt() ?? 0;
  String get returnDate => '${j['return_date'] ?? ''}';
  String get status => '${j['status'] ?? ''}';
  String? get denialReason => j['denial_reason'] as String?;
  String get name => '${j['name'] ?? ''}';
  String get room => '${j['room'] ?? ''}';
  String get branch => '${j['branch'] ?? ''}';
  String get contact => '${j['contact'] ?? ''}';
  String? get photo => j['photo_path'] as String?;
  bool get approved => status == 'Approved';
  bool get pending => status == 'Pending';
}
