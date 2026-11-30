enum AttendanceStatus {
  present,
  absent,
  pendingReview,
  excused;

  static AttendanceStatus fromApi(String value) => switch (value) {
        'present' => AttendanceStatus.present,
        'absent' => AttendanceStatus.absent,
        'pending_review' => AttendanceStatus.pendingReview,
        'excused' => AttendanceStatus.excused,
        _ => throw FormatException('Unknown attendance status: $value'),
      };

  String get label => switch (this) {
        AttendanceStatus.present => 'Present',
        AttendanceStatus.absent => 'Absent',
        AttendanceStatus.pendingReview => 'Pending review',
        AttendanceStatus.excused => 'Excused',
      };
}

enum SessionStatus {
  scheduled,
  open,
  closed,
  cancelled;

  static SessionStatus fromApi(String value) => SessionStatus.values.firstWhere(
        (s) => s.name == value,
        orElse: () => throw FormatException('Unknown session status: $value'),
      );

  String get label => switch (this) {
        SessionStatus.scheduled => 'Scheduled',
        SessionStatus.open => 'Live',
        SessionStatus.closed => 'Closed',
        SessionStatus.cancelled => 'Cancelled',
      };
}
