import 'dart:math';

import '../../../core/network/api_exception.dart';
import '../../../core/utils/formatters.dart';
import '../../../models/management.dart';
import '../../../models/user.dart';
import 'management_repository.dart';

/// DEMO MODE ONLY (`USE_MOCK_API=true`): an in-memory college so every
/// management screen can be tried on a phone with no server. Changes last
/// until the app is closed. Accounts created here cannot sign in (demo
/// sign-in only knows the three built-in demo accounts).
class MockManagementRepository implements ManagementRepository {
  MockManagementRepository() {
    _seed();
  }

  final _rng = Random(7);
  int _n = 100;
  String _id(String p) => '$p-${_n++}';
  Future<void> _wait() => Future<void>.delayed(const Duration(milliseconds: 250));
  Never _fail(String code, String msg, [int status = 422]) =>
      throw ApiException(code, msg, statusCode: status);

  final _depts = <String, Department>{};
  final _courses = <String, Course>{};
  final _subjects = <String, Subject>{};
  final _classes = <String, AcademicClass>{};
  final _sections = <String, (String classId, String name, String? room)>{};
  final _users = <String, UserDetail>{};
  final _assign = <String, (String facultyId, String subjectId, String sectionId)>{};
  final _enrolled = <String, String>{}; // studentId -> sectionId
  final _audit = <AuditEntry>[];
  final _pct = <String, double?>{}; // studentId -> attendance %
  Json _settings = {
    'min_attendance_percent': 75,
    'qr_rotation_seconds': 10,
    'qr_grace_windows': 1,
    'default_session_minutes': 10,
    'attempt_ttl_seconds': 120,
    'face_required_default': true,
    'face_similarity_threshold': null,
    'face_max_retries': 3,
    'faculty_can_approve_face': false,
    'geofence_enabled': false,
    'count_excused': true,
  };

  // ------------------------------------------------------------- seed data
  void _seed() {
    _depts['d1'] = const Department('d1', 'COMP', 'Computer Engineering', true);
    _courses['c1'] = const Course('c1', 'd1', 'BTECH-CE', 'B.Tech Computer Engineering', 4, 8, true);
    _classes['k1'] = const AcademicClass('k1', 'c1', '2026-27', 3, 'SE Comp', true);
    _sections['sA'] = ('k1', 'A', 'Room 301');
    _sections['sB'] = ('k1', 'B', 'Room 302');
    const subj = [
      ('CS301', 'Data Structures'),
      ('CS302', 'Database Management Systems'),
      ('CS303', 'Operating Systems'),
      ('CS304', 'Computer Networks'),
    ];
    for (var i = 0; i < subj.length; i++) {
      _subjects['sub$i'] = Subject('sub$i', 'c1', subj[i].$1, subj[i].$2, 3, 4, true);
    }
    _addUser('u-admin', 'admin@demo.edu', 'Priya Sharma', UserRole.admin);
    _addFaculty('u-f1', 'faculty@demo.edu', 'Rahul Verma', 'f1', 'FAC001');
    _addFaculty('u-f2', 'faculty2@demo.edu', 'Sunita Kulkarni', 'f2', 'FAC002');
    for (final s in ['sA', 'sB']) {
      _assign[_id('a')] = ('f1', 'sub0', s);
      _assign[_id('a')] = ('f2', 'sub1', s);
      _assign[_id('a')] = ('f1', 'sub2', s);
      _assign[_id('a')] = ('f2', 'sub3', s);
    }
    const names = [
      'Aarav Patel', 'Diya Sharma', 'Vivaan Gupta', 'Ananya Iyer', 'Arjun Nair',
      'Ishita Reddy', 'Kabir Singh', 'Meera Joshi', 'Rohan Desai', 'Saanvi Kulkarni',
    ];
    const pcts = [80.0, 92.5, 88.0, 71.4, 95.0, 62.5, 84.0, 77.8, 69.0, 90.0];
    for (var i = 0; i < names.length; i++) {
      final email = i == 0 ? 'student@demo.edu' : 'student${i + 1}@demo.edu';
      final sid = 'st$i';
      _addStudent('u-s$i', email, names[i], sid, 'SE-${(i + 1).toString().padLeft(3, '0')}', 'c1', 'd1', 2025);
      _enrolled[sid] = i.isEven ? 'sA' : 'sB';
      _pct[sid] = pcts[i];
    }
    _log('settings.update', 'Priya Sharma', {'min_attendance_percent': 75});
  }

  void _addUser(String id, String email, String name, UserRole role) {
    _users[id] = UserDetail(id, email, name, null, role, true, false, DateTime.now(), null, null);
  }

  void _addFaculty(String id, String email, String name, String fid, String code) {
    _users[id] = UserDetail(id, email, name, null, UserRole.faculty, true, false, null, null,
        FacultyInfo(fid, code, 'd1', 'Computer Engineering', 'Assistant Professor', 0));
  }

  void _addStudent(String id, String email, String name, String sid, String roll, String courseId,
      String deptId, int year) {
    _users[id] = UserDetail(id, email, name, null, UserRole.student, true, false, null,
        StudentInfo(sid, roll, null, deptId, _depts[deptId]!.name, courseId, _courses[courseId]!.name,
            year, null, null, null),
        null);
  }

  void _log(String action, String? actor, [Json? values]) {
    _audit.insert(0, AuditEntry(_n++, DateTime.now(), action, actor ?? 'Priya Sharma', null, null, null, values, null));
  }

  String _label(String sectionId) {
    final s = _sections[sectionId]!;
    return '${_classes[s.$1]!.name} ${s.$2}';
  }

  SectionItem _section(String id) {
    final s = _sections[id]!;
    return SectionItem(id, s.$1, s.$2, _label(id), s.$3, _enrolled.values.where((v) => v == id).length);
  }

  UserDetail _fresh(UserDetail u) {
    final st = u.student;
    final fa = u.faculty;
    return UserDetail(
      u.id, u.email, u.fullName, u.phone, u.role, u.isActive, u.mustChangePassword, u.lastLoginAt,
      st == null
          ? null
          : StudentInfo(st.studentId, st.rollNumber, st.enrollmentNumber, st.departmentId, st.departmentName,
              st.courseId, st.courseName, st.admissionYear,
              _enrolled[st.studentId] == null ? null : 'enr-${st.studentId}',
              _enrolled[st.studentId], _enrolled[st.studentId] == null ? null : _label(_enrolled[st.studentId]!)),
      fa == null
          ? null
          : FacultyInfo(fa.facultyId, fa.employeeCode, fa.departmentId, fa.departmentName, fa.designation,
              _assign.values.where((a) => a.$1 == fa.facultyId).length),
    );
  }

  UserDetail _userByStudent(String sid) => _users.values.firstWhere((u) => u.student?.studentId == sid);
  UserDetail _userByFaculty(String fid) => _users.values.firstWhere((u) => u.faculty?.facultyId == fid);

  String _tempPassword() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnpqrstuvwxyz23456789';
    return List.generate(8, (_) => chars[_rng.nextInt(chars.length)]).join() + '${_rng.nextInt(90) + 10}';
  }

  // ------------------------------------------------------------ academics
  @override
  Future<List<Department>> departments({bool includeInactive = false}) async {
    await _wait();
    return _depts.values.where((d) => includeInactive || d.isActive).toList();
  }

  @override
  Future<void> saveDepartment({String? id, required Json body}) async {
    await _wait();
    final old = id == null ? null : _depts[id];
    final code = (body['code'] ?? old?.code).toString().toUpperCase();
    if (_depts.values.any((d) => d.id != id && d.code == code)) {
      _fail('conflict', 'A department with that code or name already exists.', 409);
    }
    final nid = id ?? _id('d');
    _depts[nid] = Department(nid, code, body['name'] ?? old!.name, body['is_active'] ?? old?.isActive ?? true);
    _log(id == null ? 'department.create' : 'department.update', null, body);
  }

  @override
  Future<List<Course>> courses({String? departmentId, bool includeInactive = false}) async {
    await _wait();
    return _courses.values
        .where((c) => (departmentId == null || c.departmentId == departmentId) && (includeInactive || c.isActive))
        .toList();
  }

  @override
  Future<void> saveCourse({String? id, required Json body}) async {
    await _wait();
    final o = id == null ? null : _courses[id];
    final nid = id ?? _id('c');
    _courses[nid] = Course(nid, body['department_id'] ?? o!.departmentId,
        (body['code'] ?? o!.code).toString().toUpperCase(), body['name'] ?? o!.name,
        body['duration_years'] ?? o!.durationYears, body['total_semesters'] ?? o!.totalSemesters,
        body['is_active'] ?? o?.isActive ?? true);
    _log(id == null ? 'course.create' : 'course.update', null, body);
  }

  @override
  Future<List<Subject>> subjects({String? courseId, bool includeInactive = false}) async {
    await _wait();
    return _subjects.values
        .where((s) => (courseId == null || s.courseId == courseId) && (includeInactive || s.isActive))
        .toList();
  }

  @override
  Future<void> saveSubject({String? id, required Json body}) async {
    await _wait();
    final o = id == null ? null : _subjects[id];
    final nid = id ?? _id('sub');
    final courseId = body['course_id'] ?? o!.courseId;
    final code = (body['code'] ?? o!.code).toString().toUpperCase();
    if (_subjects.values.any((s) => s.id != nid && s.courseId == courseId && s.code == code)) {
      _fail('conflict', 'This course already has a subject with that code.', 409);
    }
    _subjects[nid] = Subject(nid, courseId, code, body['name'] ?? o!.name, body['semester'] ?? o!.semester,
        body.containsKey('credits') ? body['credits'] : o?.credits, body['is_active'] ?? o?.isActive ?? true);
    _log(id == null ? 'subject.create' : 'subject.update', null, body);
  }

  @override
  Future<List<AcademicClass>> classes({String? courseId, bool includeInactive = false}) async {
    await _wait();
    return _classes.values
        .where((c) => (courseId == null || c.courseId == courseId) && (includeInactive || c.isActive))
        .toList();
  }

  @override
  Future<void> saveClass({String? id, required Json body}) async {
    await _wait();
    final o = id == null ? null : _classes[id];
    final year = (body['academic_year'] ?? o!.academicYear).toString();
    if (!RegExp(r'^\d{4}-\d{2}$').hasMatch(year)) {
      _fail('validation_error', 'academic_year: use the format 2026-27');
    }
    final nid = id ?? _id('k');
    _classes[nid] = AcademicClass(nid, body['course_id'] ?? o!.courseId, year, body['semester'] ?? o!.semester,
        body['name'] ?? o!.name, body['is_active'] ?? o?.isActive ?? true);
    _log(id == null ? 'class.create' : 'class.update', null, body);
  }

  @override
  Future<List<SectionItem>> sections({String? classId}) async {
    await _wait();
    return [
      for (final id in _sections.keys)
        if (classId == null || _sections[id]!.$1 == classId) _section(id)
    ];
  }

  @override
  Future<void> saveSection({String? id, required Json body}) async {
    await _wait();
    final o = id == null ? null : _sections[id];
    final classId = body['class_id'] ?? o!.$1;
    final name = (body['name'] ?? o!.$2).toString().toUpperCase();
    if (_sections.entries.any((e) => e.key != id && e.value.$1 == classId && e.value.$2 == name)) {
      _fail('conflict', 'This class already has a section with that name.', 409);
    }
    _sections[id ?? _id('s')] = (classId, name, body.containsKey('room') ? body['room'] : o?.$3);
    _log(id == null ? 'section.create' : 'section.update', null, body);
  }

  @override
  Future<void> deleteSection(String id) async {
    await _wait();
    if (_enrolled.containsValue(id) || _assign.values.any((a) => a.$3 == id)) {
      _fail('conflict', "This section has students, assignments or attendance, so it can't be deleted.", 409);
    }
    _sections.remove(id);
    _log('section.delete', null);
  }

  @override
  Future<List<SectionStudent>> sectionStudents(String sectionId) async {
    await _wait();
    return [
      for (final e in _enrolled.entries.where((e) => e.value == sectionId))
        () {
          final u = _userByStudent(e.key);
          return SectionStudent(e.key, u.id, 'enr-${e.key}', u.fullName, u.email, u.student!.rollNumber,
              u.isActive, null, null, null);
        }(),
    ]..sort((a, b) => a.rollNumber.compareTo(b.rollNumber));
  }

  // ------------------------------------------- assignments & enrollments
  @override
  Future<List<Assignment>> assignments({String? sectionId, String? facultyId}) async {
    await _wait();
    return [
      for (final e in _assign.entries)
        if ((sectionId == null || e.value.$3 == sectionId) && (facultyId == null || e.value.$1 == facultyId))
          Assignment(e.key, e.value.$1, _userByFaculty(e.value.$1).fullName, e.value.$2,
              _subjects[e.value.$2]!.code, _subjects[e.value.$2]!.name, e.value.$3, _label(e.value.$3)),
    ]..sort((a, b) => a.subjectCode.compareTo(b.subjectCode));
  }

  @override
  Future<void> addAssignment(String facultyId, String subjectId, String sectionId) async {
    await _wait();
    if (_assign.values.contains((facultyId, subjectId, sectionId))) {
      _fail('conflict', 'This faculty member already teaches that subject to this section.', 409);
    }
    _assign[_id('a')] = (facultyId, subjectId, sectionId);
    _log('assignment.create', null);
  }

  @override
  Future<void> removeAssignment(String id) async {
    await _wait();
    _assign.remove(id);
    _log('assignment.remove', null);
  }

  @override
  Future<void> enroll(String studentId, String sectionId) async {
    await _wait();
    if (_enrolled[studentId] == sectionId) _fail('conflict', 'The student is already in this section.', 409);
    _enrolled[studentId] = sectionId;
    _log('enrollment.create', null, {'section': _label(sectionId)});
  }

  @override
  Future<void> withdraw(String enrollmentId) async {
    await _wait();
    _enrolled.remove(enrollmentId.replaceFirst('enr-', ''));
    _log('enrollment.withdraw', null);
  }

  // ---------------------------------------------------------------- users
  @override
  Future<PageResult<UserListItem>> users(
      {UserRole? role, String? query, bool? active, String? sectionId, int page = 1}) async {
    await _wait();
    final q = query?.trim().toLowerCase() ?? '';
    final all = _users.values.map(_fresh).where((u) {
      if (role != null && u.role != role) return false;
      if (active != null && u.isActive != active) return false;
      if (sectionId != null && u.student?.sectionId != sectionId) return false;
      if (q.isEmpty) return true;
      return [u.fullName, u.email, u.student?.rollNumber, u.faculty?.employeeCode]
          .any((v) => v != null && v.toLowerCase().contains(q));
    }).toList()
      ..sort((a, b) => a.fullName.compareTo(b.fullName));
    const size = 30;
    final slice = all.skip((page - 1) * size).take(size);
    return PageResult(
      [
        for (final u in slice)
          UserListItem(
            u.id, u.email, u.fullName, u.role, u.isActive, u.mustChangePassword,
            u.student?.rollNumber ?? u.faculty?.employeeCode,
            u.student != null ? (u.student!.sectionLabel ?? 'No section') : u.faculty?.departmentName,
            u.student?.studentId ?? u.faculty?.facultyId,
          )
      ],
      all.length,
      page,
      size,
    );
  }

  @override
  Future<UserDetail> user(String id) async {
    await _wait();
    final u = _users[id];
    if (u == null) _fail('not_found', 'User not found.', 404);
    return _fresh(u);
  }

  @override
  Future<CreatedUser> createUser(UserRole role, Json body) async {
    await _wait();
    final email = (body['email'] as String).toLowerCase();
    if (_users.values.any((u) => u.email == email)) {
      _fail('conflict', 'That email, roll number or employee code is already in use.', 409);
    }
    final id = _id('u');
    switch (role) {
      case UserRole.admin:
        _addUser(id, email, body['full_name'], role);
      case UserRole.faculty:
        _addFaculty(id, email, body['full_name'], _id('f'), (body['employee_code'] as String).toUpperCase());
      case UserRole.student:
        final sid = _id('st');
        _addStudent(id, email, body['full_name'], sid, (body['roll_number'] as String).toUpperCase(),
            body['course_id'], body['department_id'], body['admission_year']);
        if (body['section_id'] != null) _enrolled[sid] = body['section_id'];
        _pct[sid] = null;
    }
    final u = _users[id]!;
    _users[id] = UserDetail(u.id, u.email, u.fullName, body['phone'], u.role, true, true, null, u.student, u.faculty);
    _log('user.create', null, {'email': email, 'role': role.name});
    return CreatedUser(_fresh(_users[id]!), _tempPassword());
  }

  @override
  Future<UserDetail> updateUser(String id, Json body) async {
    await _wait();
    final u = _users[id]!;
    final st = u.student;
    final fa = u.faculty;
    _users[id] = UserDetail(
      id, body['email'] ?? u.email, body['full_name'] ?? u.fullName, body['phone'], u.role, u.isActive,
      u.mustChangePassword, u.lastLoginAt,
      st == null
          ? null
          : StudentInfo(st.studentId, body['roll_number'] ?? st.rollNumber, body['enrollment_number'],
              st.departmentId, st.departmentName, st.courseId, st.courseName,
              body['admission_year'] ?? st.admissionYear, null, null, null),
      fa == null
          ? null
          : FacultyInfo(fa.facultyId, body['employee_code'] ?? fa.employeeCode, fa.departmentId,
              fa.departmentName, body['designation'], fa.activeAssignments),
    );
    _log('user.update', null, {'user': u.fullName});
    return _fresh(_users[id]!);
  }

  @override
  Future<UserDetail> setActive(String id, bool active) async {
    await _wait();
    if (id == 'u-admin' && !active) _fail('validation_error', "You can't deactivate your own account.");
    final u = _users[id]!;
    _users[id] = UserDetail(u.id, u.email, u.fullName, u.phone, u.role, active, u.mustChangePassword,
        u.lastLoginAt, u.student, u.faculty);
    _log(active ? 'user.activate' : 'user.deactivate', null, {'user': u.fullName});
    return _fresh(_users[id]!);
  }

  @override
  Future<String> resetPassword(String id) async {
    await _wait();
    final u = _users[id]!;
    _users[id] = UserDetail(u.id, u.email, u.fullName, u.phone, u.role, u.isActive, true, u.lastLoginAt,
        u.student, u.faculty);
    _log('user.password_reset_by_admin', null, {'user': u.fullName});
    return _tempPassword();
  }

  @override
  Future<ImportResult> importStudents(Json body) async {
    await _wait();
    final lines = (body['csv_text'] as String).trim().split(RegExp(r'\r?\n'));
    final header = lines.first.toLowerCase().split(',').map((h) => h.trim()).toList();
    final iName = header.indexOf('full_name'), iEmail = header.indexOf('email'), iRoll = header.indexOf('roll_number');
    if (iName < 0 || iEmail < 0 || iRoll < 0) {
      return const ImportResult([], [(1, 'Missing column(s). First line must be: full_name,email,roll_number')]);
    }
    final errors = <(int, String)>[];
    final rows = <(String, String, String)>[];
    final seen = <String>{};
    for (var i = 1; i < lines.length; i++) {
      final cells = lines[i].split(',').map((c) => c.trim()).toList();
      if (cells.every((c) => c.isEmpty)) continue;
      String at(int idx) => idx < cells.length ? cells[idx] : '';
      final name = at(iName), email = at(iEmail).toLowerCase(), roll = at(iRoll).toUpperCase();
      final problem = name.length < 2
          ? 'full_name is missing'
          : roll.isEmpty
              ? 'roll_number is missing'
              : validateEmail(email) != null
                  ? "'$email' is not a valid email"
                  : (!seen.add(email) || _users.values.any((u) => u.email == email))
                      ? 'email $email is already used'
                      : null;
      if (problem != null) {
        errors.add((i + 1, problem));
      } else {
        rows.add((name, email, roll));
      }
    }
    if (rows.isEmpty && errors.isEmpty) errors.add((2, 'The file has no student rows.'));
    if (errors.isNotEmpty) return ImportResult(const [], errors);
    final created = <ImportedStudent>[];
    for (final r in rows) {
      final c = await createUser(UserRole.student, {
        'email': r.$2, 'full_name': r.$1, 'roll_number': r.$3, 'course_id': body['course_id'],
        'department_id': body['department_id'], 'admission_year': body['admission_year'],
        'section_id': body['section_id'],
      });
      created.add(ImportedStudent(r.$2, r.$1, r.$3, c.temporaryPassword));
    }
    return ImportResult(created, const []);
  }

  // ---------------------------------------------------- settings & audit
  @override
  Future<Json> settings() async {
    await _wait();
    return Map.of(_settings);
  }

  @override
  Future<Json> saveSettings(Json values) async {
    await _wait();
    final min = values['min_attendance_percent'];
    if (min is num && (min < 1 || min > 100)) {
      _fail('validation_error', 'min_attendance_percent must be between 1 and 100.');
    }
    _settings = {..._settings, ...values};
    _log('settings.update', null, values);
    return Map.of(_settings);
  }

  @override
  Future<PageResult<AuditEntry>> auditLogs({String? action, int page = 1}) async {
    await _wait();
    final list = _audit.where((a) => action == null || a.action.startsWith(action)).toList();
    return PageResult(list.skip((page - 1) * 50).take(50).toList(), list.length, page, 50);
  }

  // ----------------------------------------------------- faculty/student
  @override
  Future<List<FacultyClass>> facultyClasses() async {
    await _wait();
    return [
      for (final e in _assign.entries.where((e) => e.value.$1 == 'f1'))
        FacultyClass(e.key, e.value.$2, _subjects[e.value.$2]!.code, _subjects[e.value.$2]!.name, e.value.$3,
            _label(e.value.$3), _enrolled.values.where((s) => s == e.value.$3).length),
    ];
  }

  @override
  Future<List<SectionStudent>> facultySectionStudents(String sectionId, {String? subjectId}) async {
    final base = await sectionStudents(sectionId);
    return [
      for (final s in base)
        () {
          final p = _pct[s.studentId];
          const conducted = 24;
          final present = p == null ? 0 : (p * conducted / 100).round();
          return SectionStudent(s.studentId, s.userId, s.enrollmentId, s.fullName, s.email, s.rollNumber,
              s.isActive, p == null ? 0 : conducted, present, p == null ? null : percentOf(present, conducted));
        }(),
    ];
  }

  @override
  Future<StudentProfile> studentProfile() async {
    await _wait();
    final u = _fresh(_users['u-s0']!);
    final st = u.student!;
    return StudentProfile(st.rollNumber, st.enrollmentNumber, st.departmentName, st.courseName,
        st.admissionYear, st.sectionLabel, '2026-27', 3);
  }
}
