import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/management.dart';
import '../../../models/user.dart';
import '../data/management_repository.dart';

// Lists used by several admin screens. After saving, screens call
// ref.invalidate(...) so every screen showing the list refreshes.

final departmentsProvider = FutureProvider.autoDispose<List<Department>>(
    (ref) => ref.watch(managementRepositoryProvider).departments(includeInactive: true));

final coursesProvider = FutureProvider.autoDispose.family<List<Course>, String?>(
    (ref, deptId) => ref.watch(managementRepositoryProvider).courses(departmentId: deptId, includeInactive: true));

final subjectsProvider = FutureProvider.autoDispose.family<List<Subject>, String>(
    (ref, courseId) => ref.watch(managementRepositoryProvider).subjects(courseId: courseId, includeInactive: true));

final classesProvider = FutureProvider.autoDispose.family<List<AcademicClass>, String>(
    (ref, courseId) => ref.watch(managementRepositoryProvider).classes(courseId: courseId, includeInactive: true));

final sectionsProvider = FutureProvider.autoDispose.family<List<SectionItem>, String>(
    (ref, classId) => ref.watch(managementRepositoryProvider).sections(classId: classId));

/// Every section in the college (for "move to section" pickers).
final allSectionsForCourseProvider = FutureProvider.autoDispose.family<List<SectionItem>, String>(
  (ref, courseId) async {
    final repo = ref.watch(managementRepositoryProvider);
    final classes = await repo.classes(courseId: courseId);
    final result = <SectionItem>[];
    for (final c in classes) {
      result.addAll(await repo.sections(classId: c.id));
    }
    return result;
  },
);

final sectionStudentsProvider = FutureProvider.autoDispose.family<List<SectionStudent>, String>(
    (ref, sectionId) => ref.watch(managementRepositoryProvider).sectionStudents(sectionId));

final sectionAssignmentsProvider = FutureProvider.autoDispose.family<List<Assignment>, String>(
    (ref, sectionId) => ref.watch(managementRepositoryProvider).assignments(sectionId: sectionId));

final userDetailProvider = FutureProvider.autoDispose.family<UserDetail, String>(
    (ref, id) => ref.watch(managementRepositoryProvider).user(id));

/// All active faculty (for the "assign teacher" picker).
final activeFacultyProvider = FutureProvider.autoDispose<List<UserListItem>>((ref) async {
  final repo = ref.watch(managementRepositoryProvider);
  final items = <UserListItem>[];
  var page = 1;
  while (true) {
    final p = await repo.users(role: UserRole.faculty, active: true, page: page);
    items.addAll(p.items);
    if (!p.hasMore) break;
    page++;
  }
  return items;
});
