import 'package:flutter_test/flutter_test.dart';
import 'package:smart_attendance/models/attendance_status.dart';
import 'package:smart_attendance/models/dashboard.dart';
import 'package:smart_attendance/models/user.dart';

void main() {
  test('AppUser parses the server response', () {
    final user = AppUser.fromJson({
      'id': 'abc',
      'email': 'student@college.edu',
      'full_name': 'Aarav  Patel',
      'role': 'student',
      'must_change_password': true,
    });
    expect(user.role, UserRole.student);
    expect(user.mustChangePassword, isTrue);
    expect(user.firstName, 'Aarav');
    expect(user.initials, 'AP');
  });

  test('an unknown role is rejected, never defaulted', () {
    expect(
      () => AppUser.fromJson({
        'id': 'x',
        'email': 'x@college.edu',
        'full_name': 'X',
        'role': 'superuser',
      }),
      throwsFormatException,
    );
  });

  test('StudentDashboard parses, including a brand-new student', () {
    final d = StudentDashboard.fromJson({
      'overall_percent': null,
      'conducted': 0,
      'present': 0,
      'absent': 0,
      'pending_review': 0,
      'min_percent': 75,
      'subjects': [
        {
          'subject_id': 's1',
          'code': 'CS301',
          'name': 'Data Structures',
          'conducted': 0,
          'present': 0,
          'percent': null,
        },
      ],
      'recent': [
        {
          'session_id': 'r1',
          'subject_name': 'Data Structures',
          'starts_at': '2026-11-30T03:30:00Z',
          'status': 'pending_review',
        },
      ],
    });
    expect(d.overallPercent, isNull);
    expect(d.minPercent, 75.0);
    expect(d.subjects.single.percent, isNull);
    expect(d.recent.single.status, AttendanceStatus.pendingReview);
  });

  test('MonthPoint parses "YYYY-MM"', () {
    final p = MonthPoint.fromJson({'month': '2026-11', 'percent': 81.2});
    expect(p.month, DateTime(2026, 11));
    expect(p.percent, 81.2);
  });

  test('SessionSummary parses status', () {
    final s = SessionSummary.fromJson({
      'id': 'x',
      'subject_code': 'CS301',
      'subject_name': 'Data Structures',
      'section_label': 'SE Comp A',
      'starts_at': '2026-11-30T03:30:00Z',
      'ends_at': '2026-11-30T04:30:00Z',
      'status': 'open',
      'present_count': 31,
      'total_students': 60,
    });
    expect(s.status, SessionStatus.open);
    expect(s.status.label, 'Live');
  });
}
