// The offline demo data behaves like the real server for the main flows.
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_attendance/core/network/api_exception.dart';
import 'package:smart_attendance/features/admin/data/mock_management_repository.dart';
import 'package:smart_attendance/models/user.dart';

void main() {
  test('demo college has all three roles', () async {
    final repo = MockManagementRepository();
    for (final role in UserRole.values) {
      expect((await repo.users(role: role)).items, isNotEmpty, reason: role.name);
    }
    expect((await repo.facultyClasses()), isNotEmpty);
    expect((await repo.studentProfile()).sectionLabel, 'SE Comp A');
  });

  test('create student returns a temporary password and lists them', () async {
    final repo = MockManagementRepository();
    final created = await repo.createUser(UserRole.student, {
      'email': 'New@Demo.edu', 'full_name': 'New Student', 'roll_number': 'x-1',
      'department_id': 'd1', 'course_id': 'c1', 'admission_year': 2026, 'section_id': 'sA',
    });
    expect(created.temporaryPassword.length, greaterThanOrEqualTo(8));
    expect(created.user.mustChangePassword, isTrue);
    expect(created.user.student!.sectionLabel, 'SE Comp A');
    expect((await repo.users(query: 'new student')).total, 1);
  });

  test('import is all-or-nothing', () async {
    final repo = MockManagementRepository();
    final base = {'department_id': 'd1', 'course_id': 'c1', 'admission_year': 2026};
    final bad = await repo.importStudents(
        {...base, 'csv_text': 'full_name,email,roll_number\nA B,ab@demo.edu,R1\nC D,not-email,R2'});
    expect(bad.created, isEmpty);
    expect(bad.errors.single.$1, 3);
    final good = await repo.importStudents(
        {...base, 'csv_text': 'full_name,email,roll_number\nA B,ab@demo.edu,R1\nC D,cd@demo.edu,R2'});
    expect(good.created, hasLength(2));
  });

  test('duplicate assignment and in-use section are refused', () async {
    final repo = MockManagementRepository();
    final a = (await repo.assignments(sectionId: 'sA')).first;
    expect(() => repo.addAssignment(a.facultyId, a.subjectId, 'sA'), throwsA(isA<ApiException>()));
    expect(() => repo.deleteSection('sA'), throwsA(isA<ApiException>()));
  });
}
