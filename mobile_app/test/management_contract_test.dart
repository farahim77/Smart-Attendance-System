// Contract test for Phase 4: JSON in test/fixtures was captured from the
// real FastAPI server (demo database). Proves the app can read every
// management response the server sends.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:smart_attendance/models/management.dart';
import 'package:smart_attendance/models/user.dart';

dynamic _f(String name) => jsonDecode(File('test/fixtures/$name.json').readAsStringSync());
List<T> _list<T>(String name, T Function(Json) parse) =>
    (_f(name) as List).map((e) => parse(e as Json)).toList();

void main() {
  test('academic structure lists', () {
    expect(_list('departments', Department.fromJson), isNotEmpty);
    expect(_list('courses', Course.fromJson).first.totalSemesters, greaterThan(0));
    expect(_list('classes', AcademicClass.fromJson).first.academicYear, matches(r'^\d{4}-\d{2}$'));
    expect(_list('subjects', Subject.fromJson), isNotEmpty);
    final sections = _list('sections', SectionItem.fromJson);
    expect(sections.first.label, contains(sections.first.name));
  });

  test('users page + details', () {
    final page = PageResult.fromJson(_f('users_page') as Json, UserListItem.fromJson);
    expect(page.items, isNotEmpty);
    expect(page.items.first.role, UserRole.student);
    expect(page.items.first.profileId, isNotNull);
    expect(page.hasMore, page.total > page.items.length);

    final student = UserDetail.fromJson(_f('user_detail') as Json);
    expect(student.student, isNotNull);
    final faculty = UserDetail.fromJson(_f('faculty_detail') as Json);
    expect(faculty.faculty!.activeAssignments, greaterThan(0));
  });

  test('assignments, rosters, settings, audit', () {
    expect(_list('assignments', Assignment.fromJson), isNotEmpty);
    expect(_list('section_students', SectionStudent.fromJson).first.percent, isNull);
    final roster = _list('faculty_roster', SectionStudent.fromJson);
    expect(roster.first.percent, isNotNull);
    expect((_f('settings') as Json)['values']['min_attendance_percent'], 75);
    final audit = PageResult.fromJson(_f('audit_logs') as Json, AuditEntry.fromJson);
    expect(audit.items, isNotEmpty);
  });

  test('faculty classes + student profile', () {
    expect(_list('faculty_classes', FacultyClass.fromJson).first.studentCount, greaterThan(0));
    final p = StudentProfile.fromJson(_f('student_profile') as Json);
    expect(p.sectionLabel, isNotNull);
  });
}
