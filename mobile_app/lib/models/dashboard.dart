import 'attendance_status.dart';

double? _percent(Object? v) => (v as num?)?.toDouble();

List<T> _list<T>(Object? v, T Function(Map<String, dynamic>) parse) =>
    (v as List<dynamic>? ?? const [])
        .map((e) => parse(e as Map<String, dynamic>))
        .toList();

// ---------------------------------------------------------------- Student --

class SubjectAttendance {
  const SubjectAttendance({
    required this.subjectId,
    required this.code,
    required this.name,
    required this.conducted,
    required this.present,
    required this.percent,
  });

  final String subjectId;
  final String code;
  final String name;
  final int conducted;
  final int present;

  /// Null when no class of this subject has been conducted yet.
  final double? percent;

  factory SubjectAttendance.fromJson(Map<String, dynamic> j) =>
      SubjectAttendance(
        subjectId: j['subject_id'] as String,
        code: j['code'] as String,
        name: j['name'] as String,
        conducted: j['conducted'] as int,
        present: j['present'] as int,
        percent: _percent(j['percent']),
      );
}

class RecentAttendance {
  const RecentAttendance({
    required this.sessionId,
    required this.subjectName,
    required this.startsAt,
    required this.status,
  });

  final String sessionId;
  final String subjectName;
  final DateTime startsAt;
  final AttendanceStatus status;

  factory RecentAttendance.fromJson(Map<String, dynamic> j) => RecentAttendance(
        sessionId: j['session_id'] as String,
        subjectName: j['subject_name'] as String,
        startsAt: DateTime.parse(j['starts_at'] as String),
        status: AttendanceStatus.fromApi(j['status'] as String),
      );
}

class StudentDashboard {
  const StudentDashboard({
    required this.overallPercent,
    required this.conducted,
    required this.present,
    required this.absent,
    required this.pendingReview,
    required this.minPercent,
    required this.subjects,
    required this.recent,
  });

  final double? overallPercent;
  final int conducted;
  final int present;
  final int absent;
  final int pendingReview;
  final double minPercent;
  final List<SubjectAttendance> subjects;
  final List<RecentAttendance> recent;

  factory StudentDashboard.fromJson(Map<String, dynamic> j) => StudentDashboard(
        overallPercent: _percent(j['overall_percent']),
        conducted: j['conducted'] as int,
        present: j['present'] as int,
        absent: j['absent'] as int,
        pendingReview: j['pending_review'] as int,
        minPercent: (j['min_percent'] as num).toDouble(),
        subjects: _list(j['subjects'], SubjectAttendance.fromJson),
        recent: _list(j['recent'], RecentAttendance.fromJson),
      );
}

// ---------------------------------------------------------------- Faculty --

class SessionSummary {
  const SessionSummary({
    required this.id,
    required this.subjectCode,
    required this.subjectName,
    required this.sectionLabel,
    required this.startsAt,
    required this.endsAt,
    required this.status,
    required this.presentCount,
    required this.totalStudents,
  });

  final String id;
  final String subjectCode;
  final String subjectName;
  final String sectionLabel;
  final DateTime startsAt;
  final DateTime endsAt;
  final SessionStatus status;
  final int presentCount;
  final int totalStudents;

  factory SessionSummary.fromJson(Map<String, dynamic> j) => SessionSummary(
        id: j['id'] as String,
        subjectCode: j['subject_code'] as String,
        subjectName: j['subject_name'] as String,
        sectionLabel: j['section_label'] as String,
        startsAt: DateTime.parse(j['starts_at'] as String),
        endsAt: DateTime.parse(j['ends_at'] as String),
        status: SessionStatus.fromApi(j['status'] as String),
        presentCount: j['present_count'] as int,
        totalStudents: j['total_students'] as int,
      );
}

class FacultyDashboard {
  const FacultyDashboard({
    required this.assignedSubjects,
    required this.assignedSections,
    required this.totalStudents,
    required this.averagePercent,
    required this.minPercent,
    required this.todaySessions,
    required this.recentSessions,
  });

  final int assignedSubjects;
  final int assignedSections;
  final int totalStudents;
  final double? averagePercent;
  final double minPercent;
  final List<SessionSummary> todaySessions;
  final List<SessionSummary> recentSessions;

  factory FacultyDashboard.fromJson(Map<String, dynamic> j) => FacultyDashboard(
        assignedSubjects: j['assigned_subjects'] as int,
        assignedSections: j['assigned_sections'] as int,
        totalStudents: j['total_students'] as int,
        averagePercent: _percent(j['average_percent']),
        minPercent: (j['min_percent'] as num).toDouble(),
        todaySessions: _list(j['today_sessions'], SessionSummary.fromJson),
        recentSessions: _list(j['recent_sessions'], SessionSummary.fromJson),
      );
}

// ------------------------------------------------------------------ Admin --

class MonthPoint {
  const MonthPoint({required this.month, required this.percent});

  /// First day of the month.
  final DateTime month;
  final double? percent;

  /// `month` arrives as "YYYY-MM".
  factory MonthPoint.fromJson(Map<String, dynamic> j) {
    final parts = (j['month'] as String).split('-');
    return MonthPoint(
      month: DateTime(int.parse(parts[0]), int.parse(parts[1])),
      percent: _percent(j['percent']),
    );
  }
}

class AdminDashboard {
  const AdminDashboard({
    required this.totalStudents,
    required this.totalFaculty,
    required this.totalDepartments,
    required this.totalClasses,
    required this.todaySessions,
    required this.todayPresent,
    required this.todayAbsent,
    required this.averagePercent,
    required this.minPercent,
    required this.monthlyTrend,
  });

  final int totalStudents;
  final int totalFaculty;
  final int totalDepartments;
  final int totalClasses;
  final int todaySessions;
  final int todayPresent;
  final int todayAbsent;
  final double? averagePercent;
  final double minPercent;
  final List<MonthPoint> monthlyTrend;

  factory AdminDashboard.fromJson(Map<String, dynamic> j) => AdminDashboard(
        totalStudents: j['total_students'] as int,
        totalFaculty: j['total_faculty'] as int,
        totalDepartments: j['total_departments'] as int,
        totalClasses: j['total_classes'] as int,
        todaySessions: j['today_sessions'] as int,
        todayPresent: j['today_present'] as int,
        todayAbsent: j['today_absent'] as int,
        averagePercent: _percent(j['average_percent']),
        minPercent: (j['min_percent'] as num).toDouble(),
        monthlyTrend: _list(j['monthly_trend'], MonthPoint.fromJson),
      );
}
