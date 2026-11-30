// Contract test: the JSON files in test/fixtures were captured from the real
// FastAPI server (demo database). If the server's response shape changes,
// re-capture them and this test shows whether the app can still read them.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:smart_attendance/models/dashboard.dart';
import 'package:smart_attendance/models/user.dart';

Map<String, dynamic> _fixture(String name) =>
    jsonDecode(File('test/fixtures/$name.json').readAsStringSync())
        as Map<String, dynamic>;

void main() {
  test('GET /auth/me', () {
    final user = AppUser.fromJson(_fixture('me'));
    expect(user.role, UserRole.student);
    expect(user.fullName, isNotEmpty);
  });

  test('GET /student/dashboard', () {
    final d = StudentDashboard.fromJson(_fixture('student_dashboard'));
    expect(d.subjects, isNotEmpty);
    expect(d.recent, isNotEmpty);
    expect(d.conducted, d.present + d.absent + d.pendingReview);
  });

  test('GET /faculty/dashboard', () {
    final d = FacultyDashboard.fromJson(_fixture('faculty_dashboard'));
    expect(d.assignedSubjects, greaterThan(0));
    expect(d.recentSessions, isNotEmpty);
  });

  test('GET /admin/dashboard', () {
    final d = AdminDashboard.fromJson(_fixture('admin_dashboard'));
    expect(d.monthlyTrend, hasLength(6));
    expect(d.totalStudents, greaterThan(0));
  });
}
