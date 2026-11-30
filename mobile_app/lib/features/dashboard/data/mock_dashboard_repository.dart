import '../../../core/utils/formatters.dart';
import '../../../models/attendance_status.dart';
import '../../../models/dashboard.dart';
import 'dashboard_repository.dart';

/// DEMO MODE ONLY. Realistic sample numbers so every dashboard state can be
/// seen before the backend exists. Never mixed with real data: this class is
/// only used when the app is built with `USE_MOCK_API=true`.
class MockDashboardRepository implements DashboardRepository {
  static const _min = 75.0;

  Future<void> _delay() =>
      Future<void>.delayed(const Duration(milliseconds: 400));

  DateTime _at(int daysAgo, int hour, [int minute = 0]) {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day - daysAgo, hour, minute);
  }

  SubjectAttendance _subject(String id, String code, String name, int present,
          int conducted) =>
      SubjectAttendance(
        subjectId: id,
        code: code,
        name: name,
        conducted: conducted,
        present: present,
        percent: percentOf(present, conducted),
      );

  @override
  Future<StudentDashboard> student() async {
    await _delay();
    final subjects = [
      _subject('s1', 'CS301', 'Data Structures', 26, 28),
      _subject('s2', 'CS302', 'Database Management Systems', 21, 26),
      _subject('s3', 'CS303', 'Operating Systems', 15, 24),
      _subject('s4', 'CS304', 'Computer Networks', 20, 22),
      _subject('s5', 'MA301', 'Engineering Mathematics III', 18, 25),
    ];
    final conducted = subjects.fold<int>(0, (a, s) => a + s.conducted);
    final present = subjects.fold<int>(0, (a, s) => a + s.present);
    const pending = 1;
    return StudentDashboard(
      overallPercent: percentOf(present, conducted),
      conducted: conducted,
      present: present,
      absent: conducted - present - pending,
      pendingReview: pending,
      minPercent: _min,
      subjects: subjects,
      recent: [
        RecentAttendance(
            sessionId: 'r1',
            subjectName: 'Data Structures',
            startsAt: _at(0, 9),
            status: AttendanceStatus.present),
        RecentAttendance(
            sessionId: 'r2',
            subjectName: 'Operating Systems',
            startsAt: _at(1, 11, 15),
            status: AttendanceStatus.pendingReview),
        RecentAttendance(
            sessionId: 'r3',
            subjectName: 'Computer Networks',
            startsAt: _at(1, 9),
            status: AttendanceStatus.present),
        RecentAttendance(
            sessionId: 'r4',
            subjectName: 'Engineering Mathematics III',
            startsAt: _at(2, 14),
            status: AttendanceStatus.absent),
      ],
    );
  }

  SessionSummary _session(String id, String code, String name, String section,
          DateTime start, SessionStatus status, int present, int total) =>
      SessionSummary(
        id: id,
        subjectCode: code,
        subjectName: name,
        sectionLabel: section,
        startsAt: start,
        endsAt: start.add(const Duration(hours: 1)),
        status: status,
        presentCount: present,
        totalStudents: total,
      );

  @override
  Future<FacultyDashboard> faculty() async {
    await _delay();
    return FacultyDashboard(
      assignedSubjects: 2,
      assignedSections: 3,
      totalStudents: 182,
      averagePercent: 78.4,
      minPercent: _min,
      todaySessions: [
        _session('t1', 'CS301', 'Data Structures', 'SE Comp A', _at(0, 9),
            SessionStatus.closed, 58, 62),
        _session('t2', 'CS301', 'Data Structures', 'SE Comp B', _at(0, 11, 15),
            SessionStatus.open, 31, 60),
        _session('t3', 'CS302', 'Database Management Systems', 'TE Comp A',
            _at(0, 14), SessionStatus.scheduled, 0, 60),
      ],
      recentSessions: [
        _session('p1', 'CS302', 'Database Management Systems', 'TE Comp A',
            _at(1, 14), SessionStatus.closed, 49, 60),
        _session('p2', 'CS301', 'Data Structures', 'SE Comp B', _at(1, 11, 15),
            SessionStatus.closed, 52, 60),
        _session('p3', 'CS301', 'Data Structures', 'SE Comp A', _at(2, 9),
            SessionStatus.cancelled, 0, 62),
      ],
    );
  }

  @override
  Future<AdminDashboard> admin() async {
    await _delay();
    final now = DateTime.now();
    const trend = [84.1, 82.7, 79.9, 80.6, 78.2, 81.2];
    return AdminDashboard(
      totalStudents: 1240,
      totalFaculty: 86,
      totalDepartments: 6,
      totalClasses: 32,
      todaySessions: 41,
      todayPresent: 1012,
      todayAbsent: 168,
      averagePercent: 81.2,
      minPercent: _min,
      monthlyTrend: [
        for (var i = 0; i < trend.length; i++)
          MonthPoint(
            month: DateTime(now.year, now.month - (trend.length - 1 - i)),
            percent: trend[i],
          ),
      ],
    );
  }
}
