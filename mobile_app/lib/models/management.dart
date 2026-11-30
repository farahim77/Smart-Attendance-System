// Data classes for the Phase 4 management APIs (see docs/API_DOCUMENTATION.md).
import 'user.dart';

typedef Json = Map<String, dynamic>;

double? _d(Object? v) => (v as num?)?.toDouble();
DateTime? _dt(Object? v) => v == null ? null : DateTime.parse(v as String);

class PageResult<T> {
  const PageResult(this.items, this.total, this.page, this.pageSize);

  final List<T> items;
  final int total;
  final int page;
  final int pageSize;

  bool get hasMore => page * pageSize < total;

  factory PageResult.fromJson(Json j, T Function(Json) parse) => PageResult(
        (j['items'] as List).map((e) => parse(e as Json)).toList(),
        j['total'] as int,
        j['page'] as int,
        j['page_size'] as int,
      );
}

class Department {
  const Department(this.id, this.code, this.name, this.isActive);
  final String id, code, name;
  final bool isActive;
  factory Department.fromJson(Json j) =>
      Department(j['id'], j['code'], j['name'], j['is_active']);
}

class Course {
  const Course(this.id, this.departmentId, this.code, this.name,
      this.durationYears, this.totalSemesters, this.isActive);
  final String id, departmentId, code, name;
  final int durationYears, totalSemesters;
  final bool isActive;
  factory Course.fromJson(Json j) => Course(j['id'], j['department_id'],
      j['code'], j['name'], j['duration_years'], j['total_semesters'], j['is_active']);
}

class Subject {
  const Subject(this.id, this.courseId, this.code, this.name, this.semester,
      this.credits, this.isActive);
  final String id, courseId, code, name;
  final int semester;
  final int? credits;
  final bool isActive;
  factory Subject.fromJson(Json j) => Subject(j['id'], j['course_id'],
      j['code'], j['name'], j['semester'], j['credits'], j['is_active']);
}

class AcademicClass {
  const AcademicClass(this.id, this.courseId, this.academicYear, this.semester,
      this.name, this.isActive);
  final String id, courseId, academicYear, name;
  final int semester;
  final bool isActive;
  factory AcademicClass.fromJson(Json j) => AcademicClass(j['id'],
      j['course_id'], j['academic_year'], j['semester'], j['name'], j['is_active']);
}

class SectionItem {
  const SectionItem(this.id, this.classId, this.name, this.label, this.room,
      this.studentCount);
  final String id, classId, name, label;
  final String? room;
  final int studentCount;
  factory SectionItem.fromJson(Json j) => SectionItem(j['id'], j['class_id'],
      j['name'], j['label'], j['room'], j['student_count']);
}

class Assignment {
  const Assignment(this.id, this.facultyId, this.facultyName, this.subjectId,
      this.subjectCode, this.subjectName, this.sectionId, this.sectionLabel);
  final String id, facultyId, facultyName, subjectId, subjectCode, subjectName,
      sectionId, sectionLabel;
  factory Assignment.fromJson(Json j) => Assignment(
      j['id'],
      j['faculty_id'],
      j['faculty_name'],
      j['subject_id'],
      j['subject_code'],
      j['subject_name'],
      j['section_id'],
      j['section_label']);
}

class SectionStudent {
  const SectionStudent(this.studentId, this.userId, this.enrollmentId,
      this.fullName, this.email, this.rollNumber, this.isActive,
      this.conducted, this.present, this.percent);
  final String studentId, userId, enrollmentId, fullName, email, rollNumber;
  final bool isActive;
  final int? conducted, present;
  final double? percent;
  factory SectionStudent.fromJson(Json j) => SectionStudent(
      j['student_id'],
      j['user_id'],
      j['enrollment_id'],
      j['full_name'],
      j['email'],
      j['roll_number'],
      j['is_active'],
      j['conducted'],
      j['present'],
      _d(j['percent']));
}

class UserListItem {
  const UserListItem(this.id, this.email, this.fullName, this.role,
      this.isActive, this.mustChangePassword, this.identifier, this.subtitle,
      this.profileId);
  final String id, email, fullName;
  final UserRole role;
  final bool isActive, mustChangePassword;

  /// Student id or faculty id (needed for enrollments / assignments).
  final String? identifier, subtitle, profileId;
  factory UserListItem.fromJson(Json j) => UserListItem(
      j['id'],
      j['email'],
      j['full_name'],
      UserRole.fromApi(j['role']),
      j['is_active'],
      j['must_change_password'],
      j['identifier'],
      j['subtitle'],
      j['profile_id']);
}

class StudentInfo {
  const StudentInfo(this.studentId, this.rollNumber, this.enrollmentNumber,
      this.departmentId, this.departmentName, this.courseId, this.courseName,
      this.admissionYear, this.enrollmentId, this.sectionId, this.sectionLabel);
  final String studentId, rollNumber, departmentId, departmentName, courseId,
      courseName;
  final String? enrollmentNumber, enrollmentId, sectionId, sectionLabel;
  final int admissionYear;
  factory StudentInfo.fromJson(Json j) => StudentInfo(
      j['student_id'],
      j['roll_number'],
      j['enrollment_number'],
      j['department_id'],
      j['department_name'],
      j['course_id'],
      j['course_name'],
      j['admission_year'],
      j['enrollment_id'],
      j['section_id'],
      j['section_label']);
}

class FacultyInfo {
  const FacultyInfo(this.facultyId, this.employeeCode, this.departmentId,
      this.departmentName, this.designation, this.activeAssignments);
  final String facultyId, employeeCode, departmentId, departmentName;
  final String? designation;
  final int activeAssignments;
  factory FacultyInfo.fromJson(Json j) => FacultyInfo(
      j['faculty_id'],
      j['employee_code'],
      j['department_id'],
      j['department_name'],
      j['designation'],
      j['active_assignments']);
}

class UserDetail {
  const UserDetail(this.id, this.email, this.fullName, this.phone, this.role,
      this.isActive, this.mustChangePassword, this.lastLoginAt, this.student,
      this.faculty);
  final String id, email, fullName;
  final String? phone;
  final UserRole role;
  final bool isActive, mustChangePassword;
  final DateTime? lastLoginAt;
  final StudentInfo? student;
  final FacultyInfo? faculty;
  factory UserDetail.fromJson(Json j) => UserDetail(
      j['id'],
      j['email'],
      j['full_name'],
      j['phone'],
      UserRole.fromApi(j['role']),
      j['is_active'],
      j['must_change_password'],
      _dt(j['last_login_at']),
      j['student'] == null ? null : StudentInfo.fromJson(j['student']),
      j['faculty'] == null ? null : FacultyInfo.fromJson(j['faculty']));
}

class CreatedUser {
  const CreatedUser(this.user, this.temporaryPassword);
  final UserDetail user;
  final String temporaryPassword;
  factory CreatedUser.fromJson(Json j) =>
      CreatedUser(UserDetail.fromJson(j['user']), j['temporary_password']);
}

class ImportedStudent {
  const ImportedStudent(this.email, this.fullName, this.rollNumber, this.temporaryPassword);
  final String email, fullName, rollNumber, temporaryPassword;
}

class ImportResult {
  const ImportResult(this.created, this.errors);
  final List<ImportedStudent> created;
  final List<(int row, String message)> errors;
  factory ImportResult.fromJson(Json j) => ImportResult(
        [
          for (final c in j['created'] as List)
            ImportedStudent(c['email'], c['full_name'], c['roll_number'],
                c['temporary_password'])
        ],
        [for (final e in j['errors'] as List) (e['row'] as int, e['message'] as String)],
      );
}

class AuditEntry {
  const AuditEntry(this.id, this.createdAt, this.action, this.actorName,
      this.entityType, this.entityId, this.oldValues, this.newValues, this.ipAddress);
  final int id;
  final DateTime createdAt;
  final String action;
  final String? actorName, entityType, entityId, ipAddress;
  final Json? oldValues, newValues;
  factory AuditEntry.fromJson(Json j) => AuditEntry(
      j['id'],
      DateTime.parse(j['created_at']),
      j['action'],
      j['actor_name'],
      j['entity_type'],
      j['entity_id'],
      j['old_values'],
      j['new_values'],
      j['ip_address']);
}

class FacultyClass {
  const FacultyClass(this.assignmentId, this.subjectId, this.subjectCode,
      this.subjectName, this.sectionId, this.sectionLabel, this.studentCount);
  final String assignmentId, subjectId, subjectCode, subjectName, sectionId,
      sectionLabel;
  final int studentCount;
  factory FacultyClass.fromJson(Json j) => FacultyClass(
      j['assignment_id'],
      j['subject_id'],
      j['subject_code'],
      j['subject_name'],
      j['section_id'],
      j['section_label'],
      j['student_count']);
}

class StudentProfile {
  const StudentProfile(this.rollNumber, this.enrollmentNumber,
      this.departmentName, this.courseName, this.admissionYear,
      this.sectionLabel, this.academicYear, this.semester);
  final String rollNumber, departmentName, courseName;
  final String? enrollmentNumber, sectionLabel, academicYear;
  final int admissionYear;
  final int? semester;
  factory StudentProfile.fromJson(Json j) => StudentProfile(
      j['roll_number'],
      j['enrollment_number'],
      j['department_name'],
      j['course_name'],
      j['admission_year'],
      j['section_label'],
      j['academic_year'],
      j['semester']);
}
