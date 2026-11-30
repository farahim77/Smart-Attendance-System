import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/app_config.dart';
import '../../../core/network/api_client.dart';
import '../../../core/providers.dart';
import '../../../models/management.dart';
import '../../../models/user.dart';
import 'mock_management_repository.dart';

/// Phase 4 management APIs. In demo mode the in-memory
/// [MockManagementRepository] is used instead (nothing is saved).
class ManagementRepository {
  ManagementRepository(this._api);
  final ApiClient _api;

  List<T> _list<T>(Object? data, T Function(Json) parse) =>
      (data as List).map((e) => parse(e as Json)).toList();

  Map<String, dynamic> _q(Map<String, Object?> q) =>
      {for (final e in q.entries) if (e.value != null) e.key: '${e.value}'};

  // ------------------------------------------------------------ academics
  Future<List<Department>> departments({bool includeInactive = false}) async =>
      _list(await _api.get('/admin/departments', query: _q({'include_inactive': includeInactive})),
          Department.fromJson);
  Future<void> saveDepartment({String? id, required Json body}) => id == null
      ? _api.post('/admin/departments', data: body)
      : _api.put('/admin/departments/$id', data: body);

  Future<List<Course>> courses({String? departmentId, bool includeInactive = false}) async =>
      _list(
          await _api.get('/admin/courses',
              query: _q({'department_id': departmentId, 'include_inactive': includeInactive})),
          Course.fromJson);
  Future<void> saveCourse({String? id, required Json body}) => id == null
      ? _api.post('/admin/courses', data: body)
      : _api.put('/admin/courses/$id', data: body);

  Future<List<Subject>> subjects({String? courseId, bool includeInactive = false}) async =>
      _list(
          await _api.get('/admin/subjects',
              query: _q({'course_id': courseId, 'include_inactive': includeInactive})),
          Subject.fromJson);
  Future<void> saveSubject({String? id, required Json body}) => id == null
      ? _api.post('/admin/subjects', data: body)
      : _api.put('/admin/subjects/$id', data: body);

  Future<List<AcademicClass>> classes({String? courseId, bool includeInactive = false}) async =>
      _list(
          await _api.get('/admin/classes',
              query: _q({'course_id': courseId, 'include_inactive': includeInactive})),
          AcademicClass.fromJson);
  Future<void> saveClass({String? id, required Json body}) => id == null
      ? _api.post('/admin/classes', data: body)
      : _api.put('/admin/classes/$id', data: body);

  Future<List<SectionItem>> sections({String? classId}) async => _list(
      await _api.get('/admin/sections', query: _q({'class_id': classId})),
      SectionItem.fromJson);
  Future<void> saveSection({String? id, required Json body}) => id == null
      ? _api.post('/admin/sections', data: body)
      : _api.put('/admin/sections/$id', data: body);
  Future<void> deleteSection(String id) => _api.delete('/admin/sections/$id');
  Future<List<SectionStudent>> sectionStudents(String sectionId) async =>
      _list(await _api.get('/admin/sections/$sectionId/students'), SectionStudent.fromJson);

  // ------------------------------------------- assignments & enrollments
  Future<List<Assignment>> assignments({String? sectionId, String? facultyId}) async => _list(
      await _api.get('/admin/assignments',
          query: _q({'section_id': sectionId, 'faculty_id': facultyId})),
      Assignment.fromJson);
  Future<void> addAssignment(String facultyId, String subjectId, String sectionId) =>
      _api.post('/admin/assignments',
          data: {'faculty_id': facultyId, 'subject_id': subjectId, 'section_id': sectionId});
  Future<void> removeAssignment(String id) => _api.delete('/admin/assignments/$id');
  Future<void> enroll(String studentId, String sectionId) =>
      _api.post('/admin/enrollments', data: {'student_id': studentId, 'section_id': sectionId});
  Future<void> withdraw(String enrollmentId) => _api.delete('/admin/enrollments/$enrollmentId');

  // ---------------------------------------------------------------- users
  Future<PageResult<UserListItem>> users({
    UserRole? role,
    String? query,
    bool? active,
    String? sectionId,
    int page = 1,
  }) async =>
      PageResult.fromJson(
          await _api.get('/admin/users',
              query: _q({
                'role': role?.name,
                'q': (query?.trim().isEmpty ?? true) ? null : query!.trim(),
                'active': active,
                'section_id': sectionId,
                'page': page,
              })) as Json,
          UserListItem.fromJson);

  Future<UserDetail> user(String id) async =>
      UserDetail.fromJson(await _api.get('/admin/users/$id') as Json);

  Future<CreatedUser> createUser(UserRole role, Json body) async {
    final path = switch (role) {
      UserRole.student => '/admin/students',
      UserRole.faculty => '/admin/faculty',
      UserRole.admin => '/admin/admins',
    };
    return CreatedUser.fromJson(await _api.post(path, data: body) as Json);
  }

  Future<UserDetail> updateUser(String id, Json body) async =>
      UserDetail.fromJson(await _api.put('/admin/users/$id', data: body) as Json);
  Future<UserDetail> setActive(String id, bool active) async => UserDetail.fromJson(
      (active ? await _api.post('/admin/users/$id/activate') : await _api.delete('/admin/users/$id'))
          as Json);
  Future<String> resetPassword(String id) async =>
      ((await _api.post('/admin/users/$id/reset-password')) as Json)['temporary_password'] as String;
  Future<ImportResult> importStudents(Json body) async =>
      ImportResult.fromJson(await _api.post('/admin/students/import', data: body) as Json);

  // ---------------------------------------------------- settings & audit
  Future<Json> settings() async =>
      ((await _api.get('/admin/settings')) as Json)['values'] as Json;
  Future<Json> saveSettings(Json values) async =>
      ((await _api.put('/admin/settings', data: {'values': values})) as Json)['values'] as Json;
  Future<PageResult<AuditEntry>> auditLogs({String? action, int page = 1}) async =>
      PageResult.fromJson(
          await _api.get('/admin/audit-logs', query: _q({'action': action, 'page': page})) as Json,
          AuditEntry.fromJson);

  // ----------------------------------------------------- faculty/student
  Future<List<FacultyClass>> facultyClasses() async =>
      _list(await _api.get('/faculty/classes'), FacultyClass.fromJson);
  Future<List<SectionStudent>> facultySectionStudents(String sectionId, {String? subjectId}) async =>
      _list(
          await _api.get('/faculty/sections/$sectionId/students',
              query: _q({'subject_id': subjectId})),
          SectionStudent.fromJson);
  Future<StudentProfile> studentProfile() async =>
      StudentProfile.fromJson(await _api.get('/student/profile') as Json);
}

final managementRepositoryProvider = Provider<ManagementRepository>((ref) => AppConfig.useMockApi
    ? MockManagementRepository()
    : ManagementRepository(ref.watch(apiClientProvider)));
