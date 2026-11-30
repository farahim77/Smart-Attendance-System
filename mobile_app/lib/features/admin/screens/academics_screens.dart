import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/management_ui.dart';
import '../../../models/management.dart';
import '../../../models/user.dart';
import '../data/management_repository.dart';
import '../providers/management_providers.dart';
import 'user_screens.dart';

/// Reusable row: title, subtitle, "Inactive" tag, edit + (de)activate menu.
class EntityTile extends StatelessWidget {
  const EntityTile({
    super.key,
    required this.title,
    this.subtitle,
    this.active = true,
    this.onTap,
    this.onEdit,
    this.onToggleActive,
    this.onDelete,
    this.leading,
  });

  final String title;
  final String? subtitle;
  final bool active;
  final VoidCallback? onTap, onEdit, onToggleActive, onDelete;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hasMenu = onEdit != null || onToggleActive != null || onDelete != null;
    return Card(
      child: ListTile(
        leading: leading,
        title: Text(title, style: TextStyle(color: active ? null : scheme.outline)),
        subtitle: Text([if (subtitle != null) subtitle!, if (!active) 'Inactive'].join(' · ')),
        onTap: onTap,
        trailing: hasMenu
            ? PopupMenuButton<String>(
                onSelected: (v) => switch (v) {
                  'edit' => onEdit?.call(),
                  'toggle' => onToggleActive?.call(),
                  'delete' => onDelete?.call(),
                  _ => null,
                },
                itemBuilder: (_) => [
                  if (onEdit != null) const PopupMenuItem(value: 'edit', child: Text('Edit')),
                  if (onToggleActive != null)
                    PopupMenuItem(value: 'toggle', child: Text(active ? 'Deactivate' : 'Activate')),
                  if (onDelete != null) const PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              )
            : (onTap != null ? const Icon(Icons.chevron_right_rounded) : null),
      ),
    );
  }
}

// ============================================================ Departments ==

class AdminAcademicsScreen extends ConsumerWidget {
  const AdminAcademicsScreen({super.key});

  Future<void> _edit(BuildContext context, WidgetRef ref, [Department? d]) async {
    final repo = ref.read(managementRepositoryProvider);
    final saved = await showFieldsDialog(
      context,
      title: d == null ? 'New department' : 'Edit department',
      fields: [
        DialogField('code', 'Code', initial: d?.code ?? '', hint: 'e.g. COMP', upper: true),
        DialogField('name', 'Name', initial: d?.name ?? '', hint: 'e.g. Computer Engineering'),
      ],
      onSubmit: (v) => repo.saveDepartment(id: d?.id, body: v),
    );
    if (saved) ref.invalidate(departmentsProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(managementRepositoryProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Academic setup')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(context, ref),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Department'),
      ),
      body: RequiresServer(
        child: RefreshIndicator(
          onRefresh: () => ref.refresh(departmentsProvider.future),
          child: AsyncListView<Department>(
            value: ref.watch(departmentsProvider),
            onRetry: () => ref.invalidate(departmentsProvider),
            emptyIcon: Icons.account_balance_outlined,
            emptyTitle: 'No departments yet',
            emptyMessage: 'Start by adding a department, then its courses, classes and sections.',
            header: const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text('Department → Course → Class → Section'),
            ),
            itemBuilder: (context, d) => EntityTile(
              title: d.name,
              subtitle: d.code,
              active: d.isActive,
              onTap: () => Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => CoursesScreen(department: d))),
              onEdit: () => _edit(context, ref, d),
              onToggleActive: () async {
                if (await runGuarded(context,
                    () => repo.saveDepartment(id: d.id, body: {'is_active': !d.isActive}))) {
                  ref.invalidate(departmentsProvider);
                }
              },
            ),
          ),
        ),
      ),
    );
  }
}

// ================================================================ Courses ==

class CoursesScreen extends ConsumerWidget {
  const CoursesScreen({super.key, required this.department});
  final Department department;

  Future<void> _edit(BuildContext context, WidgetRef ref, [Course? c]) async {
    final repo = ref.read(managementRepositoryProvider);
    final saved = await showFieldsDialog(
      context,
      title: c == null ? 'New course' : 'Edit course',
      fields: [
        DialogField('code', 'Code', initial: c?.code ?? '', hint: 'e.g. BTECH-CE', upper: true),
        DialogField('name', 'Name', initial: c?.name ?? '', hint: 'e.g. B.Tech Computer Engineering'),
        DialogField('duration_years', 'Duration (years)',
            initial: '${c?.durationYears ?? 4}', number: true),
        DialogField('total_semesters', 'Total semesters',
            initial: '${c?.totalSemesters ?? 8}', number: true),
      ],
      onSubmit: (v) => repo.saveCourse(id: c?.id, body: {
        if (c == null) 'department_id': department.id,
        'code': v['code'],
        'name': v['name'],
        'duration_years': int.parse(v['duration_years']!),
        'total_semesters': int.parse(v['total_semesters']!),
      }),
    );
    if (saved) ref.invalidate(coursesProvider(department.id));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(managementRepositoryProvider);
    final provider = coursesProvider(department.id);
    return Scaffold(
      appBar: AppBar(title: Text(department.name)),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(context, ref),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Course'),
      ),
      body: AsyncListView<Course>(
        value: ref.watch(provider),
        onRetry: () => ref.invalidate(provider),
        emptyIcon: Icons.school_outlined,
        emptyTitle: 'No courses yet',
        emptyMessage: 'Add the courses this department offers.',
        itemBuilder: (context, c) => EntityTile(
          title: c.name,
          subtitle: '${c.code} · ${c.durationYears} years · ${c.totalSemesters} semesters',
          active: c.isActive,
          onTap: () =>
              Navigator.of(context).push(MaterialPageRoute(builder: (_) => CourseScreen(course: c))),
          onEdit: () => _edit(context, ref, c),
          onToggleActive: () async {
            if (await runGuarded(
                context, () => repo.saveCourse(id: c.id, body: {'is_active': !c.isActive}))) {
              ref.invalidate(provider);
            }
          },
        ),
      ),
    );
  }
}

// ======================================================= Course: classes ==

class CourseScreen extends ConsumerStatefulWidget {
  const CourseScreen({super.key, required this.course});
  final Course course;

  @override
  ConsumerState<CourseScreen> createState() => _CourseScreenState();
}

class _CourseScreenState extends ConsumerState<CourseScreen> with SingleTickerProviderStateMixin {
  late final _tabs = TabController(length: 2, vsync: this)..addListener(() => setState(() {}));

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Course get course => widget.course;

  Future<void> _editClass([AcademicClass? c]) async {
    final repo = ref.read(managementRepositoryProvider);
    final saved = await showFieldsDialog(
      context,
      title: c == null ? 'New class' : 'Edit class',
      fields: [
        DialogField('name', 'Name', initial: c?.name ?? '', hint: 'e.g. SE Comp'),
        DialogField('academic_year', 'Academic year',
            initial: c?.academicYear ?? '', hint: 'e.g. 2026-27'),
        DialogField('semester', 'Semester', initial: c == null ? '' : '${c.semester}', number: true),
      ],
      onSubmit: (v) => repo.saveClass(id: c?.id, body: {
        if (c == null) 'course_id': course.id,
        'name': v['name'],
        'academic_year': v['academic_year'],
        'semester': int.parse(v['semester']!),
      }),
    );
    if (saved) ref.invalidate(classesProvider(course.id));
  }

  Future<void> _editSubject([Subject? s]) async {
    final repo = ref.read(managementRepositoryProvider);
    final saved = await showFieldsDialog(
      context,
      title: s == null ? 'New subject' : 'Edit subject',
      fields: [
        DialogField('code', 'Code', initial: s?.code ?? '', hint: 'e.g. CS301', upper: true),
        DialogField('name', 'Name', initial: s?.name ?? '', hint: 'e.g. Data Structures'),
        DialogField('semester', 'Semester', initial: s == null ? '' : '${s.semester}', number: true),
        DialogField('credits', 'Credits (optional)',
            initial: s?.credits?.toString() ?? '', number: true, required: false),
      ],
      onSubmit: (v) => repo.saveSubject(id: s?.id, body: {
        if (s == null) 'course_id': course.id,
        'code': v['code'],
        'name': v['name'],
        'semester': int.parse(v['semester']!),
        'credits': v['credits']!.isEmpty ? null : int.parse(v['credits']!),
      }),
    );
    if (saved) ref.invalidate(subjectsProvider(course.id));
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.read(managementRepositoryProvider);
    final classes = classesProvider(course.id);
    final subjects = subjectsProvider(course.id);
    return Scaffold(
      appBar: AppBar(
        title: Text(course.name),
        bottom: TabBar(controller: _tabs, tabs: const [Tab(text: 'Classes'), Tab(text: 'Subjects')]),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _tabs.index == 0 ? _editClass() : _editSubject(),
        icon: const Icon(Icons.add_rounded),
        label: Text(_tabs.index == 0 ? 'Class' : 'Subject'),
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          AsyncListView<AcademicClass>(
            value: ref.watch(classes),
            onRetry: () => ref.invalidate(classes),
            emptyIcon: Icons.class_outlined,
            emptyTitle: 'No classes yet',
            emptyMessage: 'A class is one batch of this course in an academic year and semester.',
            itemBuilder: (context, c) => EntityTile(
              title: c.name,
              subtitle: '${c.academicYear} · Semester ${c.semester}',
              active: c.isActive,
              onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => ClassScreen(klass: c, course: course))),
              onEdit: () => _editClass(c),
              onToggleActive: () async {
                if (await runGuarded(
                    context, () => repo.saveClass(id: c.id, body: {'is_active': !c.isActive}))) {
                  ref.invalidate(classes);
                }
              },
            ),
          ),
          AsyncListView<Subject>(
            value: ref.watch(subjects),
            onRetry: () => ref.invalidate(subjects),
            emptyIcon: Icons.menu_book_outlined,
            emptyTitle: 'No subjects yet',
            emptyMessage: 'Add the subjects taught in this course.',
            itemBuilder: (context, s) => EntityTile(
              title: '${s.code} · ${s.name}',
              subtitle: 'Semester ${s.semester}${s.credits == null ? '' : ' · ${s.credits} credits'}',
              active: s.isActive,
              onEdit: () => _editSubject(s),
              onToggleActive: () async {
                if (await runGuarded(
                    context, () => repo.saveSubject(id: s.id, body: {'is_active': !s.isActive}))) {
                  ref.invalidate(subjects);
                }
              },
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================== Sections ==

class ClassScreen extends ConsumerWidget {
  const ClassScreen({super.key, required this.klass, required this.course});
  final AcademicClass klass;
  final Course course;

  Future<void> _edit(BuildContext context, WidgetRef ref, [SectionItem? s]) async {
    final repo = ref.read(managementRepositoryProvider);
    final saved = await showFieldsDialog(
      context,
      title: s == null ? 'New section' : 'Edit section',
      fields: [
        DialogField('name', 'Section name', initial: s?.name ?? '', hint: 'e.g. A', upper: true),
        DialogField('room', 'Room (optional)', initial: s?.room ?? '', required: false),
      ],
      onSubmit: (v) => repo.saveSection(id: s?.id, body: {
        if (s == null) 'class_id': klass.id,
        'name': v['name'],
        'room': v['room']!.isEmpty ? null : v['room'],
      }),
    );
    if (saved) ref.invalidate(sectionsProvider(klass.id));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(managementRepositoryProvider);
    final provider = sectionsProvider(klass.id);
    return Scaffold(
      appBar: AppBar(title: Text('${klass.name} · ${klass.academicYear}')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(context, ref),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Section'),
      ),
      body: AsyncListView<SectionItem>(
        value: ref.watch(provider),
        onRetry: () => ref.invalidate(provider),
        emptyIcon: Icons.groups_outlined,
        emptyTitle: 'No sections yet',
        emptyMessage: 'Add sections (A, B, …), then put students and teachers in them.',
        itemBuilder: (context, s) => EntityTile(
          title: s.label,
          subtitle: '${s.studentCount} students${s.room == null ? '' : ' · ${s.room}'}',
          onTap: () => Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => SectionScreen(section: s, course: course))),
          onEdit: () => _edit(context, ref, s),
          onDelete: () async {
            final ok = await confirmDialog(context,
                title: 'Delete ${s.label}?',
                message: 'Only possible while it has no students, teachers or attendance.',
                confirmLabel: 'Delete',
                destructive: true);
            if (ok && context.mounted &&
                await runGuarded(context, () => repo.deleteSection(s.id), success: 'Section deleted')) {
              ref.invalidate(provider);
            }
          },
        ),
      ),
    );
  }
}

class SectionScreen extends ConsumerStatefulWidget {
  const SectionScreen({super.key, required this.section, required this.course});
  final SectionItem section;
  final Course course;

  @override
  ConsumerState<SectionScreen> createState() => _SectionScreenState();
}

class _SectionScreenState extends ConsumerState<SectionScreen> with SingleTickerProviderStateMixin {
  late final _tabs = TabController(length: 2, vsync: this)..addListener(() => setState(() {}));

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  SectionItem get section => widget.section;

  void _refresh() {
    ref.invalidate(sectionStudentsProvider(section.id));
    ref.invalidate(sectionAssignmentsProvider(section.id));
    ref.invalidate(sectionsProvider(section.classId));
  }

  Future<void> _addStudent() async {
    final picked = await showModalBottomSheet<UserListItem>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const UserPickerSheet(role: UserRole.student, title: 'Add student to section'),
    );
    if (picked == null || !mounted) return;
    final moving = picked.subtitle != null && picked.subtitle != 'No section';
    if (moving &&
        !await confirmDialog(context,
            title: 'Move ${picked.fullName}?',
            message: 'They are currently in ${picked.subtitle}. If that section is in the same '
                'class, they will be moved from it.',
            confirmLabel: 'Move')) {
      return;
    }
    if (!mounted) return;
    if (await runGuarded(
        context, () => ref.read(managementRepositoryProvider).enroll(picked.profileId!, section.id),
        success: '${picked.fullName} added to ${section.label}')) {
      _refresh();
    }
  }

  Future<void> _assignTeacher() async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _AssignTeacherDialog(section: section, courseId: widget.course.id),
    );
    if (saved == true) _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.read(managementRepositoryProvider);
    final students = sectionStudentsProvider(section.id);
    final teachers = sectionAssignmentsProvider(section.id);
    return Scaffold(
      appBar: AppBar(
        title: Text(section.label),
        bottom: TabBar(controller: _tabs, tabs: const [Tab(text: 'Students'), Tab(text: 'Teachers')]),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _tabs.index == 0 ? _addStudent : _assignTeacher,
        icon: Icon(_tabs.index == 0 ? Icons.person_add_alt_rounded : Icons.badge_outlined),
        label: Text(_tabs.index == 0 ? 'Add student' : 'Assign teacher'),
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          AsyncListView<SectionStudent>(
            value: ref.watch(students),
            onRetry: () => ref.invalidate(students),
            emptyIcon: Icons.person_outline_rounded,
            emptyTitle: 'No students yet',
            emptyMessage: 'Add existing students here, or create/import them from the Users tab.',
            itemBuilder: (context, s) => EntityTile(
              title: s.fullName,
              subtitle: '${s.rollNumber} · ${s.email}',
              active: s.isActive,
              onTap: () => Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => UserDetailScreen(userId: s.userId))),
              onDelete: () async {
                final ok = await confirmDialog(context,
                    title: 'Remove ${s.fullName}?',
                    message: 'They leave ${section.label}. Their past attendance is kept.',
                    confirmLabel: 'Remove',
                    destructive: true);
                if (ok && context.mounted &&
                    await runGuarded(context, () => repo.withdraw(s.enrollmentId))) {
                  _refresh();
                }
              },
            ),
          ),
          AsyncListView<Assignment>(
            value: ref.watch(teachers),
            onRetry: () => ref.invalidate(teachers),
            emptyIcon: Icons.badge_outlined,
            emptyTitle: 'No teachers assigned',
            emptyMessage: 'Assign a faculty member to each subject this section studies.',
            itemBuilder: (context, a) => EntityTile(
              title: '${a.subjectCode} · ${a.subjectName}',
              subtitle: a.facultyName,
              onDelete: () async {
                final ok = await confirmDialog(context,
                    title: 'Remove assignment?',
                    message: '${a.facultyName} will no longer teach ${a.subjectName} to ${section.label}.',
                    confirmLabel: 'Remove',
                    destructive: true);
                if (ok && context.mounted &&
                    await runGuarded(context, () => repo.removeAssignment(a.id))) {
                  _refresh();
                }
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _AssignTeacherDialog extends ConsumerStatefulWidget {
  const _AssignTeacherDialog({required this.section, required this.courseId});
  final SectionItem section;
  final String courseId;

  @override
  ConsumerState<_AssignTeacherDialog> createState() => _AssignTeacherDialogState();
}

class _AssignTeacherDialogState extends ConsumerState<_AssignTeacherDialog> {
  String? _subjectId, _facultyId, _error;
  bool _busy = false;

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(managementRepositoryProvider).addAssignment(_facultyId!, _subjectId!, widget.section.id);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final subjects = ref.watch(subjectsProvider(widget.courseId)).whenData(
          (list) => list.where((s) => s.isActive).toList(),
        );
    return AlertDialog(
      title: Text('Assign teacher · ${widget.section.label}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AsyncDropdown<Subject>(
            label: 'Subject',
            value: _subjectId,
            items: subjects,
            idOf: (s) => s.id,
            labelOf: (s) => '${s.code} · ${s.name}',
            onChanged: (v) => setState(() => _subjectId = v),
          ),
          const SizedBox(height: 12),
          AsyncDropdown<UserListItem>(
            label: 'Faculty member',
            value: _facultyId,
            items: ref.watch(activeFacultyProvider),
            idOf: (u) => u.profileId!,
            labelOf: (u) => '${u.fullName}${u.identifier == null ? '' : ' (${u.identifier})'}',
            onChanged: (v) => setState(() => _facultyId = v),
          ),
          if (_error != null) ...[const SizedBox(height: 12), Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error))],
        ],
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(
          onPressed: _busy || _subjectId == null || _facultyId == null ? null : _save,
          child: Text(_busy ? 'Saving…' : 'Assign'),
        ),
      ],
    );
  }
}
